--[[
	EnemyAttacks

	Every kind of enemy attack is a module in this folder, named by an
	attack's Kind in EnemiesConfig. Requiring this returns them by name, after
	checking every attack in EnemiesConfig against its kind. Common holds
	helpers several kinds share; it isn't a kind.

	EncounterService runs what every attack has in common on the server:
	picking one (by Weight among those off cooldown whose Plan says go),
	stopping the enemy, timing the hit (Windup, and Ticks every TickInterval
	after it), dealing Damage and Knockback, Recovery and Cooldown. EncounterContext tells each kind when to
	draw. A kind only does what's its own:

	Server
	  Plan(enemy, config, context) -> plan?
	      Whether it can start now, and what at: nil for no. The plan is kept
	      for the attack and sent to every party member's client.
	  Hits(enemy, attack, context) -> { Player }
	      Who the hit lands on, when it lands; for an attack with Ticks, called
	      again on every tick. A kind with Hazards has none.

	Both
	  Hazards(attack, follow) -> { [number]: Hazard }   instead of Hits
	      What it can hurt, as shapes in time (Shared.Combat.Hazards), built
	      from the plan the same on the server and every client. Each
	      player's own client judges its own hits and reports them; the
	      server takes the reports and catches clear hits nobody reported.
	      `follow(t)` is where the enemy is at server time t, as that side
	      sees it, for a hazard that moves with it. Keep each hazard's index
	      the same between calls (a clump that's not thrown yet leaves a gap).
	  Step(enemy, attack, now, context) -> update?  optional
	      Moves or turns the enemy (enemy.Position, enemy.Facing) each tick
	      until the attack ends, Recovery included. It runs after EnemyBrain,
	      so what it sets is what gets sent. Anything it returns goes to every
	      party member's client (EnemyAttackUpdate) and on to Update: for what
	      the attack decides as it runs rather than at the start.
	  Validate(config, where)        optional
	      Checks the attack's own fields when the game loads; errors on a
	      mistake.

	  Persistent = true              optional
	      It keeps going after the attack ends and the enemy walks on (a
	      volcano that rains lava), until the enemy dies: its Step keeps
	      running on the server, its hazards keep hitting and its Draw keeps
	      being called on clients, with attack.Background set (its pose is
	      ignored then).
	  Obstacles(attack) -> { { Center, Radius } }   optional, server
	      For a Persistent kind: round things it leaves standing that
	      enemies walk around (EnemyBrain).
	  Recap(attack, now) -> { update }   optional, server
	      For a Persistent kind: the updates a viewer arriving now still
	      needs (a temple pillar that fell and isn't rebuilt yet), sent with
	      the enemy and replayed through Update before it's first drawn.

	  KillsSelf = true               optional
	      The enemy dies as its hit lands (an exploder going off), which
	      sets off its DeathAttack like any other death.
	  ForDeath = true                optional
	      Made to be an enemy's DeathAttack: planned where it fell, the
	      tick after it died, and drawn and judged with no enemy left
	      (its Draw gets a stand-in with RenderPosition and GroundAt only,
	      no Model). Only such a kind can be a DeathAttack.
	  Summon(enemy, attack, context) -> { { Type, Position } }   optional, server
	      Enemies it brings into the fight as it first lands (a feed sack
	      bursting into minions): each of EnemiesConfig type Type, at
	      Position (flat, kept inside the area). They're ordinary enemies of
	      the same fight.
	  Release(enemy, attack, player, now) -> boolean   optional, server
	      The player says they broke free of the attack's hold
	      (Combat.BreakFree, a Grab); true if they were the one held and
	      now aren't.

	  `enemy` is EncounterService's enemy (Position, Config). `context` has
	  Now, Targets ({ Player, Root } for every member standing in the area,
	  alive), Bounds (the area, for EnemyBrain.ClampToBounds) and
	  CountAlive(type) (how many enemies of that type the fight has alive).

	Client
	  Draw(enemy, attack, clock, now) -> (CFrame?, boolean)
	      Called every frame while the attack runs: the offset to pose the
	      model with (applied in its own space, so -Z is forward), and whether
	      it's finished. `clock` is the render clock the enemy is drawn at,
	      `now` the server's time.
	  Update(enemy, attack, update)  optional
	      Takes what Step returned on the server, when it arrives.
	  Stop(enemy, attack)            optional
	      Cleans up: it finished, the enemy died or its fight ended.

	  `enemy` is EncounterContext's enemy (Model, Root, HipHeight,
	  Animations, GroundAt). `attack` has Name, Config, Plan, StartAt,
	  LandsAt, and State, a table the kind can keep its own things in.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EnemiesConfig = require(ReplicatedStorage.Shared.Configs.EnemiesConfig)

local Kinds = {}
for _, module in script:GetChildren() do
	if module:IsA("ModuleScript") then
		Kinds[module.Name] = require(module)
	end
end

-- A broken phase would quietly never start: each needs a HealthBelow lower
-- than the one before and one of the enemy's attacks, Weight 0 so only the
-- phase starts it.
local function checkPhases(enemyId: string, enemy: EnemiesConfig.Enemy)
	local above = 1
	for index, phase in enemy.Phases or {} do
		local where = `EnemiesConfig.{enemyId}.Phases[{index}]`
		if typeof(phase.HealthBelow) ~= "number" or phase.HealthBelow <= 0 or phase.HealthBelow >= above then
			error(`{where}: its HealthBelow must be above 0 and below the phase before's ({above})`)
		end
		above = phase.HealthBelow
		local attack = enemy.Attacks and enemy.Attacks[phase.Attack]
		if not attack then
			error(`{where}: its Attack "{tostring(phase.Attack)}" isn't one of the enemy's Attacks`)
		end
		if attack.Weight ~= 0 then
			error(`{where}: its attack "{phase.Attack}" needs Weight = 0, so only the phase starts it`)
		end
		if phase.CooldownScale ~= nil and (typeof(phase.CooldownScale) ~= "number" or phase.CooldownScale <= 0) then
			error(`{where}: its CooldownScale must be above 0`)
		end
	end
end

-- A broken attack would quietly never fire, so it stops the game from
-- loading instead.
-- A DeathAttack names one of the enemy's attacks, of a kind made for it,
-- that nothing else picks.
local function checkDeathAttack(enemyId: string, enemy: EnemiesConfig.Enemy)
	local name = enemy.DeathAttack
	local where = `EnemiesConfig.{enemyId}.DeathAttack`
	local attack = name and enemy.Attacks and enemy.Attacks[name]
	if name == nil then
		for attackName, config in enemy.Attacks or {} do
			if Kinds[config.Kind] and Kinds[config.Kind].KillsSelf then
				error(`EnemiesConfig.{enemyId}.Attacks.{attackName}: a {config.Kind} attack kills its enemy, which needs a DeathAttack to go off`)
			end
		end
		return
	end
	if not attack then
		error(`{where}: "{tostring(name)}" isn't one of the enemy's Attacks`)
	end
	if not (Kinds[attack.Kind] and Kinds[attack.Kind].ForDeath) then
		error(`{where}: its kind "{attack.Kind}" isn't made to go off on death (ForDeath)`)
	end
	if attack.Weight ~= 0 then
		error(`{where}: its attack "{name}" needs Weight = 0, so only the death starts it`)
	end
end

for enemyId, enemy in EnemiesConfig.Items do
	checkPhases(enemyId, enemy)
	checkDeathAttack(enemyId, enemy)
	if enemy.AttackGap ~= nil and (typeof(enemy.AttackGap) ~= "number" or enemy.AttackGap < 0) then
		error(`EnemiesConfig.{enemyId}: its AttackGap must be a number, at least 0`)
	end
	for name, config in enemy.Attacks or {} do
		local where = `EnemiesConfig.{enemyId}.Attacks.{name}`
		local kind = Kinds[config.Kind]
		if not kind then
			error(`{where}: no attack kind "{config.Kind}" in Shared.Combat.EnemyAttacks`)
		end
		for _, field in { "Damage", "Windup", "Cooldown" } do
			if typeof(config[field]) ~= "number" then
				error(`{where}: needs a {field}`)
			end
		end
		local ticks = config.Ticks
		if ticks ~= nil then
			if typeof(ticks) ~= "number" or ticks < 1 or ticks % 1 ~= 0 then
				error(`{where}: Ticks must be a whole number, at least 1`)
			end
			if ticks > 1 and (typeof(config.TickInterval) ~= "number" or config.TickInterval <= 0) then
				error(`{where}: an attack with Ticks needs a TickInterval above 0`)
			end
		end
		if kind.ForDeath and enemy.DeathAttack ~= name then
			error(`{where}: a {config.Kind} attack only goes off on death; name it as the enemy's DeathAttack`)
		end
		if not kind.Hits and not kind.Hazards then
			error(`{where}: its kind "{config.Kind}" has neither Hits nor Hazards`)
		end
		for _, field in { "FromPhase", "UntilPhase" } do
			local value = config[field]
			if value ~= nil and (typeof(value) ~= "number" or value < 1 or value % 1 ~= 0 or value > #(enemy.Phases or {})) then
				error(`{where}: its {field} must be a whole number from 1 to its enemy's number of Phases`)
			end
		end
		if kind.Validate then
			kind.Validate(config, where)
		end
	end
end

return Kinds
