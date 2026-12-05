--[[
	EncounterContext

	The client half of area fights (EncounterService). It holds every fight
	the local player's party has running, wherever they are, builds a model
	for each enemy and draws it where the server says it is, a little in the
	past (INTERPOLATION_DELAY) so there's always a position on each side to
	blend between. Positions that arrive later than that (high ping, a slow
	frame rate) push the whole fight's drawing further back to match
	(LATE_SNAPSHOTS), so enemies never run out of positions and stutter. Each enemy is stuck to the ground under it here; the server
	only knows X and Z.

	Hits are decided on what the player sees (the weapon's fire mode finds
	what it touched, through ContextRouter) and are trusted on the spot so
	every effect plays instantly. Each one is held as pending damage
	until the server answers: its health updates settle it, HitsRejected undoes
	it. An enemy's health is the server's health minus this player's pending
	damage, so a teammate's hits never make one of ours bounce back.

	Hits by other party members arrive as health updates and get the same
	flash, damage number, hit reaction and death pop.

	Every hit makes the enemy lean away and squash, then wobble back
	(Enemy:React). Every kill bursts into orbs that fly to the killer
	(KillOrbs). The kill that clears the area fires FinalKill.

	Enemy attacks on players are the server's (EncounterService); this only
	shows them. When one starts, its kind (Shared.Combat.EnemyAttacks) draws
	it every frame, on the same delayed clock as the enemy's movement. When it
	ends, a Persistent kind keeps being drawn (Background, a volcano) until the
	enemy dies, and one whose hazards outlast it (a strip that keeps burning)
	is still judged until they're done (Lingering). An enemy's DeathAttack
	(an exploder's blast, a puddle) goes off after it's gone: the server
	sends it (EnemyDeathAttack) and it's drawn and judged from Remains, a
	stand-in where it fell, until it's done. An attack set
	Invulnerable keeps the enemy unhittable until it ends, as the server does.
	Each enemy plays its idle or walk animation as it stands or moves
	(EnemyAnimations). Movement, reactions and corpses run on JuiceDirector's
	time scale, so they slow down with slow motion.

	An enemy the server froze (EnemyFrozen, a weapon's Freeze) stands in an
	ice crystal (Assets.IceCrystal) that pops out around it, sized to its
	bounding box (CombatConfig.FREEZE), with its animations held mid-pose and
	no knockback or hit lean, until the time the server gave. Then the crystal
	melts and it moves on; if it dies first, the crystal shatters. The weapon
	that froze it plays its Freeze.Sound as it freezes and its MeltSound as
	the crystal melts, for a local player within FREEZE.SOUND_RANGE.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

--//Configs
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)
local CritConfig = require(ReplicatedStorage.Shared.Configs.CritConfig)
local EncounterConfig = require(ReplicatedStorage.Shared.Configs.EncounterConfig)
local EnemiesConfig = require(ReplicatedStorage.Shared.Configs.EnemiesConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local WeaponsConfig = require(ReplicatedStorage.Shared.Configs.WeaponsConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Signal = require(ReplicatedStorage.Shared.Packages.Signal)
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

--//Modules
local AttackConfig = require(script.Parent.AttackConfig)
local Crit = require(script.Parent.Crit)
local DamageMath = require(script.Parent.DamageMath)
local PowerBoost = require(script.Parent.PowerBoost)
local EncounterSnapshot = require(script.Parent.EncounterSnapshot)
local EnemyAnimations = require(script.Parent.EnemyAnimations)
local EnemyAttacks = require(script.Parent.EnemyAttacks)
local EnemyBrain = require(script.Parent.EnemyBrain)
local Effects = require(script.Parent.Juice.Effects)
local Hazards = require(script.Parent.Hazards)
local JuiceDirector = require(script.Parent.Juice.JuiceDirector)
local KillOrbs = require(script.Parent.Juice.KillOrbs)
local LocalJudge = require(script.Parent.Hazards.LocalJudge)
local LocalKnockback = require(script.Parent.Hazards.LocalKnockback)
local WorldFilter = require(script.Parent.WorldFilter)

local EnemyModels = ReplicatedStorage.Shared.Assets.Enemies
-- A Model whose PrimaryPart is the crystal MeshPart.
local IceCrystal = ReplicatedStorage.Shared.Assets:FindFirstChild("IceCrystal")

local ENEMY_ID_ATTRIBUTE = "EnemyId"
-- A second of positions at TICK_RATE 10: enough for the full drawing delay
-- (INTERPOLATION_DELAY + LATE_SNAPSHOTS.MAX_EXTRA) plus hit-stop lag.
local MAX_SAMPLES = 10
-- Seconds without a new position after which an enemy counts as standing
-- (GetVelocity): a few of the server's ticks.
local STANDING_AFTER = 2.5 / EncounterConfig.TICK_RATE
local GROUND_PROBE_EXTRA = 10
-- How quickly the speed that picks idle or walk follows the real one (per
-- second), so a nudge doesn't flicker the animation.
local SPEED_SMOOTHING = 10
-- The reaction wobble steps at most this much at a time, so a slow frame
-- can't throw it.
local MAX_REACTION_STEP = 1 / 30
local FLAT = Vector3.new(1, 0, 1)
local UP = Vector3.new(0, 1, 0)
local JUICE = EncounterConfig.JUICE
local REACTION = JUICE.HIT_REACTION
local LATE = EncounterConfig.LATE_SNAPSHOTS
local FREEZE = CombatConfig.FREEZE

local localPlayer = Players.LocalPlayer

local function serverNow(): number
	return Workspace:GetServerTimeNow()
end

------------------------------------------------------------------------
-- Enemy: what targeting, hits and juice get handed
------------------------------------------------------------------------

local Enemy = {}
Enemy.__index = Enemy

function Enemy:GetPosition(): Vector3
	return self.RenderPosition
end

-- How fast it's walking, along the ground, from the server's last two
-- positions. The server only sends an enemy's position while it moves, so one
-- that hasn't arrived for a few ticks (or an enemy mid-attack) is standing.
function Enemy:GetVelocity(): Vector3
	local samples = self.Samples
	local count = #samples
	if count < 2 or self.Attack or self.Iced then
		return Vector3.zero
	end
	local a, b = samples[count - 1], samples[count]
	-- Measured from when positions are due, so a late connection's walkers
	-- don't count as standing.
	if b.T - a.T <= 1e-3 or serverNow() - self.Context.SnapshotLateness - b.T > STANDING_AFTER then
		return Vector3.zero
	end
	return (b.Position - a.Position) * FLAT / (b.T - a.T)
end

-- Knockback from the local player's hit, shown at once. The server applies
-- the same shove to its own copy, and this one fades as that arrives.
function Enemy:Push(velocity: Vector3)
	-- Frozen in place, as the server holds it.
	if self.Iced then
		return
	end
	self.KnockVelocity += velocity * (self.Config.KnockbackTaken or 1)
	-- Held until the server's shove reaches the drawn positions.
	self.KnockHoldUntil = os.clock() + EncounterConfig.KNOCKBACK_PREDICTION_HOLD + self.Context.ExtraDelay
end

-- A hit from `from` for `damage`: the enemy leans away and squashes, then
-- wobbles back (EncounterConfig.JUICE.HIT_REACTION). `strength` scales it.
function Enemy:React(from: Vector3, damage: number, strength: number?)
	if self.Iced then
		return
	end
	local share = if self.MaxHealth > 0 then damage / self.MaxHealth else 0
	local amount = math.clamp(share * REACTION.DAMAGE_SCALE, REACTION.MIN, REACTION.MAX) * (strength or 1)
	local away = (self.RenderPosition - from) * FLAT
	if away.Magnitude > 0.01 then
		self.LeanVelocity += away.Unit * math.rad(REACTION.LEAN_SPEED) * amount
	end
	self.SquashVelocity -= REACTION.SQUASH_SPEED * amount
end

-- The server's health minus this player's hits it hasn't answered yet.
function Enemy:GetHealth(): number
	return self.ServerHealth - self.PendingDamage
end

-- The ground height at a point of its area, for attacks' effects.
function Enemy:GroundAt(x: number, z: number): number
	local encounter = self.Context.Encounters[self.EncounterId]
	if not encounter then
		return self.RenderPosition.Y - self.HipHeight
	end
	return self.Context:_GroundY(encounter, x, z)
end

------------------------------------------------------------------------
-- EncounterContext
------------------------------------------------------------------------

local EncounterContext = {}
EncounterContext.__index = EncounterContext

function EncounterContext.new()
	local self = setmetatable({
		Trove = Trove.new(),
		Encounters = {}, -- [encounterId] = { Id, Area, Wave, Phase, FloorY, TopY }
		Enemies = {}, -- [enemyId] = Enemy
		-- [enemyId] = a stand-in for a dead enemy whose DeathAttack is still
		-- going off (EnemyDeathAttack): Attack, Lingering, RenderPosition.
		Remains = {},
		PendingHits = {}, -- [seq] = { At, Entries = { { Enemy, Damage } } }
		Buffer = {}, -- hit records waiting for the next flush
		SinceFlush = 0,
		RenderClock = nil :: number?,
		-- Seconds positions take to arrive: the latest of RecentLateness,
		-- the last LATE_SNAPSHOTS.WINDOW updates' (oldest first).
		SnapshotLateness = 0,
		RecentLateness = {} :: { number },
		-- Seconds drawn behind on top of INTERPOLATION_DELAY, easing toward
		-- what SnapshotLateness needs.
		ExtraDelay = 0,
		HitsRemote = Net:RemoteEvent(RemoteConfig.Combat.Hits.Name),

		-- (encounter): it appeared, or its wave or phase changed.
		EncounterChanged = Signal.new(),
		-- (encounter, reason): it's gone ("Cleared", "Reset", "Removed").
		EncounterEnded = Signal.new(),
		-- (encounter, enemy): the kill that clears the area, as soon as this
		-- client sees it (predicted, so ahead of the server's Cleared).
		FinalKill = Signal.new(),
		-- (enemy): an event fight shielded or unshielded it (its HittableAt).
		HittableChanged = Signal.new(),
	}, EncounterContext)

	local folder = self.Trove:Add(Instance.new("Folder"))
	folder.Name = "EncounterEnemies"
	folder.Parent = Workspace
	self.Folder = folder
	-- Crystals sit outside the enemies' folder, so no hit ever finds one.
	local ice = self.Trove:Add(Instance.new("Folder"))
	ice.Name = "EncounterIce"
	ice.Parent = Workspace
	self.IceFolder = ice

	-- RespectCanCollide keeps enemies off invisible trigger and zone parts.
	self.GroundParams = RaycastParams.new()
	self.GroundParams.FilterType = Enum.RaycastFilterType.Exclude
	self.GroundParams.RespectCanCollide = true

	self:_Listen()
	self.Trove:Connect(RunService.Heartbeat, function(dt)
		self:_Step(dt)
	end)
	return self
end

------------------------------------------------------------------------
-- Enemies
------------------------------------------------------------------------

function EncounterContext:_GroundY(encounter, x: number, z: number): number
	self.GroundParams.FilterDescendantsInstances = WorldFilter.Exclude({ self.Folder })

	local origin = Vector3.new(x, encounter.TopY, z)
	local result = Workspace:Raycast(origin, Vector3.new(0, encounter.FloorY - encounter.TopY - GROUND_PROBE_EXTRA, 0), self.GroundParams)
	return if result then result.Position.Y else encounter.FloorY
end

function EncounterContext:_AddSample(enemy, t: number, x: number, z: number, yaw: number)
	local encounter = self.Encounters[enemy.EncounterId]
	if not encounter then
		return
	end
	local samples = enemy.Samples
	local sample = { T = t, Position = Vector3.new(x, self:_GroundY(encounter, x, z), z), Yaw = yaw }

	local index = #samples + 1
	while index > 1 and samples[index - 1].T > t do
		index -= 1
	end
	table.insert(samples, index, sample)
	while #samples > MAX_SAMPLES do
		table.remove(samples, 1)
	end
end

-- An attack of `enemy` as drawn here, from what the server sent, or nil if
-- the enemy has no attack of that name.
local function newAttack(enemy, name: string, startAt: number, landsAt: number, plan)
	local config = enemy.Config.Attacks and enemy.Config.Attacks[name]
	if not config then
		return nil
	end
	return {
		Name = name,
		Config = config,
		Kind = EnemyAttacks[config.Kind],
		Plan = plan,
		StartAt = startAt,
		LandsAt = landsAt,
		State = {},
	}
end

-- What a Persistent attack had already done before this viewer arrived
-- (its kind's Recap), handed to its Update as if it had come live.
local function replayRecap(enemy, attack, recap)
	if typeof(recap) ~= "table" or not attack.Kind.Update then
		return
	end
	for _, update in recap do
		attack.Kind.Update(enemy, attack, update)
	end
end

-- `data` comes from the server: { Id, Type, X, Z, SpawnAt, HittableAt,
-- Health, MaxHealth, IsBoss, FrozenUntil?, FrozenBy?, Background? }.
function EncounterContext:_AddEnemy(encounterId: number, data)
	local existing = self.Enemies[data.Id]
	if existing then
		-- Moved here from another fight (a merge): same model, new owner.
		existing.EncounterId = encounterId
		existing.ServerHealth = data.Health
		existing.MaxHealth = data.MaxHealth
		existing.HittableAt = data.HittableAt or existing.HittableAt
		existing.FrozenUntil = data.FrozenUntil or 0
		existing.FrozenBy = data.FrozenBy
		return
	end

	local config = EnemiesConfig.Items[data.Type]
	local template = config and EnemyModels:FindFirstChild(config.Model)
	if not template then
		warn(`EncounterContext: no model for enemy type {data.Type}`)
		return
	end

	local enemy = setmetatable({
		Id = data.Id,
		EncounterId = encounterId,
		Type = data.Type,
		Config = config,
		Template = template,
		Radius = config.Radius,
		IsBoss = data.IsBoss == true,
		ServerHealth = data.Health,
		MaxHealth = data.MaxHealth,
		PendingDamage = 0,
		SpawnAt = data.SpawnAt,
		HittableAt = data.HittableAt or data.SpawnAt + CombatConfig.HITTABLE_AFTER,
		Alive = data.Health > 0,
		Samples = {},
		RenderPosition = Vector3.new(data.X, 0, data.Z),
		KnockOffset = Vector3.zero,
		KnockVelocity = Vector3.zero,
		KnockHoldUntil = 0,
		-- The hit reaction: the lean (its direction times its angle, radians)
		-- and the squash (share of its size), each a spring back to rest.
		Lean = Vector3.zero,
		LeanVelocity = Vector3.zero,
		Squash = 0,
		SquashVelocity = 0,
		BaseScale = 1,
		Squashed = false,
		-- The attack being drawn: Name, Config, Kind, Plan, StartAt, LandsAt
		-- and State (the kind's own).
		Attack = nil,
		-- Ended attacks still going, by StartAt: Persistent kinds still drawn
		-- (Background), and ones whose hazards outlast them, only judged
		-- (Lingering, until LingerUntil).
		Background = {},
		Lingering = {},
		Model = nil,
		Root = nil,
		-- From the root's centre down to the model's lowest point.
		HipHeight = 0,
		Animations = nil :: EnemyAnimations.EnemyAnimations?,
		-- Smoothed ground speed and last drawn spot, for idle or walk.
		Speed = 0,
		LastPosition = nil :: Vector3?,
		CorpseThread = nil,
		-- Frozen until this server time (EnemyFrozen), by the weapon FrozenBy
		-- (for its sounds); Iced while it's shown frozen, in Crystal (placed at
		-- CrystalOffset from the root) with its PausedTracks' speeds kept for
		-- the thaw.
		FrozenUntil = data.FrozenUntil or 0,
		FrozenBy = data.FrozenBy :: string?,
		Iced = false,
		Crystal = nil :: BasePart?,
		CrystalOffset = CFrame.identity,
		PausedTracks = nil :: { [AnimationTrack]: number }?,
		Context = self,
	}, Enemy)
	self.Enemies[data.Id] = enemy
	self:_AddSample(enemy, data.SpawnAt, data.X, data.Z, 0)
	-- Persistent attacks already running (a late viewer), and one it's still
	-- in the middle of (drawn as its attack, so it moves on to Background).
	for _, running in data.Background or {} do
		local attack = newAttack(enemy, running.Name, running.StartAt, running.LandsAt, running.Plan)
		if attack then
			attack.Background = true
			enemy.Background[attack.StartAt] = attack
			replayRecap(enemy, attack, running.Recap)
		end
	end
	local current = data.Persistent
	if current then
		enemy.Attack = newAttack(enemy, current.Name, current.StartAt, current.LandsAt, current.Plan)
		if enemy.Attack then
			replayRecap(enemy, enemy.Attack, current.Recap)
		end
	end
end

function EncounterContext:_BuildModel(enemy)
	local model = enemy.Template:Clone()
	-- Before anything measures it: BaseScale, HipHeight and the ice crystal
	-- all read the built model.
	local scale = enemy.Config.Scale or 1
	if scale ~= 1 then
		model:ScaleTo(model:GetScale() * scale)
	end
	model:SetAttribute(ENEMY_ID_ATTRIBUTE, enemy.Id)
	local first = enemy.Samples[1]
	local position = if first then first.Position else enemy.RenderPosition
	model:PivotTo(CFrame.new(position))
	model.Parent = self.Folder
	enemy.Model = model
	enemy.Root = model.PrimaryPart
	enemy.BaseScale = model:GetScale()
	enemy.Squash, enemy.SquashVelocity, enemy.Squashed = 0, 0, false
	enemy.Lean, enemy.LeanVelocity = Vector3.zero, Vector3.zero
	-- To the lowest point, not the root's bottom, so a rig's legs reach the
	-- ground.
	local boxCFrame, boxSize = model:GetBoundingBox()
	enemy.HipHeight = enemy.Root.Position.Y - (boxCFrame.Position.Y - boxSize.Y / 2)
	enemy.RenderPosition = position + Vector3.new(0, enemy.HipHeight, 0)
	enemy.LastPosition = nil
	enemy.Animations = EnemyAnimations.new(model, enemy.Config)
end

-- Stops the attack being drawn: it finished or another started (`gone`
-- false), or the server called it off, the enemy died or is going (`gone`
-- true). One that finished keeps going if it can: a Persistent kind moves to
-- Background, and hazards that outlast it are still judged (Lingering).
function EncounterContext:_EndAttack(enemy, gone: boolean?)
	if gone then
		-- One that hadn't started being drawn yet goes with it.
		enemy.NextAttack = nil
	end
	local attack = enemy.Attack
	if not attack then
		return
	end
	enemy.Attack = nil
	if not gone and attack.Kind.Persistent then
		attack.Background = true
		enemy.Background[attack.StartAt] = attack
		return
	end
	if attack.Kind.Stop then
		attack.Kind.Stop(enemy, attack)
	end
	if not gone and attack.Kind.Hazards then
		local last = Hazards.LastTo(attack.Kind.Hazards(attack, function()
			return enemy.RenderPosition
		end))
		if last > (self.RenderClock or serverNow()) then
			attack.LingerUntil = last
			enemy.Lingering[attack.StartAt] = attack
		end
	end
end

-- Stops everything the enemy still has going (it died or is going): its
-- Background attacks clean up, its Lingering ones stop being judged.
function EncounterContext:_EndBackground(enemy)
	for startAt, attack in enemy.Background do
		enemy.Background[startAt] = nil
		if attack.Kind.Stop then
			attack.Kind.Stop(enemy, attack)
		end
	end
	table.clear(enemy.Lingering)
end

-- Wraps the enemy in a crystal popping out from its middle, sized to its
-- bounding box, and holds its animations where they are.
function EncounterContext:_Freeze(enemy)
	enemy.Iced = true
	local template = IceCrystal and (IceCrystal.PrimaryPart or IceCrystal:FindFirstChildWhichIsA("BasePart"))
	local boxCFrame, boxSize = enemy.Model:GetBoundingBox()
	if template and boxSize.Magnitude > 0 then
		local across = math.max(boxSize.X, boxSize.Z)
		local size = (Vector3.new(across, boxSize.Y, across) * FREEZE.CRYSTAL_PADDING):Max(FREEZE.CRYSTAL_MIN_SIZE)
		-- Set dressing only: nothing collides with it, hits or touches it.
		local crystal = template:Clone()
		crystal.Name = "IceCrystal"
		crystal.Anchored = true
		crystal.CanCollide = false
		crystal.CanQuery = false
		crystal.CanTouch = false
		crystal.CFrame = boxCFrame
		crystal.Size = size * FREEZE.CRYSTAL_POP_START_SCALE
		crystal.Parent = self.IceFolder
		local pop = TweenInfo.new(FREEZE.CRYSTAL_POP_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		TweenService:Create(crystal, pop, { Size = size }):Play()
		enemy.Crystal = crystal
		enemy.CrystalOffset = enemy.Root.CFrame:ToObjectSpace(boxCFrame)
	end
	if enemy.Animations then
		local paused = {}
		for _, track in enemy.Animations.Animator:GetPlayingAnimationTracks() do
			paused[track] = track.Speed
			track:AdjustSpeed(0)
		end
		enemy.PausedTracks = paused
	end
end

-- Melts its crystal, or shatters it (a death), and lets its animations go on.
function EncounterContext:_Thaw(enemy, shatter: boolean)
	enemy.Iced = false
	local crystal = enemy.Crystal
	enemy.Crystal = nil
	if crystal then
		if shatter then
			Effects.Burst(crystal.Position, FREEZE.SHATTER_COLOR, FREEZE.SHATTER_PARTICLES)
			crystal:Destroy()
		else
			local fade = TweenInfo.new(FREEZE.CRYSTAL_FADE_TIME, Enum.EasingStyle.Linear)
			TweenService:Create(crystal, fade, { Transparency = 1 }):Play()
			task.delay(FREEZE.CRYSTAL_FADE_TIME, function()
				crystal:Destroy()
			end)
		end
	end
	local paused = enemy.PausedTracks
	enemy.PausedTracks = nil
	if paused and not shatter then
		for track, speed in paused do
			track:AdjustSpeed(speed)
		end
	end
end

-- os.clock() of the last death squelch, shared by every fight on this client.
local lastDeathSoundAt = 0

-- The freezing weapon's Freeze.Sound or MeltSound (`field`), for a local
-- player near enough to hear it.
function EncounterContext:_PlayFreezeSound(enemy, field: string)
	local weapon = enemy.FrozenBy and WeaponsConfig.Items[enemy.FrozenBy]
	local sound = weapon and weapon.Freeze and weapon.Freeze[field]
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if sound and root and (root.Position - enemy.RenderPosition).Magnitude <= FREEZE.SOUND_RANGE then
		JuiceDirector.PlaySound(sound, CombatConfig.SOUND_PITCH_VARIATION)
	end
end

-- The squelch of an enemy dying (JUICE.DEATH_SOUNDS), for a local player
-- near enough to hear it, and not on top of the one before.
function EncounterContext:_PlayDeathSound(enemy)
	local now = os.clock()
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root or now - lastDeathSoundAt < JUICE.DEATH_SOUND_GAP then
		return
	end
	if (root.Position - enemy.RenderPosition).Magnitude <= JUICE.DEATH_SOUND_RANGE then
		lastDeathSoundAt = now
		JuiceDirector.PlaySound(JUICE.DEATH_SOUNDS, CombatConfig.SOUND_PITCH_VARIATION)
	end
end

-- Shows the enemy frozen while the server says it is, and keeps its crystal
-- on it.
function EncounterContext:_UpdateIce(enemy, now: number)
	local frozen = now < enemy.FrozenUntil
	if frozen and not enemy.Iced then
		self:_Freeze(enemy)
	elseif not frozen and enemy.Iced then
		self:_Thaw(enemy, false)
		self:_PlayFreezeSound(enemy, "MeltSound")
	end
	if enemy.Crystal then
		enemy.Crystal.CFrame = enemy.Root.CFrame * enemy.CrystalOffset
	end
end

-- Its Background attacks aren't the model's: they go when the enemy does
-- (_Forget, or the server saying it's dead: _SettleLife), so a predicted
-- kill the server turns down (_Revive rebuilds the model) keeps them.
function EncounterContext:_DestroyModel(enemy)
	self:_EndAttack(enemy, true)
	if enemy.Iced then
		self:_Thaw(enemy, false)
	end
	if enemy.CorpseThread then
		task.cancel(enemy.CorpseThread)
		enemy.CorpseThread = nil
	end
	if enemy.Model then
		enemy.Model:Destroy()
		enemy.Model = nil
		enemy.Root = nil
		enemy.Animations = nil
	end
end

-- Gone without a death (its fight ended or moved away from this player). One
-- already dying keeps its model until the death effects finish.
function EncounterContext:_Forget(enemy)
	self.Enemies[enemy.Id] = nil
	self:_EndBackground(enemy)
	if not enemy.CorpseThread then
		self:_DestroyModel(enemy)
	end
end

-- Whether killing `enemy` clears its area: it's the last wave's boss, or, on
-- a last wave without one, its last enemy standing.
function EncounterContext:_IsFinalKill(enemy): boolean
	local encounter = self.Encounters[enemy.EncounterId]
	local area = encounter and AreasConfig.Items[encounter.Area]
	if not area or encounter.Wave < #area.Waves then
		return false
	end
	if area.Waves[encounter.Wave].Boss then
		return enemy.IsBoss and encounter.Phase == "Boss"
	end
	if encounter.Phase ~= "Wave" then
		return false
	end
	for _, other in self.Enemies do
		if other ~= enemy and other.EncounterId == enemy.EncounterId and other.Alive then
			return false
		end
	end
	return true
end

-- Orbs from the dead enemy fly to `killer`'s character, while it has one.
function EncounterContext:_SpawnOrbs(enemy, killer: Player)
	local count = if enemy.IsBoss then JUICE.ORBS.BOSS_COUNT else JUICE.ORBS.COUNT
	KillOrbs.Spawn(enemy.RenderPosition, count, function(): Vector3?
		local character = killer.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		return root and root.Position + Vector3.yAxis * JUICE.ORBS.TARGET_HEIGHT
	end, killer == localPlayer)
end

-- `effects` plays the flash-free death pop, for a kill that didn't come from
-- this player's weapon (whose own juice already played it). `killer`, when
-- known, gets the kill's orbs.
function EncounterContext:_Kill(enemy, effects: boolean, killer: Player?)
	enemy.Alive = false
	enemy.KnockVelocity = Vector3.zero
	self:_EndAttack(enemy, true)
	if enemy.Iced then
		self:_Thaw(enemy, true)
	end

	local encounter = self.Encounters[enemy.EncounterId]
	-- First, so slow motion is already on as the death effects start.
	if encounter and not encounter.FinalKillSeen and self:_IsFinalKill(enemy) then
		encounter.FinalKillSeen = true
		self.FinalKill:Fire(encounter, enemy)
	end
	if killer then
		self:_SpawnOrbs(enemy, killer)
	end
	self:_PlayDeathSound(enemy)
	if effects and enemy.Model then
		Effects.DeathPop(enemy.Model, enemy.RenderPosition, JUICE.DEATH_COLOR, JUICE.DEATH_PARTICLES)
	end
	if enemy.CorpseThread then
		task.cancel(enemy.CorpseThread)
	end
	-- Counted on the slow-motion clock, so a slowed death pop gets to finish.
	enemy.CorpseThread = task.spawn(function()
		local left = CombatConfig.CORPSE_TIME
		while left > 0 do
			left -= RunService.Heartbeat:Wait() * JuiceDirector.TimeScale()
		end
		enemy.CorpseThread = nil
		if enemy.Model then
			enemy.Model:Destroy()
			enemy.Model = nil
			enemy.Root = nil
			enemy.Animations = nil
		end
		-- A dead enemy only leaves for good once the server agrees it's dead.
		if enemy.ServerHealth <= 0 and self.Enemies[enemy.Id] == enemy then
			self.Enemies[enemy.Id] = nil
		end
	end)
end

-- Brings a predicted kill back when the server disagrees.
function EncounterContext:_Revive(enemy)
	self:_DestroyModel(enemy)
	enemy.Alive = true
	local encounter = self.Encounters[enemy.EncounterId]
	if encounter then
		encounter.FinalKillSeen = nil
	end
	if serverNow() >= enemy.SpawnAt then
		self:_BuildModel(enemy)
	end
end

-- Settles what's shown with the latest health. `killer` is whoever's hit
-- this was, if it kills.
function EncounterContext:_SettleLife(enemy, killEffects: boolean, killer: Player?)
	if self.Enemies[enemy.Id] ~= enemy then
		return
	end
	-- Dead by the server's word: what it left running (a volcano) goes.
	if enemy.ServerHealth <= 0 then
		self:_EndBackground(enemy)
	end
	local health = enemy:GetHealth()
	if health <= 0 and enemy.Alive then
		self:_Kill(enemy, killEffects, killer)
	elseif health > 0 and not enemy.Alive and enemy.ServerHealth > 0 then
		self:_Revive(enemy)
	elseif enemy.ServerHealth <= 0 and not enemy.Alive and not enemy.CorpseThread then
		self.Enemies[enemy.Id] = nil
	end
end

------------------------------------------------------------------------
-- Pending hits
------------------------------------------------------------------------

function EncounterContext:_ResolvePending(seq: number, enemyId: number): boolean
	local pending = self.PendingHits[seq]
	if not pending then
		return false
	end
	for i, entry in pending.Entries do
		if entry.Enemy.Id == enemyId then
			entry.Enemy.PendingDamage -= entry.Damage
			table.remove(pending.Entries, i)
			if #pending.Entries == 0 then
				self.PendingHits[seq] = nil
			end
			return true
		end
	end
	return false
end

function EncounterContext:_ExpirePending()
	local clock = os.clock()
	for seq, pending in self.PendingHits do
		if clock - pending.At > EncounterConfig.PENDING_HIT_TIMEOUT then
			self.PendingHits[seq] = nil
			for _, entry in pending.Entries do
				entry.Enemy.PendingDamage -= entry.Damage
				self:_SettleLife(entry.Enemy, false)
			end
		end
	end
end

------------------------------------------------------------------------
-- Server messages
------------------------------------------------------------------------

function EncounterContext:_OnSync(state)
	local encounter = self.Encounters[state.Id]
	if not encounter then
		encounter = { Id = state.Id }
		self.Encounters[state.Id] = encounter
	end
	encounter.Area = state.Area
	encounter.Wave = state.Wave
	encounter.Phase = state.Phase
	encounter.FloorY = state.FloorY
	encounter.TopY = state.TopY
	encounter.AreaCFrame = state.AreaCFrame
	encounter.AreaSize = state.AreaSize

	local listed = {}
	for _, data in state.Enemies do
		listed[data.Id] = true
		self:_AddEnemy(state.Id, data)
	end
	for id, enemy in self.Enemies do
		if enemy.EncounterId == state.Id and not listed[id] then
			self:_Forget(enemy)
		end
	end
	self.EncounterChanged:Fire(encounter)
end

function EncounterContext:_OnEnded(encounterId: number, reason: string)
	local encounter = self.Encounters[encounterId]
	if not encounter then
		return
	end
	self.Encounters[encounterId] = nil
	for _, enemy in self.Enemies do
		if enemy.EncounterId == encounterId then
			self:_Forget(enemy)
		end
	end
	for id, remains in self.Remains do
		if remains.EncounterId == encounterId then
			self:_EndAttack(remains, true)
			self.Remains[id] = nil
		end
	end
	self.EncounterEnded:Fire(encounter, reason)
end

function EncounterContext:_OnHealth(encounterId: number, changes)
	for _, change in changes do
		local enemy = self.Enemies[change.Id]
		if not enemy or enemy.EncounterId ~= encounterId then
			continue
		end
		enemy.ServerHealth = change.Health
		enemy.MaxHealth = change.MaxHealth

		local mine = change.By == localPlayer.UserId
		if mine and change.Seq then
			self:_ResolvePending(change.Seq, enemy.Id)
		end

		-- A change of this player's own that this client didn't predict (no
		-- Seq: a Revenge, RespawnService) plays out like a teammate's.
		local byTeammate = change.By ~= nil and (not mine or change.Seq == nil)
		local attacker = if change.By then Players:GetPlayerByUserId(change.By) else nil
		local wasAlive = enemy.Alive
		if byTeammate and enemy.Model and wasAlive then
			-- A teammate's crit shows as one, without the sting and shake
			-- that sell your own (CritJuice).
			local crit = change.Crit == true
			if crit then
				Effects.Flash(enemy.Model, CritConfig.JUICE.FLASH_COLOR, CritConfig.JUICE.FLASH_DURATION)
			else
				Effects.Flash(enemy.Model, JUICE.HIT_FLASH_COLOR, JUICE.HIT_FLASH_DURATION)
			end
			JuiceDirector.DamageNumber(
				enemy,
				change.Damage or 0,
				enemy.RenderPosition + Vector3.new(0, enemy.HipHeight, 0),
				change.Health <= 0,
				crit,
				enemy.Model
			)
			local character = attacker and attacker.Character
			local attackerRoot = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if attackerRoot then
				enemy:React(attackerRoot.Position, change.Damage or 0)
			end
		end
		-- A death nobody dealt (an exploder blowing itself up) pops too.
		local selfKill = change.By == nil and change.Health <= 0
		self:_SettleLife(enemy, byTeammate or selfKill, attacker)
	end
end

function EncounterContext:_OnRejected(list)
	for _, rejection in list do
		if self:_ResolvePending(rejection.Seq, rejection.Id) then
			local enemy = self.Enemies[rejection.Id]
			if enemy then
				self:_SettleLife(enemy, false)
			end
		end
	end
end

-- `cutOff`: the server called off what came before (a phase starting), so
-- the attack being drawn and what lingers are gone with it.
function EncounterContext:_OnAttack(encounterId: number, enemyId: number, name: string, startAt: number, landsAt: number, plan, cutOff: boolean?)
	local enemy = self.Enemies[enemyId]
	if not enemy or enemy.EncounterId ~= encounterId or not enemy.Alive then
		return
	end
	local attack = newAttack(enemy, name, startAt, landsAt, plan)
	if not attack then
		return
	end
	local config = attack.Config
	if config.Invulnerable then
		enemy.HittableAt = math.max(enemy.HittableAt, EnemiesConfig.AttackEnd(config, landsAt, plan))
	end
	if cutOff == true then
		self:_EndAttack(enemy, true)
		table.clear(enemy.Lingering)
		enemy.Attack = attack
		return
	end
	-- Not swapped in on arrival: the one being drawn plays out first
	-- (_StartNextAttack), so a client drawing further back (LATE_SNAPSHOTS)
	-- doesn't lose its end. One still waiting starts now, as it would have.
	if enemy.NextAttack then
		self:_StartNextAttack(enemy)
	end
	enemy.NextAttack = attack
end

-- Swaps in the attack waiting in NextAttack: the one being drawn ends
-- (finished, so a Persistent one moves to Background).
function EncounterContext:_StartNextAttack(enemy)
	local nextAttack = enemy.NextAttack
	enemy.NextAttack = nil
	self:_EndAttack(enemy, false)
	enemy.Attack = nextAttack
end

-- More of a running attack's plan (its kind's Step decided it on the
-- server), for whichever of the enemy's attacks started at `startAt`;
-- dropped if it's gone.
function EncounterContext:_OnAttackUpdate(encounterId: number, enemyId: number, startAt: number, update)
	local enemy = self.Enemies[enemyId] or self.Remains[enemyId]
	local attack = enemy and Hazards.AttackAt(enemy, startAt)
	if not attack or enemy.EncounterId ~= encounterId then
		return
	end
	if attack.Kind.Update then
		attack.Kind.Update(enemy, attack, update)
	end
end

-- A dead enemy's DeathAttack going off where it fell: drawn and judged on
-- its own from Remains (_StepRemains), whether or not its model is still
-- here.
function EncounterContext:_OnDeathAttack(encounterId: number, enemyId: number, enemyType: string, name: string, startAt: number, landsAt: number, plan)
	local config = EnemiesConfig.Items[enemyType]
	if not self.Encounters[encounterId] or not config or typeof(plan) ~= "table" then
		return
	end
	local previous = self.Remains[enemyId]
	if previous then
		self:_EndAttack(previous, true)
	end
	local x = if typeof(plan.X) == "number" then plan.X else 0
	local z = if typeof(plan.Z) == "number" then plan.Z else 0
	local remains = setmetatable({
		Id = enemyId,
		EncounterId = encounterId,
		Type = enemyType,
		Config = config,
		Context = self,
		Alive = false,
		HipHeight = 0,
		Background = {},
		Lingering = {},
		Attack = nil,
	}, Enemy)
	remains.RenderPosition = Vector3.new(x, remains:GroundAt(x, z), z)
	remains.Attack = newAttack(remains, name, startAt, landsAt, plan)
	if remains.Attack then
		self.Remains[enemyId] = remains
	end
end

-- Draws every DeathAttack going off, and lets each go once it's drawn and
-- nothing of it can hit any more.
function EncounterContext:_StepRemains(clock: number, now: number)
	for id, remains in self.Remains do
		local attack = remains.Attack
		if attack then
			local _, done = attack.Kind.Draw(remains, attack, clock, now)
			if done then
				self:_EndAttack(remains)
			end
		end
		for startAt, lingering in remains.Lingering do
			if clock > lingering.LingerUntil + EncounterConfig.INTERPOLATION_DELAY then
				remains.Lingering[startAt] = nil
			end
		end
		if not remains.Attack and next(remains.Lingering) == nil then
			self.Remains[id] = nil
		end
	end
end

function EncounterContext:_OnFrozen(encounterId: number, enemyId: number, frozenUntil: number, weaponId: string?)
	local enemy = self.Enemies[enemyId]
	if not enemy or enemy.EncounterId ~= encounterId or not enemy.Alive then
		return
	end
	enemy.FrozenUntil = frozenUntil
	enemy.FrozenBy = weaponId
	-- The server called off its attack; the crystal goes on next frame.
	self:_EndAttack(enemy, true)
	enemy.KnockVelocity = Vector3.zero
	-- Here rather than as the crystal goes on, which also happens when its
	-- model is rebuilt mid-freeze.
	self:_PlayFreezeSound(enemy, "Sound")
end

function EncounterContext:_OnSnapshot(packet)
	local t, encounterId, entries = EncounterSnapshot.Decode(packet)
	if not t or not entries then
		return
	end
	self:_MeasureLateness(serverNow() - t)
	for _, entry in entries do
		local enemy = self.Enemies[entry.Id]
		if enemy and enemy.EncounterId == encounterId then
			self:_AddSample(enemy, t, entry.X, entry.Z, entry.Yaw)
		end
	end
end

function EncounterContext:_Listen()
	local combat = RemoteConfig.Combat
	self.Trove:Connect(Net:RemoteEvent(combat.EncounterSync.Name).OnClientEvent, function(state)
		self:_OnSync(state)
	end)
	self.Trove:Connect(Net:RemoteEvent(combat.EncounterPhase.Name).OnClientEvent, function(encounterId, phase)
		local encounter = self.Encounters[encounterId]
		if encounter then
			encounter.Wave = phase.Wave
			encounter.Phase = phase.Phase
			self.EncounterChanged:Fire(encounter)
		end
	end)
	self.Trove:Connect(Net:RemoteEvent(combat.EncounterEnded.Name).OnClientEvent, function(encounterId, reason)
		self:_OnEnded(encounterId, reason)
	end)
	self.Trove:Connect(Net:RemoteEvent(combat.EnemiesSpawned.Name).OnClientEvent, function(encounterId, list)
		if self.Encounters[encounterId] then
			for _, data in list do
				self:_AddEnemy(encounterId, data)
			end
		end
	end)
	self.Trove:Connect(Net:RemoteEvent(combat.EnemyHealth.Name).OnClientEvent, function(encounterId, changes)
		self:_OnHealth(encounterId, changes)
	end)
	self.Trove:Connect(Net:RemoteEvent(combat.HitsRejected.Name).OnClientEvent, function(list)
		self:_OnRejected(list)
	end)
	self.Trove:Connect(Net:UnreliableRemoteEvent(combat.EnemySnapshot.Name).OnClientEvent, function(packet)
		self:_OnSnapshot(packet)
	end)
	self.Trove:Connect(Net:RemoteEvent(combat.EnemyAttack.Name).OnClientEvent, function(encounterId, enemyId, name, startAt, landsAt, plan, cutOff)
		self:_OnAttack(encounterId, enemyId, name, startAt, landsAt, plan, cutOff == true)
	end)
	self.Trove:Connect(Net:RemoteEvent(combat.EnemyAttackUpdate.Name).OnClientEvent, function(encounterId, enemyId, startAt, update)
		self:_OnAttackUpdate(encounterId, enemyId, startAt, update)
	end)
	self.Trove:Connect(Net:RemoteEvent(combat.EnemyDeathAttack.Name).OnClientEvent, function(encounterId, enemyId, enemyType, name, startAt, landsAt, plan)
		self:_OnDeathAttack(encounterId, enemyId, enemyType, name, startAt, landsAt, plan)
	end)
	-- A hazard hit the server applied itself (no report came): throw.
	-- With `stopShort`, a pull toward that point instead (a Knockback with Pull).
	-- `knockKey` is the hazard's KnockGroup ("" for the whole attack).
	self.Trove:Connect(Net:RemoteEvent(combat.Knockback.Name).OnClientEvent, function(encounterId, enemyId, startAt, fromX, fromZ, force, up, stun, stopShort, knockKey)
		-- Once per KnockGroup: not if this client already threw itself for it.
		local enemy = self.Enemies[enemyId] or self.Remains[enemyId]
		local attack = enemy and enemy.EncounterId == encounterId and Hazards.AttackAt(enemy, startAt)
		if attack then
			local key = if typeof(knockKey) == "string" then knockKey else ""
			attack.State.JudgeKnocked = attack.State.JudgeKnocked or {}
			if attack.State.JudgeKnocked[key] then
				return
			end
			attack.State.JudgeKnocked[key] = true
		end
		if typeof(stopShort) == "number" then
			LocalKnockback.Pull(Vector3.new(fromX, 0, fromZ), force, stopShort, stun)
		else
			LocalKnockback.Apply(Vector3.new(fromX, 0, fromZ), force, up, stun)
		end
	end)
	self.Trove:Connect(Net:RemoteEvent(combat.EnemyFrozen.Name).OnClientEvent, function(encounterId, enemyId, frozenUntil, weaponId)
		self:_OnFrozen(encounterId, enemyId, frozenUntil, weaponId)
	end)
	-- An event fight shielding or unshielding an enemy (the world boss).
	self.Trove:Connect(Net:RemoteEvent(combat.EnemyHittable.Name).OnClientEvent, function(encounterId, enemyId, hittableAt)
		local enemy = self.Enemies[enemyId]
		if enemy and enemy.EncounterId == encounterId and typeof(hittableAt) == "number" then
			enemy.HittableAt = hittableAt
			self.HittableChanged:Fire(enemy)
		end
	end)
end

------------------------------------------------------------------------
-- Drawing
------------------------------------------------------------------------

local function sampleAt(samples, t: number): (Vector3, number)
	local first = samples[1]
	if t <= first.T or #samples == 1 then
		return first.Position, first.Yaw
	end
	local last = samples[#samples]
	if t >= last.T then
		return last.Position, last.Yaw
	end
	for i = 1, #samples - 1 do
		local a, b = samples[i], samples[i + 1]
		if t >= a.T and t <= b.T then
			local alpha = if b.T > a.T then (t - a.T) / (b.T - a.T) else 1
			local turn = (b.Yaw - a.Yaw + math.pi) % (math.pi * 2) - math.pi
			return a.Position:Lerp(b.Position, alpha), a.Yaw + turn * alpha
		end
	end
	return last.Position, last.Yaw
end

-- Notes how late a position update arrived; the lateness is the latest of
-- the last WINDOW, so a hitch counts for a moment and then passes.
function EncounterContext:_MeasureLateness(age: number)
	local recent = self.RecentLateness
	table.insert(recent, math.max(age, 0))
	if #recent > LATE.WINDOW then
		table.remove(recent, 1)
	end
	local latest = 0
	for _, value in recent do
		latest = math.max(latest, value)
	end
	self.SnapshotLateness = latest
end

-- Eases ExtraDelay toward what the lateness needs: the next position must
-- arrive before the drawing reaches the newest one.
function EncounterContext:_StepExtraDelay(dt: number): number
	local needed = self.SnapshotLateness + 1 / EncounterConfig.TICK_RATE + LATE.MARGIN - EncounterConfig.INTERPOLATION_DELAY
	local goal = math.clamp(needed, 0, LATE.MAX_EXTRA)
	local step = LATE.ADJUST_RATE * dt
	self.ExtraDelay += math.clamp(goal - self.ExtraDelay, -step, step)
	return self.ExtraDelay
end

function EncounterContext:_AdvanceClock(dt: number): number
	local target = serverNow() - EncounterConfig.INTERPOLATION_DELAY - self:_StepExtraDelay(dt)
	local clock = self.RenderClock
	if not clock or target - clock > 1 then
		clock = target
	elseif not JuiceDirector.IsFrozen() then
		-- Hit-stop holds the clock and slow motion slows it; afterwards it runs
		-- faster until it's back.
		clock = math.min(target, clock + dt * EncounterConfig.CATCH_UP_SPEED * JuiceDirector.TimeScale())
	end
	self.RenderClock = clock
	return clock
end

-- Moves the hit reaction's springs back toward rest by dt.
local function settleReaction(enemy, dt: number)
	local omega = 2 * math.pi * REACTION.FREQUENCY
	local stiffness = omega * omega
	local damping = 2 * REACTION.DAMPING * omega
	local remaining = dt
	while remaining > 0 do
		local stepDt = math.min(remaining, MAX_REACTION_STEP)
		remaining -= stepDt
		enemy.LeanVelocity += (enemy.Lean * -stiffness - enemy.LeanVelocity * damping) * stepDt
		enemy.Lean += enemy.LeanVelocity * stepDt
		enemy.SquashVelocity += (-stiffness * enemy.Squash - damping * enemy.SquashVelocity) * stepDt
		enemy.Squash += enemy.SquashVelocity * stepDt
	end
	local maxLean = math.rad(REACTION.MAX_LEAN)
	if enemy.Lean.Magnitude > maxLean then
		enemy.Lean = enemy.Lean.Unit * maxLean
	end
	enemy.Squash = math.clamp(enemy.Squash, -REACTION.MAX_SQUASH, REACTION.MAX_SQUASH)
end

-- `dt` is on the slow-motion clock.
function EncounterContext:_Draw(enemy, clock: number, now: number, dt: number, frozen: boolean)
	if not frozen then
		enemy.KnockOffset += enemy.KnockVelocity * dt
		enemy.KnockVelocity *= math.exp(-EnemyBrain.KNOCKBACK_DECAY * dt)
		if os.clock() > enemy.KnockHoldUntil then
			enemy.KnockOffset *= math.exp(-EncounterConfig.KNOCKBACK_PREDICTION_FADE * dt)
		end
		settleReaction(enemy, dt)
	end

	-- The squash scales the whole model, from its feet.
	local scale = 1 + enemy.Squash
	if math.abs(enemy.Squash) > 0.001 then
		enemy.Model:ScaleTo(enemy.BaseScale * scale)
		enemy.Squashed = true
	elseif enemy.Squashed then
		enemy.Model:ScaleTo(enemy.BaseScale)
		enemy.Squashed = false
		scale = 1
	end
	local hipHeight = enemy.HipHeight * scale

	-- The next attack takes over once the clock is as close to its start as
	-- it always was when the server's message arrived.
	local queued = enemy.NextAttack
	if queued and clock >= queued.StartAt - EncounterConfig.INTERPOLATION_DELAY then
		self:_StartNextAttack(enemy)
	end
	local position, yaw = sampleAt(enemy.Samples, clock)
	local emerge = math.clamp((now - enemy.SpawnAt) / CombatConfig.HITTABLE_AFTER, 0, 1)
	local sink = (1 - emerge) * enemy.HipHeight * 2
	local center = position + enemy.KnockOffset + Vector3.new(0, hipHeight - sink, 0)
	local pose = CFrame.new(center) * CFrame.Angles(0, yaw, 0)
	local attack = enemy.Attack
	if attack then
		local offset, done = attack.Kind.Draw(enemy, attack, clock, now)
		if offset then
			pose *= offset
		end
		if done then
			self:_EndAttack(enemy)
		end
	end
	-- Persistent attacks it moved on from keep drawing what they leave (their
	-- pose is the new attack's business).
	for _, background in enemy.Background do
		background.Kind.Draw(enemy, background, clock, now)
	end
	for startAt, lingering in enemy.Lingering do
		if clock > lingering.LingerUntil + EncounterConfig.INTERPOLATION_DELAY then
			enemy.Lingering[startAt] = nil
		end
	end
	-- Leaning away from the hit, tipped over its feet.
	local lean = enemy.Lean.Magnitude
	if lean > 1e-4 then
		local feet = center - Vector3.yAxis * hipHeight
		local axis = UP:Cross(enemy.Lean / lean)
		pose = CFrame.new(feet) * CFrame.fromAxisAngle(axis, lean) * CFrame.new(-feet) * pose
	end
	enemy.Root.CFrame = pose
	enemy.RenderPosition = center

	if enemy.Animations and not frozen and not enemy.Iced and dt > 0 then
		-- Only moving forward counts: enemies walk the way they face, while
		-- knockback and crowding shove them backward or sideways.
		local last = enemy.LastPosition or position
		local forward = CFrame.Angles(0, yaw, 0).LookVector
		local speed = math.max(0, (position - last):Dot(forward)) / dt
		enemy.Speed += (speed - enemy.Speed) * math.min(1, dt * SPEED_SMOOTHING)
		enemy.Animations:SetMoving(enemy.Speed > JUICE.WALK_ANIMATION_MIN_SPEED)
	end
	enemy.LastPosition = position
end

function EncounterContext:_Step(dt: number)
	local now = serverNow()
	local clock = self:_AdvanceClock(dt)
	local frozen = JuiceDirector.IsFrozen()
	local scaledDt = dt * JuiceDirector.TimeScale()

	for _, enemy in self.Enemies do
		if not enemy.Alive then
			continue
		end
		if not enemy.Model and now >= enemy.SpawnAt then
			self:_BuildModel(enemy)
		end
		if enemy.Root then
			self:_Draw(enemy, clock, now, scaledDt, frozen)
			self:_UpdateIce(enemy, now)
		end
	end

	self:_StepRemains(clock, now)
	-- The local player against every attack's hazards, as drawn.
	LocalJudge.Step(self, clock)

	self:_ExpirePending()
	self.SinceFlush += dt
	if self.SinceFlush >= CombatConfig.HIT_FLUSH_INTERVAL then
		self.SinceFlush = 0
		self:_Flush()
	end
end

function EncounterContext:_Flush()
	if #self.Buffer == 0 then
		return
	end
	self.HitsRemote:FireServer(self.Buffer)
	self.Buffer = {}
end

------------------------------------------------------------------------
-- Combat context
------------------------------------------------------------------------

-- Whether the local player stands in the encounter's area box (flat). Only
-- they can hurt its enemies, as only they can be hurt by them; the server
-- checks the same (EncounterService's standsIn).
function EncounterContext:_StandsIn(encounter): boolean
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not encounter or not root or not encounter.AreaCFrame then
		return false
	end
	local offset = encounter.AreaCFrame:PointToObjectSpace(root.Position)
	return math.abs(offset.X) <= encounter.AreaSize.X / 2 and math.abs(offset.Z) <= encounter.AreaSize.Z / 2
end

-- Whether the local player can hit `enemy` right now.
function EncounterContext:_CanHit(enemy, now: number, standing: { [number]: boolean }): boolean
	if not enemy.Alive or now < enemy.HittableAt then
		return false
	end
	local inside = standing[enemy.EncounterId]
	if inside == nil then
		inside = self:_StandsIn(self.Encounters[enemy.EncounterId])
		standing[enemy.EncounterId] = inside
	end
	return inside
end

function EncounterContext:GetTargets(): { any }
	local now = serverNow()
	local targets = {}
	local standing = {}
	for _, enemy in self.Enemies do
		if enemy.Root and self:_CanHit(enemy, now, standing) then
			table.insert(targets, enemy)
		end
	end
	return targets
end

function EncounterContext:GetHittable(): { Instance }
	return { self.Folder }
end

function EncounterContext:TargetOf(part: BasePart): any?
	-- The enemy's model is the Folder's child the part sits under.
	local node: Instance? = part
	while node and node.Parent ~= self.Folder do
		node = node.Parent
	end
	local enemy = node and self.Enemies[node:GetAttribute(ENEMY_ID_ATTRIBUTE)]
	if enemy and self:_CanHit(enemy, serverNow(), {}) then
		return enemy
	end
	return nil
end

-- The record waiting to be sent for this attack: a gun's projectiles land
-- over several frames, and they all go up together when they can.
function EncounterContext:_RecordFor(intent)
	for _, record in self.Buffer do
		if record.Seq == intent.Seq then
			return record
		end
	end
	local record = {
		Seq = intent.Seq,
		WeaponId = intent.WeaponId,
		ChainStep = intent.ChainStep,
		-- A special attack's strike (AttackConfig).
		Strike = intent.Strike,
		Targets = {},
	}
	table.insert(self.Buffer, record)
	return record
end

function EncounterContext:ApplyHits(intent, contacts: { any }): { any }
	local weaponConfig = AttackConfig.Of(intent.WeaponId, intent.Strike)
	if not weaponConfig then
		return {}
	end
	local fullDamage = DamageMath.Compute(weaponConfig, intent.ChainStep)
	local power = PowerBoost.MultiplierOf(Players.LocalPlayer)

	-- One hit per enemy, however many of the contacts struck it.
	local hits = {}
	local hitOf = {}
	for _, contact in contacts do
		local enemy = contact.Target
		-- Pellets that land on an enemy already done for this frame aren't sent.
		if enemy:GetHealth() <= 0 then
			continue
		end
		-- A blast's contact (FireModes/Explosive) carries its falloff.
		local damage = if contact.Scale then DamageMath.Scaled(weaponConfig, intent.ChainStep, contact.Scale) else fullDamage
		damage = DamageMath.Boosted(damage, power)
		-- Rolled as the server will (CritService), so it shows at once.
		local crit = Crit.ForLocal(intent.Seq, enemy.Id)
		if crit then
			damage = DamageMath.Critical(damage)
		end
		enemy.PendingDamage += damage

		local pending = self.PendingHits[intent.Seq]
		if not pending then
			pending = { At = 0, Entries = {} }
			self.PendingHits[intent.Seq] = pending
		end
		pending.At = os.clock()
		table.insert(pending.Entries, { Enemy = enemy, Damage = damage })
		local record = self:_RecordFor(intent)
		table.insert(record.Targets, enemy.Id)
		-- The server checks every target against the one point it burst at.
		if contact.Blast then
			record.Blast = contact.Blast
		end
		-- An Area strike's shape, which the server checks every target against.
		if contact.Shape then
			record.Origin = contact.Shape.Origin
			record.Direction = contact.Shape.Direction
		end

		local hit = hitOf[enemy]
		if not hit then
			hit = {
				Target = enemy,
				Damage = 0,
				Count = 0,
				Position = enemy.RenderPosition + Vector3.new(0, enemy.HipHeight, 0),
				Contact = contact.Position,
				Blast = contact.Blast,
				Killed = false,
				-- Trusted on the spot; the server undoes the rare one it refuses.
				Confirmed = true,
				Crit = crit,
			}
			hitOf[enemy] = hit
			table.insert(hits, hit)
		end
		hit.Damage += damage
		hit.Count += 1
	end

	for _, hit in hits do
		if hit.Target:GetHealth() <= 0 then
			hit.Killed = true
			self:_Kill(hit.Target, false, localPlayer)
		end
	end
	return hits
end

------------------------------------------------------------------------
-- For the HUD
------------------------------------------------------------------------

-- The party's fight in this area, if it has one.
function EncounterContext:GetEncounterIn(areaName: string)
	for _, encounter in self.Encounters do
		if encounter.Area == areaName then
			return encounter
		end
	end
	return nil
end

-- Whether the local player stands in the fight's box (anything that grabs
-- the player, like a phase's camera or a pull, checks it first).
function EncounterContext:StandsIn(encounterId: number): boolean
	return self:_StandsIn(self.Encounters[encounterId])
end

-- The fight's living boss, if one is up.
function EncounterContext:GetBoss(encounterId: number)
	for _, enemy in self.Enemies do
		if enemy.EncounterId == encounterId and enemy.IsBoss and enemy.Alive then
			return enemy
		end
	end
	return nil
end

-- How many of a fight's enemies are still alive on this client (the HUD's
-- zombies-left count, the locked walls' "has it started" check).
function EncounterContext:GetAliveCount(encounterId: number): number
	local count = 0
	for _, enemy in self.Enemies do
		if enemy.EncounterId == encounterId and enemy.Alive then
			count += 1
		end
	end
	return count
end

function EncounterContext:Destroy()
	for _, enemy in self.Enemies do
		self:_DestroyModel(enemy)
	end
	table.clear(self.Enemies)
	for _, remains in self.Remains do
		self:_EndAttack(remains, true)
	end
	table.clear(self.Remains)
	LocalJudge.Forget(self)
	self.Trove:Destroy()
end

return EncounterContext
