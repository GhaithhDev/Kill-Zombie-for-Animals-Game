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

	  `enemy` is EncounterService's enemy (Position, Config). `context` has
	  Now, Targets ({ Player, Root } for every member standing in the area,
	  alive) and Bounds (the area, for EnemyBrain.ClampToBounds).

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

-- A broken attack would quietly never fire, so it stops the game from
-- loading instead.
for enemyId, enemy in EnemiesConfig.Items do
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
		if not kind.Hits and not kind.Hazards then
			error(`{where}: its kind "{config.Kind}" has neither Hits nor Hazards`)
		end
		if kind.Validate then
			kind.Validate(config, where)
		end
	end
end

return Kinds
