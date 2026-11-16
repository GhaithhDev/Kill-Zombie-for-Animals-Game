--[[
	RollingLog

	The Thornstalker's Rolling Log. It turns to a member between MinDistance
	and MaxDistance, rips a log out of the ground in front of it (over
	LiftTime) and holds it overhead, then bowls it: over ThrowTime, ending at
	Windup, the log swings down onto the ground StartForward studs ahead of
	it and rolls away toward where that member stood at RollSpeed, straight to
	the edge of the area (at most MaxRoll studs). There it smashes into bark
	chunks and leaves.

	A red strip (Common/GroundStrip) HitWidth wide (the log's length) shows
	the whole lane, filling through the wind-up and staying until the log has
	passed. Sidestep out of the lane, or jump the log as it reaches you.

	Its hazard (Shared.Combat.Hazards) is a Box HitDepth deep and HitWidth
	wide rolling down the lane with the Airborne dodge, so a jump clears it;
	a hit player is thrown forward along the roll. With a LiftAnimation set on
	the attack (Common/AttackAnimations, built so the bowl ends at Windup) it
	plays that instead of its code pose (arms, lean). The log is drawn where
	the animation's hands would hold it (HoldOffset from the root), not
	welded to them, so it reads the same with either. Its look is in
	EnemyAttacksConfig.Kinds.RollingLog; the log and chunks come from
	Shared.Assets.BossAttacks.<AssetFolder> (Common/AttackAssets).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EncounterConfig = require(ReplicatedStorage.Shared.Configs.EncounterConfig)
local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local Arms = require(script.Parent.Common.Arms)
local AttackAnimations = require(script.Parent.Common.AttackAnimations)
local AttackAssets = require(script.Parent.Common.AttackAssets)
local Debris = require(script.Parent.Common.Debris)
local ease = require(script.Parent.Common.Ease)
local Effects = require(script.Parent.Parent.Juice.Effects)
local EnemyBrain = require(script.Parent.Parent.EnemyBrain)
local GroundStrip = require(script.Parent.Common.GroundStrip)
local Hazards = require(script.Parent.Parent.Hazards)
local HoldStill = require(script.Parent.Common.HoldStill)
local Impact = require(script.Parent.Common.Impact)
local JuiceDirector = require(script.Parent.Parent.Juice.JuiceDirector)
local Lean = require(script.Parent.Common.Lean)
local WindupGlow = require(script.Parent.Common.WindupGlow)
local WorldFilter = require(script.Parent.Parent.WorldFilter)

local FLAT = Vector3.new(1, 0, 1)
local UP = Vector3.yAxis

local get = EnemyAttacksConfig.Get

local RollingLog = {}

------------------------------------------------------------------------
-- Server
------------------------------------------------------------------------

function RollingLog.Validate(config, where: string)
	for _, field in { "MinDistance", "MaxDistance", "StartForward", "RollSpeed", "MaxRoll", "HitWidth", "HitDepth" } do
		if typeof(config[field]) ~= "number" or config[field] <= 0 then
			error(`{where}: a RollingLog attack needs a {field}, above 0`)
		end
	end
	if config.MaxDistance <= config.MinDistance then
		error(`{where}: its MaxDistance must be above its MinDistance`)
	end
	local lift, throw = get(config, "LiftTime"), get(config, "ThrowTime")
	if lift <= 0 or throw <= 0 or lift + throw > config.Windup then
		error(`{where}: its LiftTime and ThrowTime must be above 0 and fit in its Windup`)
	end
	-- The log belongs to the attack (its hazard and its drawing), so the
	-- next attack mustn't start until the longest roll has smashed, as
	-- clients draw it INTERPOLATION_DELAY behind.
	local busy = math.max(config.MaxRoll / config.RollSpeed, get(config, "SettleTime")) + EncounterConfig.INTERPOLATION_DELAY
	if (config.Recovery or 0) < busy then
		error(`{where}: its Recovery must cover its longest roll (MaxRoll / RollSpeed) or SettleTime, and the drawing delay ({busy}s)`)
	end
	AttackAnimations.Check(config, { "LiftAnimation" }, where)
	AttackAssets.Check(config.AssetFolder, get(config, "LogAsset"), where)
	for _, name in get(config, "ChunkAssets") do
		AttackAssets.Check(config.AssetFolder, name, where)
	end
end

function RollingLog.Plan(enemy, config, context)
	local chosen, chosenDistance = nil, math.huge
	for _, target in context.Targets do
		local distance = ((target.Root.Position - enemy.Position) * FLAT).Magnitude
		if distance >= config.MinDistance and distance <= config.MaxDistance and distance < chosenDistance then
			chosen, chosenDistance = target, distance
		end
	end
	if not chosen then
		return nil
	end
	local direction = ((chosen.Root.Position - enemy.Position) * FLAT).Unit
	local start = EnemyBrain.ClampToBounds(enemy.Position + direction * config.StartForward, context.Bounds)
	local roll = math.min(EnemyBrain.DistanceToEdge(start, direction, context.Bounds), config.MaxRoll)
	if roll < chosenDistance - config.StartForward then
		-- Too close to the wall to reach them.
		return nil
	end
	return {
		X = enemy.Position.X,
		Z = enemy.Position.Z,
		DirX = direction.X,
		DirZ = direction.Z,
		StartX = start.X,
		StartZ = start.Z,
		Roll = roll,
	}
end

-- Stands still facing the lane for the whole attack.
function RollingLog.Step(enemy, attack)
	local plan = attack.Plan
	HoldStill(enemy, plan, plan.DirX, plan.DirZ)
end

------------------------------------------------------------------------
-- Both
------------------------------------------------------------------------

local function rollTime(attack): number
	return attack.Plan.Roll / attack.Config.RollSpeed
end

-- Studs the log has rolled by `t` (server or render clock).
local function rolledAt(attack, t: number): number
	return math.clamp((t - attack.LandsAt) * attack.Config.RollSpeed, 0, attack.Plan.Roll)
end

function RollingLog.Hazards(attack)
	local config, plan = attack.Config, attack.Plan
	local start = Vector3.new(plan.StartX, 0, plan.StartZ)
	local direction = Vector3.new(plan.DirX, 0, plan.DirZ)
	return {
		{
			Shape = "Box",
			Center = function(t: number): Vector3
				return start + direction * rolledAt(attack, t)
			end,
			Direction = direction,
			Length = config.HitDepth,
			Width = config.HitWidth,
			From = attack.LandsAt,
			To = attack.LandsAt + rollTime(attack),
			Dodge = "Airborne",
			Damage = config.Damage,
			-- Thrown forward, the way it rolls.
			KnockFrom = Hazards.Forward(direction),
		},
	}
end

------------------------------------------------------------------------
-- Client
------------------------------------------------------------------------

-- The log lying across the lane at `ground` (its long side, X, across the
-- roll), turned `spin` radians about that side.
local function lyingAt(direction: Vector3, center: Vector3, spin: number): CFrame
	local across = direction:Cross(UP)
	return CFrame.fromMatrix(center, across, UP) * CFrame.Angles(-spin, 0, 0)
end

-- Where the log is held overhead, at `clock`, from the root as drawn.
local function heldAt(enemy, config, plan): CFrame
	local direction = Vector3.new(plan.DirX, 0, plan.DirZ)
	local root = enemy.Root.Position
	local offset = get(config, "HoldOffset") * (enemy.BaseScale or 1)
	return CFrame.fromMatrix(root + UP * offset.Y + direction * -offset.Z, direction:Cross(UP), UP)
end

-- Bark chunks and leaves where the log smashes; real physics carries the
-- chunks, and they fade and go on their own.
local function smash(config, at: Vector3, direction: Vector3)
	Debris.Throw({
		Folder = config.AssetFolder,
		Names = get(config, "ChunkAssets"),
		Speed = get(config, "ChunkSpeed"),
		SpeedMin = 0.6,
		SpeedMax = 1.2,
		Spread = get(config, "ChunkSpread"),
		Life = get(config, "ChunkLife"),
		Scale = get(config, "ChunkScale"),
		-- Carried on the way it was rolling.
		Push = direction * get(config, "ChunkSpread"),
		Scatter = 1.5,
	}, at - UP, 0, get(config, "Chunks"))
	Effects.Burst(at, get(config, "LeafColor"), get(config, "SmashLeafParticles"))
	local range = get(config, "ImpactRange")
	local distance = Impact.DistanceTo(at)
	Effects.Burst(at, get(config, "DustColor"), get(config, "DustParticles"))
	if distance < range then
		JuiceDirector.PlaySound(get(config, "SmashSound"), 0.05)
		JuiceDirector.Shake(get(config, "SmashShake") * (1 - distance / range))
	end
end

local function removeStrip(state)
	if state.Strip then
		state.Strip:Destroy()
		state.Strip = nil
	end
end

local function removeLog(state)
	if state.Log then
		state.Log:Destroy()
		state.Log = nil
	end
end

-- The log at `clock`: rising out of the ground into the hands, held
-- overhead, swung down onto the lane, then rolling down it.
local function placeLog(enemy, attack, clock: number)
	local config, plan, state = attack.Config, attack.Plan, attack.State
	local log = state.Log :: BasePart
	local direction = Vector3.new(plan.DirX, 0, plan.DirZ)
	local radius = log.Size.Y / 2
	local start = Vector3.new(plan.StartX, enemy:GroundAt(plan.StartX, plan.StartZ), plan.StartZ)
	local onLane = lyingAt(direction, start + UP * radius, 0)
	local held = heldAt(enemy, config, plan)
	local liftEnd = attack.StartAt + get(config, "LiftTime")
	local throwStart = attack.LandsAt - get(config, "ThrowTime")
	if clock < liftEnd then
		-- Ripped up from where it lies in front of it, buried, into the hands.
		local buried = Vector3.new(plan.X, 0, plan.Z) + direction * get(config, "RipForward")
		local ground = Vector3.new(buried.X, enemy:GroundAt(buried.X, buried.Z), buried.Z)
		local from = lyingAt(direction, ground - UP * radius, 0)
		local alpha = ease((clock - attack.StartAt) / get(config, "LiftTime"), Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		log.CFrame = from:Lerp(held, alpha)
	elseif clock < throwStart then
		-- Held overhead, shaking with the strain.
		local shake = get(config, "HoldShake")
		log.CFrame = held * CFrame.new((math.random() - 0.5) * shake, (math.random() - 0.5) * shake, 0)
	elseif clock < attack.LandsAt then
		-- Swung down over its head onto the lane, on an arc.
		local alpha = ease((clock - throwStart) / get(config, "ThrowTime"), Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		local arc = math.sin(alpha * math.pi) * get(config, "ThrowArc")
		log.CFrame = held:Lerp(onLane, alpha) + UP * arc
	else
		local rolled = rolledAt(attack, clock)
		local center = start + direction * rolled + UP * radius
		local bounce = math.abs(math.sin(rolled / (radius * 2) * math.pi)) * get(config, "RollBounce")
		log.CFrame = lyingAt(direction, center + UP * bounce, rolled / radius)
	end
end

-- The log's own effects on the clock the body is drawn at: the rip, the
-- landing, dust as it rolls, the smash at the end.
local function logEvents(enemy, attack, clock: number)
	local config, plan, state = attack.Config, attack.Plan, attack.State
	local direction = Vector3.new(plan.DirX, 0, plan.DirZ)
	if not state.Ripped then
		state.Ripped = true
		local spot = Vector3.new(plan.X, 0, plan.Z) + direction * get(config, "RipForward")
		Effects.Burst(Vector3.new(spot.X, enemy:GroundAt(spot.X, spot.Z), spot.Z) + UP, get(config, "DustColor"), get(config, "RipParticles"))
		if Impact.DistanceTo(spot) < get(config, "ImpactRange") then
			JuiceDirector.PlaySound(get(config, "RipSound"), 0.05)
		end
	end
	if clock >= attack.LandsAt and not state.Landed then
		state.Landed = true
		Impact.Land(config, Vector3.new(plan.StartX, enemy:GroundAt(plan.StartX, plan.StartZ), plan.StartZ))
		local start = Vector3.new(plan.StartX, 0, plan.StartZ)
		if Impact.DistanceTo(start) < get(config, "ImpactRange") then
			state.Rumble = JuiceDirector.PlaySound(get(config, "RollSound"), 0.05)
		end
	end
	local rollEnd = attack.LandsAt + rollTime(attack)
	if state.Landed and clock < rollEnd and state.Log and clock - (state.TrailAt or 0) >= get(config, "TrailInterval") then
		state.TrailAt = clock
		local at = state.Log.Position
		Effects.Burst(Vector3.new(at.X, enemy:GroundAt(at.X, at.Z), at.Z) + UP * 0.5, get(config, "DustColor"), get(config, "TrailParticles"))
	end
	if clock >= rollEnd and not state.Smashed then
		state.Smashed = true
		local at = if state.Log then state.Log.Position else Vector3.new(plan.StartX, 0, plan.StartZ) + direction * plan.Roll
		removeLog(state)
		JuiceDirector.StopSound(state.Rumble, EnemyAttacksConfig.SOUND_FADE)
		state.Rumble = nil
		smash(config, at, direction)
	end
end

-- The code pose: arms come up overhead as it lifts, hold, then swing
-- forward and down with a lunge as it bowls; back to standing after.
local function codePose(enemy, attack, clock: number): CFrame
	local config, state = attack.Config, attack.State
	local liftEnd = attack.StartAt + get(config, "LiftTime")
	local throwStart = attack.LandsAt - get(config, "ThrowTime")
	local raised, bowled = get(config, "RaisedForward"), get(config, "BowlForward")
	local rear, bowlLean = get(config, "RearLean"), get(config, "BowlLean")
	local forward, lean
	if clock < liftEnd then
		local alpha = ease((clock - attack.StartAt) / get(config, "LiftTime"), Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		forward, lean = raised * alpha, -rear * alpha
	elseif clock < throwStart then
		forward, lean = raised, -rear
	elseif clock < attack.LandsAt then
		local alpha = ease((clock - throwStart) / get(config, "ThrowTime"), Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		forward, lean = raised + (bowled - raised) * alpha, -rear + (rear + bowlLean) * alpha
	else
		local settle = ease((clock - attack.LandsAt) / get(config, "SettleTime"), Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
		forward, lean = bowled * (1 - settle), bowlLean * (1 - settle)
	end
	state.Arms = Arms.Pose(enemy.Model, state.Arms, forward, 0, 1, get(config, "ArmRig"))
	return Lean.Pose(enemy, 0, lean)
end

function RollingLog.Draw(enemy, attack, clock: number, now: number): (CFrame?, boolean)
	local config, plan, state = attack.Config, attack.Plan, attack.State
	local rollEnd = attack.LandsAt + rollTime(attack)

	-- The lane, by the server's time: full as the log lands, gone once it's
	-- smashed.
	if not state.Telegraphed then
		state.Telegraphed = true
		local start = Vector3.new(plan.StartX, enemy:GroundAt(plan.StartX, plan.StartZ), plan.StartZ)
		state.Strip = GroundStrip.new(config, start, Vector3.new(plan.DirX, 0, plan.DirZ), math.max(plan.Roll, 1), config.HitWidth)
	end
	if state.Strip then
		if now >= rollEnd then
			removeStrip(state)
		else
			state.Strip:SetProgress((now - attack.StartAt) / math.max(attack.LandsAt - attack.StartAt, 0.01))
		end
	end

	local glowing = WindupGlow.Update(enemy, attack, clock)
	if clock < attack.StartAt then
		return nil, false
	end
	if not state.Log and not state.Smashed then
		local log = AttackAssets.Clone(config.AssetFolder, get(config, "LogAsset"))
		log.Size *= get(config, "LogScale")
		log.Parent = WorldFilter.PropsFolder()
		state.Log = log
	end
	if state.Log then
		placeLog(enemy, attack, clock)
	end
	logEvents(enemy, attack, clock)

	-- It stands and watches the log go; the attack (and the strip) last
	-- until it smashes (Recovery covers the longest roll).
	local done = clock >= attack.LandsAt + get(config, "SettleTime") and state.Smashed
	if state.Animated == nil then
		state.Animated = AttackAnimations.Available(enemy, config.LiftAnimation)
	end
	if state.Animated then
		AttackAnimations.Play(enemy, state, config.LiftAnimation, clock - attack.StartAt)
		return nil, done and not glowing
	end
	if clock >= attack.LandsAt + get(config, "SettleTime") then
		Arms.Lower(state.Arms)
		return nil, done and not glowing
	end
	return codePose(enemy, attack, clock), false
end

function RollingLog.Stop(enemy, attack)
	local state = attack.State
	removeStrip(state)
	JuiceDirector.StopSound(state.Rumble, EnemyAttacksConfig.SOUND_FADE)
	state.Rumble = nil
	-- Called off part way (it died, froze, the fight ended): the log smashes
	-- where it is.
	if state.Log and not state.Smashed then
		state.Smashed = true
		local at = state.Log.Position
		local plan = attack.Plan
		removeLog(state)
		smash(attack.Config, at, Vector3.new(plan.DirX, 0, plan.DirZ))
	end
	AttackAnimations.StopAll(enemy, state)
	Arms.Lower(state.Arms)
	WindupGlow.Stop(enemy)
end

return RollingLog
