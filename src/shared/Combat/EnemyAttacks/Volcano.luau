--[[
	Volcano

	The Molten Colossus's phase 2 (EnemiesConfig Phases): when its health
	first drops below half it slams the ground, and a volcano bursts up out of
	the area at VolcanoX/VolcanoZ (the middle, moved off the boss if it stands
	there). Through it all (Windup and Recovery) the boss can't be hurt and
	doesn't fight (Invulnerable), and every party member standing in the area
	watches: the camera turns to the volcano as it rises and back after
	(Common/PhaseShot, which also holds them still and their weapon's fire).

	Then it's Persistent: until the boss dies, the volcano spits a blob of
	lava every DropInterval seconds that arcs out of its crater and lands
	FlightTime later, mostly somewhere at random in the area (never within
	VolcanoRadius + Radius of it) and every AimEvery-th within AimJitter studs
	of a player. A red circle (Common/GroundCircle) shows each landing spot
	WarnTime before it lands. It hits everyone within Radius of where it
	lands and splashes. The volcano is solid to players (once clear of it,
	Common/SolidWhenClear) and enemies walk around it (Obstacles); when the
	boss dies it crumbles.

	With a PullRadius it also drags each player standing in the area toward
	it at PullSpeed while within PullRadius (Common/PullZone, stopping
	PullStopShort from its middle): the Cosmic Behemoth's black hole. The
	same kind with other assets is Moldmaw's giant spore mushroom.

	The server picks each landing spot as it launches (Step), and tells the
	party (EnemyAttackUpdate). Its hazards (Shared.Combat.Hazards) are one
	circle per blob, each its own Group and KnockGroup. With a
	SummonAnimation set on the attack (Common/AttackAnimations, built so the
	slam lands at Windup) it plays that instead of its code pose. Its look is
	in EnemyAttacksConfig.Kinds.Volcano; the volcano (a MeshPart whose
	children move with it: its lava and the crater's smoke), the blob and the
	splash come from Shared.Assets.BossAttacks.<AssetFolder>.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)
local EncounterConfig = require(ReplicatedStorage.Shared.Configs.EncounterConfig)
local EnemiesConfig = require(ReplicatedStorage.Shared.Configs.EnemiesConfig)
local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local Arms = require(script.Parent.Common.Arms)
local AttackAnimations = require(script.Parent.Common.AttackAnimations)
local AttackAssets = require(script.Parent.Common.AttackAssets)
local Debris = require(script.Parent.Common.Debris)
local ease = require(script.Parent.Common.Ease)
local Effects = require(script.Parent.Parent.Juice.Effects)
local EnemyBrain = require(script.Parent.Parent.EnemyBrain)
local Fields = require(script.Parent.Common.Fields)
local GroundCircle = require(script.Parent.Common.GroundCircle)
local HoldStill = require(script.Parent.Common.HoldStill)
local Impact = require(script.Parent.Common.Impact)
local InArea = require(script.Parent.Common.InArea)
local JuiceDirector = require(script.Parent.Parent.Juice.JuiceDirector)
local PhaseShot = require(script.Parent.Common.PhaseShot)
local PullZone = require(script.Parent.Common.PullZone)
local SolidWhenClear = require(script.Parent.Common.SolidWhenClear)
local Stance = require(script.Parent.Common.Stance)
local WindupGlow = require(script.Parent.Common.WindupGlow)
local WorldFilter = require(script.Parent.Parent.WorldFilter)

local FLAT = Vector3.new(1, 0, 1)
local UP = Vector3.yAxis

local get = EnemyAttacksConfig.Get

type Config = { [string]: any }
type Drop = { X: number, Z: number, LaunchAt: number, LandAt: number }

local Volcano = {}
Volcano.Persistent = true

------------------------------------------------------------------------
-- Server
------------------------------------------------------------------------

local positive = Fields.Positive

function Volcano.Validate(config: Config, where: string)
	for _, field in { "Radius", "VolcanoRadius", "DropInterval", "FlightTime", "WarnTime", "AimEvery", "AimJitter" } do
		positive(config, field, where)
	end
	if not config.Invulnerable then
		error(`{where}: a Volcano attack must be Invulnerable, so the boss can't be hurt through its cutscene`)
	end
	if config.WarnTime > config.FlightTime + get(config, "LaunchLead") then
		error(`{where}: its WarnTime must fit in its FlightTime, or a circle would show before its spot is known`)
	end
	-- A landed blob's record must outlast the window late hit reports are
	-- taken in, or they'd find no hazard.
	local reportWindow = CombatConfig.HAZARDS.INSTANT + EncounterConfig.INTERPOLATION_DELAY + CombatConfig.HAZARDS.LATE
	if get(config, "DropKeep") <= reportWindow then
		error(`{where}: its DropKeep must be above the late-report window ({reportWindow}s)`)
	end
	-- The volcano rises after the slam, then the camera eases back; clients
	-- draw INTERPOLATION_DELAY behind.
	local show = get(config, "RiseTime") + get(config, "CameraEaseTime") + EncounterConfig.INTERPOLATION_DELAY
	if (config.Recovery or 0) < show then
		error(`{where}: its Recovery must cover RiseTime, CameraEaseTime and the drawing delay ({show}s)`)
	end
	if get(config, "CameraEaseTime") * 2 > config.Windup + (config.Recovery or 0) then
		error(`{where}: its CameraEaseTime, there and back, must fit in its Windup and Recovery`)
	end
	if config.PullRadius ~= nil then
		positive(config, "PullRadius", where)
		positive(config, "PullSpeed", where)
	end
	AttackAnimations.Check(config, { "SummonAnimation" }, where)
	AttackAssets.Check(config.AssetFolder, get(config, "VolcanoAsset"), where)
	AttackAssets.Check(config.AssetFolder, get(config, "BlobAsset"), where)
	AttackAssets.Check(config.AssetFolder, get(config, "SplashAsset"), where)
	for _, name in get(config, "DebrisAssets") do
		AttackAssets.Check(config.AssetFolder, name, where)
	end
end

-- The volcano rises in the middle of the area, or as near as it can be
-- while clear of the boss.
function Volcano.Plan(enemy, config: Config, context)
	local middle = context.Bounds.CFrame.Position * FLAT
	local fromBoss = middle - enemy.Position * FLAT
	local clearance = config.VolcanoRadius + (enemy.Config.Radius or 0) + get(config, "BossClearance")
	local spot = middle
	if fromBoss.Magnitude < clearance then
		local away = if fromBoss.Magnitude > 0.01 then fromBoss.Unit else Vector3.xAxis
		spot = EnemyBrain.ClampToBounds(enemy.Position * FLAT + away * clearance, context.Bounds)
	end
	local facing = (spot - enemy.Position * FLAT)
	facing = if facing.Magnitude > 0.01 then facing.Unit else enemy.Facing
	return {
		X = enemy.Position.X,
		Z = enemy.Position.Z,
		DirX = facing.X,
		DirZ = facing.Z,
		VolcanoX = spot.X,
		VolcanoZ = spot.Z,
	}
end

-- A random spot in the area for a blob, clear of the volcano.
local function randomSpot(config: Config, plan, context): Vector3
	local volcano = Vector3.new(plan.VolcanoX, 0, plan.VolcanoZ)
	local spot = volcano
	for _ = 1, get(config, "SpotTries") do
		spot = EnemyBrain.RandomPoint(context.Bounds)
		if (spot - volcano).Magnitude > config.VolcanoRadius + config.Radius then
			break
		end
	end
	return spot
end

-- Where the next blob lands: every AimEvery-th near a player standing in
-- the area, the rest anywhere.
local function chooseSpot(config: Config, attack, context): Vector3
	local plan = attack.Plan
	local targets = context.Targets
	if attack.DropCount % config.AimEvery == 0 and #targets > 0 then
		local target = targets[math.random(#targets)]
		local angle = math.random() * math.pi * 2
		local spot = target.Root.Position + Vector3.new(math.cos(angle), 0, math.sin(angle)) * (math.random() * config.AimJitter)
		return EnemyBrain.ClampToBounds(spot * FLAT, context.Bounds) * FLAT
	end
	return randomSpot(config, plan, context)
end

-- Through the cutscene it stands still facing the volcano. Then, running on
-- after the attack, it launches a blob every DropInterval, telling the party
-- where it lands: { N, X, Z, LaunchAt, LandAt }.
function Volcano.Step(enemy, attack, now: number, context)
	local plan, config = attack.Plan, attack.Config
	if now < attack.EndsAt then
		HoldStill(enemy, plan, plan.DirX, plan.DirZ)
		return nil
	end
	attack.Drops = attack.Drops or {}
	attack.NextDropAt = attack.NextDropAt or attack.EndsAt
	attack.DropCount = attack.DropCount or 0
	if now < attack.NextDropAt then
		return nil
	end
	-- Never behind `now`: a fight that paused (nobody inside) doesn't make up
	-- the drops it missed in one burst when someone comes back.
	attack.NextDropAt = math.max(attack.NextDropAt + config.DropInterval, now)
	attack.DropCount += 1
	for n, drop in attack.Drops do
		if drop.LandAt < now - get(config, "DropKeep") then
			attack.Drops[n] = nil
		end
	end
	local spot = chooseSpot(config, attack, context)
	local launchAt = now + get(config, "LaunchLead")
	local drop = { X = spot.X, Z = spot.Z, LaunchAt = launchAt, LandAt = launchAt + config.FlightTime }
	attack.Drops[attack.DropCount] = drop
	return { N = attack.DropCount, X = drop.X, Z = drop.Z, LaunchAt = drop.LaunchAt, LandAt = drop.LandAt }
end

-- The volcano, for enemies to walk around.
function Volcano.Obstacles(attack): { { Center: Vector3, Radius: number } }
	local plan = attack.Plan
	return { { Center = Vector3.new(plan.VolcanoX, 0, plan.VolcanoZ), Radius = attack.Config.VolcanoRadius } }
end

------------------------------------------------------------------------
-- Both
------------------------------------------------------------------------

-- One circle per blob whose spot is known, dangerous the moment it lands.
function Volcano.Hazards(attack)
	local config = attack.Config
	local drops: { [number]: Drop } = attack.Drops or (attack.State and attack.State.Drops) or {}
	local hazards = {}
	for n, drop in drops do
		local center = Vector3.new(drop.X, 0, drop.Z)
		hazards[n] = {
			Shape = "Circle",
			Center = center,
			Radius = config.Radius,
			From = drop.LandAt,
			To = drop.LandAt + CombatConfig.HAZARDS.INSTANT,
			Damage = config.Damage,
			Group = `Drop{n}`,
			KnockGroup = `Drop{n}`,
			KnockFrom = center,
		}
	end
	return hazards
end

------------------------------------------------------------------------
-- Client
------------------------------------------------------------------------

function Volcano.Update(_enemy, attack, update)
	if typeof(update) ~= "table" then
		return
	end
	for _, field in { "N", "X", "Z", "LaunchAt", "LandAt" } do
		if typeof(update[field]) ~= "number" then
			return
		end
	end
	local state = attack.State
	state.Drops = state.Drops or {}
	state.Drops[update.N] = { X = update.X, Z = update.Z, LaunchAt = update.LaunchAt, LandAt = update.LandAt }
end

local function attackEnd(attack): number
	return EnemiesConfig.AttackEnd(attack.Config, attack.LandsAt, attack.Plan)
end

-- The volcano's base on the ground.
local function volcanoGround(enemy, plan): Vector3
	return Vector3.new(plan.VolcanoX, enemy:GroundAt(plan.VolcanoX, plan.VolcanoZ), plan.VolcanoZ)
end

-- Where the volcano stands once risen, and where it starts, buried.
local function volcanoFrames(config: Config, ground: Vector3, part: BasePart): (CFrame, CFrame)
	local final = CFrame.new(ground + UP * (part.Size.Y / 2 - get(config, "VolcanoSink")))
	return final, final - UP * part.Size.Y
end

-- The crater's top, where blobs leave from.
local function craterOf(state): Vector3
	local volcano = state.Volcano :: BasePart
	local crater = volcano:FindFirstChild("Crater", true)
	if crater and crater:IsA("Attachment") then
		return crater.WorldPosition
	end
	return volcano.Position + UP * (volcano.Size.Y / 2)
end

-- The volcano bursting out of the ground: shaking up from below over
-- RiseTime, throwing rocks and dust, then solid once it's up.
local function rise(enemy, attack, clock: number)
	local config, plan, state = attack.Config, attack.Plan, attack.State
	if not state.Volcano then
		local volcano = AttackAssets.Clone(config.AssetFolder, get(config, "VolcanoAsset"))
		local ground = volcanoGround(enemy, plan)
		state.Ground = ground
		state.Final, state.Buried = volcanoFrames(config, ground, volcano)
		volcano.CFrame = state.Buried
		volcano.Parent = WorldFilter.PropsFolder()
		state.Volcano = volcano
		state.RiseSound = JuiceDirector.PlaySound(get(config, "RiseSound"), 0.05)
		Impact.Land(config, ground)
	end
	local alpha = (clock - attack.LandsAt) / get(config, "RiseTime")
	if alpha >= 1 then
		if not state.Risen then
			state.Risen = true
			-- The rumble loops; it's over once the volcano is up.
			JuiceDirector.StopSound(state.RiseSound, EnemyAttacksConfig.SOUND_FADE)
			state.RiseSound = nil
			state.Volcano.CFrame = state.Final
			SolidWhenClear.Turn(state.Volcano)
			Debris.Throw(state.DebrisSettings, state.Ground, get(config, "VolcanoRadius") * 0.6, get(config, "RisenDebris"))
			JuiceDirector.PlaySound(get(config, "RisenSound"), 0.05)
			local distance = Impact.DistanceTo(state.Ground)
			if distance < get(config, "ImpactRange") then
				JuiceDirector.Shake(get(config, "RisenShake") * (1 - distance / get(config, "ImpactRange")))
			end
		end
		return
	end
	-- Rising with a judder, rocks and dust bursting off it.
	local eased = ease(alpha, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local judder = get(config, "RiseJudder") * (1 - eased)
	state.Volcano.CFrame = state.Buried:Lerp(state.Final, eased)
		* CFrame.new((math.random() - 0.5) * judder, 0, (math.random() - 0.5) * judder)
	if clock - (state.DebrisAt or 0) >= get(config, "DebrisInterval") then
		state.DebrisAt = clock
		Debris.Throw(state.DebrisSettings, state.Ground, get(config, "VolcanoRadius"), get(config, "DebrisPerBurst"))
		Effects.Burst(state.Ground + UP, get(config, "DustColor"), get(config, "DustParticles"))
	end
	local distance = Impact.DistanceTo(state.Ground)
	if distance < get(config, "ImpactRange") then
		JuiceDirector.Shake(get(config, "RiseShake") * (1 - distance / get(config, "ImpactRange")))
	end
end

-- The camera for the cutscene (Common/PhaseShot): watching the volcano from
-- the player's side, creeping in as it rises.
local function film(enemy, attack, clock: number)
	local config, plan = attack.Config, attack.Plan
	PhaseShot.Update(enemy, attack, clock, attackEnd(attack), get(config, "CameraEaseTime"), function(now: number, from: CFrame): CFrame
		local volcano = Vector3.new(plan.VolcanoX, 0, plan.VolcanoZ)
		local ground = volcanoGround(enemy, plan)
		local side = (from.Position - volcano) * FLAT
		side = if side.Magnitude > 0.01 then side.Unit else Vector3.zAxis
		local creep = math.clamp((now - attack.LandsAt) / get(config, "RiseTime"), 0, 1)
		local distance = get(config, "CameraDistance") - get(config, "CameraCreep") * creep
		local eye = ground + side * distance + UP * get(config, "CameraHeight")
		return CFrame.lookAt(eye, ground + UP * get(config, "CameraLookHeight"))
	end)
end

-- A blob landing: its splash pops up and sinks away, and it bursts.
local function splash(enemy, attack, entry)
	local config = attack.Config
	local part = AttackAssets.Clone(config.AssetFolder, get(config, "SplashAsset"))
	local size = part.Size * get(config, "SplashScale")
	part.Size = size * 0.3
	local rest = CFrame.new(entry.Ground + UP * (size.Y / 2 - get(config, "SplashSink"))) * CFrame.Angles(0, math.random() * math.pi * 2, 0)
	part.CFrame = rest
	part.Parent = WorldFilter.PropsFolder()
	local popTime = get(config, "SplashPopTime")
	TweenService:Create(part, TweenInfo.new(popTime, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = size }):Play()
	local fade = get(config, "SplashTime")
	task.delay(popTime, function()
		TweenService:Create(part, TweenInfo.new(fade, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			CFrame = rest - UP * size.Y,
			Transparency = 1,
		}):Play()
		task.delay(fade, function()
			part:Destroy()
		end)
	end)
	Effects.Burst(entry.Ground + UP, get(config, "LavaColor"), get(config, "SplashParticles"))
	Impact.Land(config, entry.Ground)
end

local function removeFlight(entry)
	if entry.Circle then
		entry.Circle:Destroy()
		entry.Circle = nil
	end
	if entry.Blob then
		entry.Blob:Destroy()
		entry.Blob = nil
	end
end

-- Every blob the server has launched: its circle WarnTime before it lands
-- (server time), its arc out of the crater and its splash (render clock).
local function shower(enemy, attack, clock: number, now: number)
	local config, state = attack.Config, attack.State
	state.Drops = state.Drops or {}
	for n, drop in state.Drops do
		local entry = state.Flights[n]
		if not entry then
			if drop.LandAt < now - get(config, "DropKeep") then
				state.Drops[n] = nil
				state.Landed[n] = nil
			elseif not state.Landed[n] then
				entry = { Ground = Vector3.new(drop.X, enemy:GroundAt(drop.X, drop.Z), drop.Z) }
				state.Flights[n] = entry
			end
		end
		if not entry then
			continue
		end

		local warnFrom = drop.LandAt - config.WarnTime
		if not entry.Circle and now >= warnFrom and now < drop.LandAt then
			entry.Circle = GroundCircle.new(config, entry.Ground, config.Radius)
		end
		if entry.Circle then
			entry.Circle:SetProgress((now - warnFrom) / config.WarnTime)
		end

		if clock >= drop.LaunchAt and not entry.Blob and clock < drop.LandAt then
			entry.Blob = AttackAssets.Clone(config.AssetFolder, get(config, "BlobAsset"))
			entry.Blob.Size *= get(config, "BlobScale")
			entry.Blob.Parent = WorldFilter.PropsFolder()
			entry.From = craterOf(state)
			entry.Spin = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * get(config, "BlobSpin")
			if Impact.DistanceTo(entry.From) < get(config, "ImpactRange") then
				JuiceDirector.PlaySound(get(config, "LaunchSound"), 0.1)
			end
			Effects.Burst(entry.From, get(config, "LavaColor"), get(config, "LaunchParticles"))
		end
		if entry.Blob then
			local alpha = math.clamp((clock - drop.LaunchAt) / (drop.LandAt - drop.LaunchAt), 0, 1)
			local arc = get(config, "ArcHeight") * 4 * alpha * (1 - alpha)
			local position = entry.From:Lerp(entry.Ground, alpha) + UP * arc
			local turn = entry.Spin * (clock - drop.LaunchAt)
			entry.Blob.CFrame = CFrame.new(position) * CFrame.Angles(turn.X, turn.Y, turn.Z)
		end
		if clock >= drop.LandAt then
			state.Landed[n] = true
			removeFlight(entry)
			state.Flights[n] = nil
			splash(enemy, attack, entry)
		end
	end
end

-- The code pose: arms raised high through the wind-up, slammed down at
-- Windup, held while the volcano rises, then back.
local function codePose(enemy, attack, clock: number): CFrame
	return Stance.Slam(enemy, attack, clock, attackEnd(attack) - get(attack.Config, "SettleTime"))
end

-- With a PullRadius: the local player, standing in its area, dragged toward
-- it every frame once it's up.
local function pull(enemy, attack, clock: number)
	local config, state = attack.Config, attack.State
	local last = state.PulledAt
	state.PulledAt = clock
	if not config.PullRadius or not state.Ground or not last or not InArea.LocalPlayerIn(enemy) then
		return
	end
	PullZone.Step(state.Ground, config.PullRadius, config.PullSpeed, get(config, "PullStopShort"), math.max(clock - last, 0))
end

function Volcano.Draw(enemy, attack, clock: number, now: number): (CFrame?, boolean)
	local config, state = attack.Config, attack.State
	if not state.Flights then
		state.Flights, state.Landed = {}, {}
		state.DebrisSettings = {
			Folder = config.AssetFolder,
			Names = get(config, "DebrisAssets"),
			Speed = get(config, "DebrisSpeed"),
			Spread = get(config, "DebrisSpread"),
			Life = get(config, "DebrisLife"),
			Scale = get(config, "DebrisScale"),
		}
	end
	if clock >= attack.LandsAt then
		rise(enemy, attack, clock)
		pull(enemy, attack, clock)
	end
	shower(enemy, attack, clock, now)
	-- Running on after it ended: its pose is the new attack's business.
	if attack.Background then
		PhaseShot.Stop(attack)
		return nil, false
	end
	film(enemy, attack, clock)

	local glowing = WindupGlow.Update(enemy, attack, clock)
	if clock < attack.StartAt then
		return nil, false
	end
	local done = clock >= attackEnd(attack)
	if done then
		PhaseShot.Stop(attack)
	end
	if state.Animated == nil then
		state.Animated = AttackAnimations.Available(enemy, config.SummonAnimation)
	end
	if state.Animated then
		AttackAnimations.Play(enemy, state, config.SummonAnimation, clock - attack.StartAt)
		return nil, done and not glowing
	end
	if done then
		Arms.Lower(state.Arms)
		return nil, not glowing
	end
	return codePose(enemy, attack, clock), false
end

-- The boss died or the fight ended: the volcano crumbles into the ground,
-- whatever's in the air is gone, and the camera is given back.
function Volcano.Stop(enemy, attack)
	local config, state = attack.Config, attack.State
	PhaseShot.Stop(attack)
	for n, entry in state.Flights or {} do
		removeFlight(entry)
		state.Flights[n] = nil
	end
	JuiceDirector.StopSound(state.RiseSound, EnemyAttacksConfig.SOUND_FADE)
	state.RiseSound = nil
	local volcano = state.Volcano
	if volcano then
		state.Volcano = nil
		SolidWhenClear.Release(volcano)
		local ground = state.Ground or volcano.Position
		Debris.Throw(state.DebrisSettings, ground, get(config, "VolcanoRadius") * 0.6, get(config, "RisenDebris"))
		Effects.Burst(ground + UP * 2, get(config, "DustColor"), get(config, "DustParticles"))
		local crumble = get(config, "CrumbleTime")
		TweenService:Create(volcano, TweenInfo.new(crumble, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			CFrame = volcano.CFrame - UP * volcano.Size.Y,
		}):Play()
		task.delay(crumble, function()
			volcano:Destroy()
		end)
	end
	AttackAnimations.StopAll(enemy, state)
	Arms.Lower(state.Arms)
	WindupGlow.Stop(enemy)
end

return Volcano
