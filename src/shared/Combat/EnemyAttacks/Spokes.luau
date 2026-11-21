--[[
	Spokes

	Lanes racing out from the boss: the Thornstalker's Bramble Spokes, the
	Undead Yeti's Crystal Lanes, and the Molten Colossus's Explosive Lanes and
	Magma Fissure. It stomps at Windup, and along every lane at once, from
	InnerRadius studs out, something races outward at RunSpeed. The attack
	has Ticks waves, TickInterval apart, each turned WaveTurn degrees from the
	last; it stomps again for each. The lanes are laid out one of three ways:

	  Wheel (no Layout or SpreadAngle): with a member within TriggerRange it
	    goes; Spokes lanes like the spokes of a wheel, Length studs long,
	    turned to a random angle each time. The gaps between them are safe:
	    step into a gap, don't run away. WaveTurn defaults to half a gap, so a
	    second wave runs where the first's gaps were.
	  Fan (SpreadAngle set): it turns to a member between MinDistance and
	    MaxDistance and Spokes lanes fan out toward them, SpreadAngle degrees
	    apart with the middle one on them. Step out of the fan or into a gap.
	  Targets (Layout = "Targets"): one lane at each member between
	    MinDistance and MaxDistance (up to MaxTargets, nearest first), so it
	    goes for everyone at once. Sidestep your lane.
	A Fan or Targets lane reaches Overshoot studs past the member it aims at,
	at most Length and never past the area's edge; the plan carries each
	lane's angle and length. WaveTurn defaults to 0 for both.

	TelegraphTime before its wave, each lane lights up and fills
	(Common/GroundStrip). Then, by its SegmentStyle:
	  Rise (default)  RootAsset segments burst up along it from the inside
	                  out and a TipAsset clump bursts at its end; they stand
	                  RootHold and sink away, outliving the attack, never
	                  solid. Emitters on the asset (a fissure's flames) run
	                  while it stands. TipAsset false: a burst of dust instead.
	  Explode         a fireball (Juice/Effects.Fireball) every
	                  SegmentSpacing studs, one after another outward, and a
	                  bigger one at its end; with LavaBlast each over a lava
	                  blast (Common/LavaEffects, the Molten Colossus's lanes).
	  Rift            the lane burns open as a crack of lava
	                  (Common/LavaEffects), SegmentSpacing-stud stretches laid
	                  flush, standing like roots (the Magma Fissure).

	Its hazards (Shared.Combat.Hazards) are one Box per lane per wave that
	grows outward with the run; a player is hit once per wave (its Group).
	With BurnTime set, each lane keeps burning that long after its run ends
	(a fissure): another Box per lane that hurts BurnDamage every BurnRehit
	seconds without throwing (Knock false), judged after the attack ends too.
	With a StompAnimation set on the attack (Common/AttackAnimations, built so
	each stomp lands as its wave erupts) it plays that instead of its code
	pose (arms, lean, drop: Common/Stance). Its look is in
	EnemyAttacksConfig.Kinds.Spokes; the assets come from
	Shared.Assets.BossAttacks.<AssetFolder> (Common/AttackAssets).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local EncounterConfig = require(ReplicatedStorage.Shared.Configs.EncounterConfig)
local EnemiesConfig = require(ReplicatedStorage.Shared.Configs.EnemiesConfig)
local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local Arms = require(script.Parent.Common.Arms)
local AttackAnimations = require(script.Parent.Common.AttackAnimations)
local AttackAssets = require(script.Parent.Common.AttackAssets)
local Effects = require(script.Parent.Parent.Juice.Effects)
local EnemyBrain = require(script.Parent.Parent.EnemyBrain)
local Fields = require(script.Parent.Common.Fields)
local GroundStrip = require(script.Parent.Common.GroundStrip)
local HoldStill = require(script.Parent.Common.HoldStill)
local Impact = require(script.Parent.Common.Impact)
local JuiceDirector = require(script.Parent.Parent.Juice.JuiceDirector)
local LavaEffects = require(script.Parent.Common.LavaEffects)
local Stance = require(script.Parent.Common.Stance)
local WindupGlow = require(script.Parent.Common.WindupGlow)
local WorldFilter = require(script.Parent.Parent.WorldFilter)

local FLAT = Vector3.new(1, 0, 1)
local UP = Vector3.yAxis

local get = EnemyAttacksConfig.Get

type Config = { [string]: any }
type Lane = { Angle: number, Length: number }

local Spokes = {}

------------------------------------------------------------------------
-- Server
------------------------------------------------------------------------

-- "Wheel", "Fan" or "Targets" (see the header).
local function layoutOf(config: Config): string
	if config.Layout == "Targets" then
		return "Targets"
	elseif config.SpreadAngle ~= nil then
		return "Fan"
	end
	return "Wheel"
end

local SEGMENT_STYLES = { Rise = true, Explode = true, Rift = true }

local function isExplode(config: Config): boolean
	return get(config, "SegmentStyle") == "Explode"
end

local function isRift(config: Config): boolean
	return get(config, "SegmentStyle") == "Rift"
end

local positive = Fields.Positive

-- The fields only an aimed layout (Fan or Targets) has.
local function validateAimed(config: Config, where: string)
	positive(config, "MaxDistance", where)
	if typeof(config.MinDistance) ~= "number" or config.MinDistance < 0 or config.MinDistance >= config.MaxDistance then
		error(`{where}: its MinDistance must be at least 0 and under its MaxDistance`)
	end
	if config.Overshoot ~= nil and (typeof(config.Overshoot) ~= "number" or config.Overshoot < 0) then
		error(`{where}: its Overshoot must be at least 0`)
	end
	-- Further than Length, a player it picks could never be reached.
	if config.MaxDistance > config.Length then
		error(`{where}: its MaxDistance must be within its Length`)
	end
end

function Spokes.Validate(config: Config, where: string)
	for _, field in { "Length", "HitWidth", "RunSpeed" } do
		positive(config, field, where)
	end
	local layout = layoutOf(config)
	if layout == "Targets" then
		positive(config, "MaxTargets", where)
		validateAimed(config, where)
	else
		positive(config, "Spokes", where)
		if config.Spokes % 1 ~= 0 or config.Spokes < 2 then
			error(`{where}: its Spokes must be a whole number, at least 2`)
		end
	end
	if layout == "Fan" then
		positive(config, "SpreadAngle", where)
		validateAimed(config, where)
		if config.SpreadAngle * (config.Spokes - 1) >= 360 then
			error(`{where}: its fan (SpreadAngle x (Spokes - 1)) must be under 360 degrees`)
		end
		-- An even count would aim the middle gap, not a lane, at the target.
		if config.Spokes % 2 ~= 1 then
			error(`{where}: a fan's Spokes must be odd, so its middle lane is on the player it aims at`)
		end
	elseif layout == "Wheel" then
		positive(config, "TriggerRange", where)
	end
	if typeof(config.InnerRadius) ~= "number" or config.InnerRadius < 0 or config.InnerRadius >= config.Length then
		error(`{where}: its InnerRadius must be at least 0 and under its Length`)
	end
	if config.BurnTime ~= nil then
		for _, field in { "BurnTime", "BurnDamage", "BurnRehit" } do
			positive(config, field, where)
		end
	end
	local telegraph = get(config, "TelegraphTime")
	if telegraph <= 0 or telegraph > config.Windup then
		error(`{where}: its TelegraphTime must be above 0 and fit in its Windup, or the first wave runs unwarned`)
	end
	if (config.Ticks or 1) > 1 and telegraph > config.TickInterval then
		error(`{where}: its TelegraphTime must fit in its TickInterval, or a wave's lanes show before the last wave's run`)
	end
	local raise, slam = get(config, "RaiseTime"), get(config, "SlamTime")
	if raise <= 0 or slam <= 0 or raise + slam > config.Windup then
		error(`{where}: its RaiseTime and SlamTime must be above 0 and fit in its Windup`)
	end
	-- The last wave races out, then the pose holds and settles; clients draw
	-- INTERPOLATION_DELAY behind, and the next attack cuts it off. A burn
	-- outlasts the attack on its own.
	local run = (config.Length - config.InnerRadius) / config.RunSpeed
	local pose = EnemiesConfig.HitWindow(config) + math.max(run, get(config, "HoldTime")) + get(config, "SettleTime") + EncounterConfig.INTERPOLATION_DELAY
	if (config.Recovery or 0) < pose then
		error(`{where}: its Recovery must cover its waves, the last run or HoldTime, SettleTime and the drawing delay ({pose}s)`)
	end
	AttackAnimations.Check(config, { "StompAnimation" }, where)
	if not SEGMENT_STYLES[get(config, "SegmentStyle")] then
		error(`{where}: its SegmentStyle must be "Rise", "Explode" or "Rift"`)
	end
	if isExplode(config) or isRift(config) then
		if typeof(get(config, "SegmentSpacing")) ~= "number" or get(config, "SegmentSpacing") <= 0 then
			error(`{where}: its SegmentSpacing must be above 0`)
		end
	else
		AttackAssets.Check(config.AssetFolder, get(config, "RootAsset"), where)
	end
	if not isExplode(config) and config.TipAsset ~= false then
		AttackAssets.Check(config.AssetFolder, get(config, "TipAsset"), where)
	end
	local lavaBlast = get(config, "LavaBlast")
	if typeof(lavaBlast) ~= "boolean" then
		error(`{where}: its LavaBlast must be true or false`)
	elseif lavaBlast and not isExplode(config) then
		error(`{where}: LavaBlast only draws on an "Explode" SegmentStyle`)
	end
	for _, field in { "ExplodeCoreShare", "ExplodeCoreTimeShare" } do
		local value = get(config, field)
		if typeof(value) ~= "number" or value <= 0 then
			error(`{where}: its {field} must be above 0`)
		end
	end
end

-- Members between MinDistance and MaxDistance of the enemy, nearest first,
-- with how far each is.
local function membersInReach(enemy, config: Config, context): { { Target: any, Distance: number } }
	local list = {}
	for _, target in context.Targets do
		local distance = ((target.Root.Position - enemy.Position) * FLAT).Magnitude
		if distance >= config.MinDistance and distance <= config.MaxDistance then
			table.insert(list, { Target = target, Distance = distance })
		end
	end
	table.sort(list, function(a, b)
		return a.Distance < b.Distance
	end)
	return list
end

-- A lane from the enemy at `angle` (radians), reaching `distance` plus
-- Overshoot studs, at most Length and never past the area's edge, but never
-- shorter than a stud past InnerRadius.
local function aimedLane(enemy, config: Config, context, angle: number, distance: number): Lane
	local direction = Vector3.new(math.cos(angle), 0, math.sin(angle))
	local toEdge = EnemyBrain.DistanceToEdge(enemy.Position, direction, context.Bounds)
	local reach = math.min(distance + (config.Overshoot or 0), toEdge, config.Length)
	return { Angle = angle, Length = math.max(reach, math.min(config.InnerRadius + 1, config.Length)) }
end

local function angleTo(enemy, target): number
	local offset = (target.Root.Position - enemy.Position) * FLAT
	return math.atan2(offset.Z, offset.X)
end

function Spokes.Plan(enemy, config: Config, context)
	local layout = layoutOf(config)
	if layout == "Wheel" then
		for _, target in context.Targets do
			if ((target.Root.Position - enemy.Position) * FLAT).Magnitude <= config.TriggerRange then
				return {
					X = enemy.Position.X,
					Z = enemy.Position.Z,
					DirX = enemy.Facing.X,
					DirZ = enemy.Facing.Z,
					-- Radians the first wave is turned, so it can't be learned.
					Turn = math.random() * math.pi * 2,
				}
			end
		end
		return nil
	end

	local inReach = membersInReach(enemy, config, context)
	if #inReach == 0 then
		return nil
	end
	local nearest = inReach[1]
	local lanes: { Lane } = {}
	if layout == "Fan" then
		local gap = math.rad(config.SpreadAngle)
		local first = angleTo(enemy, nearest.Target) - gap * (config.Spokes - 1) / 2
		-- Every lane as long as the shortest, so the fan reads as one shape
		-- and none runs past the area's edge.
		local length = math.huge
		for spoke = 1, config.Spokes do
			local lane = aimedLane(enemy, config, context, first + (spoke - 1) * gap, nearest.Distance)
			lanes[spoke] = lane
			length = math.min(length, lane.Length)
		end
		for _, lane in lanes do
			lane.Length = length
		end
	else
		for index, entry in inReach do
			if index > config.MaxTargets then
				break
			end
			lanes[index] = aimedLane(enemy, config, context, angleTo(enemy, entry.Target), entry.Distance)
		end
	end
	local facing = ((nearest.Target.Root.Position - enemy.Position) * FLAT).Unit
	return { X = enemy.Position.X, Z = enemy.Position.Z, DirX = facing.X, DirZ = facing.Z, Lanes = lanes }
end

-- Stands still through every wave.
function Spokes.Step(enemy, attack)
	local plan = attack.Plan
	HoldStill(enemy, plan, plan.DirX, plan.DirZ)
end

------------------------------------------------------------------------
-- Both
------------------------------------------------------------------------

-- Server time wave `wave` erupts (render clock too).
local function eruptsAt(attack, wave: number): number
	return attack.LandsAt + (wave - 1) * (attack.Config.TickInterval or 0)
end

local function laneCount(attack): number
	local lanes = attack.Plan.Lanes
	return if lanes then #lanes else attack.Config.Spokes
end

-- The flat direction of lane `spoke` in wave `wave`.
local function laneDirection(attack, wave: number, spoke: number): Vector3
	local config, plan = attack.Config, attack.Plan
	local angle
	if plan.Lanes then
		angle = plan.Lanes[spoke].Angle + (wave - 1) * math.rad(config.WaveTurn or 0)
	else
		local waveTurn = math.rad(config.WaveTurn or 180 / config.Spokes)
		angle = plan.Turn + (wave - 1) * waveTurn + (spoke - 1) * (math.pi * 2 / config.Spokes)
	end
	return Vector3.new(math.cos(angle), 0, math.sin(angle))
end

-- Studs from its centre to the end of lane `spoke`: its own (aimed), or the
-- wheel's Length.
local function laneLength(attack, spoke: number): number
	local lanes = attack.Plan.Lanes
	return if lanes then lanes[spoke].Length else attack.Config.Length
end

local function runLength(attack, spoke: number): number
	return laneLength(attack, spoke) - attack.Config.InnerRadius
end

-- Server time lane `spoke` of a wave erupting at `at` finishes its run.
local function runEnd(attack, at: number, spoke: number): number
	return at + runLength(attack, spoke) / attack.Config.RunSpeed
end

-- Studs the run has raced out along lane `spoke` by `t`, into a wave that
-- erupts at `at`.
local function reachAt(attack, spoke: number, at: number, t: number): number
	return math.clamp((t - at) * attack.Config.RunSpeed, 0.01, runLength(attack, spoke))
end

function Spokes.Hazards(attack)
	local config, plan = attack.Config, attack.Plan
	local center = Vector3.new(plan.X, 0, plan.Z)
	local count = laneCount(attack)
	local waves = config.Ticks or 1
	local hazards = {}
	for wave = 1, waves do
		local at = eruptsAt(attack, wave)
		for spoke = 1, count do
			local direction = laneDirection(attack, wave, spoke)
			local function middle(t: number): Vector3
				return center + direction * (config.InnerRadius + reachAt(attack, spoke, at, t) / 2)
			end
			local function length(t: number): number
				return reachAt(attack, spoke, at, t)
			end
			local index = (wave - 1) * count + spoke
			hazards[index] = {
				Shape = "Box",
				Center = middle,
				Direction = direction,
				Length = length,
				Width = config.HitWidth,
				From = at,
				To = runEnd(attack, at, spoke),
				Damage = config.Damage,
				Group = `Wave{wave}`,
				KnockFrom = center,
			}
			if config.BurnTime then
				-- The same strip, burning on behind the run until BurnTime after it.
				hazards[waves * count + index] = {
					Shape = "Box",
					Center = middle,
					Direction = direction,
					Length = length,
					Width = config.HitWidth,
					From = at,
					To = runEnd(attack, at, spoke) + config.BurnTime,
					Damage = config.BurnDamage,
					Rehit = config.BurnRehit,
					Knock = false,
					Group = "Burn",
				}
			end
		end
	end
	return hazards
end

------------------------------------------------------------------------
-- Client
------------------------------------------------------------------------

-- Studs between segments along a lane: the asset's length (X) at its scale,
-- or SegmentSpacing for explosions and rifts.
local function segmentSpacing(config: Config): number
	if isExplode(config) or isRift(config) then
		return get(config, "SegmentSpacing")
	end
	local template = AttackAssets.Find(config.AssetFolder, get(config, "RootAsset")) :: BasePart
	return template.Size.X * get(config, "RootScale").X
end

local function segmentCount(attack, spoke: number): number
	return math.max(1, math.ceil(runLength(attack, spoke) / segmentSpacing(attack.Config)))
end

local function setEmitters(part: BasePart, enabled: boolean)
	for _, item in part:GetDescendants() do
		if item:IsA("ParticleEmitter") then
			item.Enabled = enabled
		end
	end
end

-- A part bursting up out of the ground to `final` over RiseTime, standing
-- `hold` seconds (RootHold by default) with its emitters running, then
-- sinking away over SinkTime; it outlives the attack.
local function burstUp(config: Config, part: BasePart, final: CFrame, hold: number?)
	local buried = final - UP * part.Size.Y
	part.CFrame = buried
	part.Parent = WorldFilter.PropsFolder()
	setEmitters(part, true)
	TweenService:Create(part, TweenInfo.new(get(config, "RiseTime"), Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		CFrame = final,
	}):Play()
	local sink = get(config, "SinkTime")
	task.delay(get(config, "RiseTime") + (hold or get(config, "RootHold")), function()
		setEmitters(part, false)
		TweenService:Create(part, TweenInfo.new(sink, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			CFrame = buried,
			Transparency = 1,
		}):Play()
		task.delay(sink, function()
			part:Destroy()
		end)
	end)
end

-- The ground point `distance` studs out along lane `spoke` of `wave`.
local function groundOnLane(enemy, attack, wave: number, spoke: number, distance: number): (Vector3, Vector3)
	local plan = attack.Plan
	local direction = laneDirection(attack, wave, spoke)
	local spot = Vector3.new(plan.X, 0, plan.Z) + direction * distance
	return Vector3.new(spot.X, enemy:GroundAt(spot.X, spot.Z), spot.Z), direction
end

-- An explosion of `radius` at `ground`: the fireball, over a lava blast
-- with LavaBlast (the fireball shrunk to its core).
local function explode(config: Config, ground: Vector3, radius: number, particles: number, atEnd: boolean)
	local coreRadius, coreTime = radius, get(config, "ExplodeTime")
	if get(config, "LavaBlast") then
		LavaEffects.Blast(ground, radius, atEnd)
		coreRadius *= get(config, "ExplodeCoreShare")
		coreTime *= get(config, "ExplodeCoreTimeShare")
	end
	Effects.Fireball(ground + UP * get(config, "ExplodeLift"), coreRadius, get(config, "ExplodeColor"), coreTime, particles)
end

-- One segment of lane `spoke` at `ground`: a root rising, an explosion, or
-- a stretch of rift `length` studs long. `hold` is how long a root or rift
-- stands (nil: RootHold).
local function raiseOne(config: Config, ground: Vector3, direction: Vector3, hold: number?, length: number)
	if isExplode(config) then
		explode(config, ground, get(config, "ExplodeRadius"), get(config, "ExplodeParticles"), false)
		return
	end
	if isRift(config) then
		LavaEffects.Rift(ground, direction, length, config.HitWidth, get(config, "RiseTime"), hold or get(config, "RootHold"), get(config, "SinkTime"))
		Effects.Burst(ground + UP, get(config, "DustColor"), get(config, "RootDustParticles"))
		return
	end
	local scale = get(config, "RootScale")
	local root = AttackAssets.Clone(config.AssetFolder, get(config, "RootAsset"))
	root.Size = Vector3.new(root.Size.X * scale.X, root.Size.Y * scale.Y, root.Size.Z * scale.Z)
	-- Its long side (X) along the lane, sometimes turned round, so a lane
	-- doesn't repeat one shape.
	local flip = if math.random() < 0.5 then math.pi else 0
	local position = ground + UP * (root.Size.Y / 2 - get(config, "RootSink"))
	burstUp(config, root, CFrame.lookAt(position, position + direction:Cross(UP)) * CFrame.Angles(0, flip, 0), hold)
	Effects.Burst(ground + UP, get(config, "DustColor"), get(config, "RootDustParticles"))
end

-- Segment `index` (1 is the innermost) of every lane of `wave` that reaches
-- that far, with one sound for the lot, rising in pitch outward. With a
-- BurnTime, each stands until its lane stops burning (by `clock`).
local function raiseSegment(enemy, attack, wave: number, index: number, clock: number)
	local config = attack.Config
	local spacing = segmentSpacing(config)
	local nearest, nearestDistance = nil, math.huge
	for spoke = 1, laneCount(attack) do
		if index > segmentCount(attack, spoke) then
			continue
		end
		local distance = math.max(math.min(config.InnerRadius + (index - 0.5) * spacing, laneLength(attack, spoke) - spacing / 2), config.InnerRadius)
		local length = spacing
		if isRift(config) then
			-- Laid flush from InnerRadius, the last stretch cut to end with the lane.
			local edge = config.InnerRadius + (index - 1) * spacing
			length = math.min(spacing, laneLength(attack, spoke) - edge)
			distance = edge + length / 2
		end
		local ground, direction = groundOnLane(enemy, attack, wave, spoke, distance)
		local hold = if config.BurnTime
			then math.max(get(config, "RootHold"), runEnd(attack, eruptsAt(attack, wave), spoke) + config.BurnTime - clock - get(config, "RiseTime"))
			else nil
		raiseOne(config, ground, direction, hold, length)
		local away = Impact.DistanceTo(ground)
		if away < nearestDistance then
			nearest, nearestDistance = ground, away
		end
	end
	local range = get(config, "ImpactRange")
	if nearest and nearestDistance < range then
		local pitch = math.min(1 + get(config, "RootPitchStep") * (index - 1), get(config, "RootPitchMax"))
		JuiceDirector.PlaySound(get(config, "RootSound"), 0.05, pitch)
		JuiceDirector.Shake(get(config, "RootShake") * (1 - nearestDistance / range))
	end
end

-- What bursts at the end of lane `spoke` of `wave`: a clump, or a bigger
-- explosion.
local function raiseTip(enemy, attack, wave: number, spoke: number)
	local config = attack.Config
	local ground = groundOnLane(enemy, attack, wave, spoke, laneLength(attack, spoke))
	if isExplode(config) then
		explode(config, ground, get(config, "TipExplodeRadius"), get(config, "TipLeafParticles"), true)
		if Impact.DistanceTo(ground) < get(config, "ImpactRange") then
			JuiceDirector.PlaySound(get(config, "TipSound"), 0.05)
		end
		return
	end
	if config.TipAsset == false then
		Effects.Burst(ground + UP, get(config, "LeafColor"), get(config, "TipLeafParticles"))
		return
	end
	local tip = AttackAssets.Clone(config.AssetFolder, get(config, "TipAsset"))
	tip.Size *= get(config, "TipScale")
	local position = ground + UP * (tip.Size.Y / 2 - get(config, "RootSink"))
	burstUp(config, tip, CFrame.new(position) * CFrame.Angles(0, math.random() * math.pi * 2, 0))
	Effects.Burst(ground + UP, get(config, "LeafColor"), get(config, "TipLeafParticles"))
end

local function removeStrips(state)
	for key, strip in state.Strips or {} do
		strip:Destroy()
		state.Strips[key] = nil
	end
end

-- Each lane's warning: lit TelegraphTime before its wave (by the server's
-- time), filling until it erupts, then gone.
local function telegraph(enemy, attack, now: number)
	local config, state = attack.Config, attack.State
	local window = get(config, "TelegraphTime")
	local count = laneCount(attack)
	for wave = 1, config.Ticks or 1 do
		local at = eruptsAt(attack, wave)
		for spoke = 1, count do
			local key = (wave - 1) * count + spoke
			local strip = state.Strips[key]
			if now >= at then
				if strip then
					strip:Destroy()
					state.Strips[key] = nil
				end
			elseif now >= at - window then
				if not strip and not state.Warned[key] then
					state.Warned[key] = true
					local start, direction = groundOnLane(enemy, attack, wave, spoke, attack.Config.InnerRadius)
					strip = GroundStrip.new(config, start, direction, runLength(attack, spoke), config.HitWidth)
					state.Strips[key] = strip
				end
				if strip then
					strip:SetProgress((now - (at - window)) / window)
				end
			end
		end
	end
end

-- Every wave that has erupted, by the clock the body is drawn at: each
-- segment as the run reaches it, each lane's tip at its end.
local function erupt(enemy, attack, clock: number)
	local config, plan, state = attack.Config, attack.Plan, attack.State
	local spacing = segmentSpacing(config)
	local count = laneCount(attack)
	local longest = 0
	for spoke = 1, count do
		longest = math.max(longest, segmentCount(attack, spoke))
	end
	for wave = 1, config.Ticks or 1 do
		local at = eruptsAt(attack, wave)
		if clock < at then
			break
		end
		local raised = state.Raised[wave] or 0
		if raised == 0 then
			Impact.Land(config, Vector3.new(plan.X, enemy:GroundAt(plan.X, plan.Z), plan.Z))
		end
		local due = math.min(math.floor((clock - at) * config.RunSpeed / spacing) + 1, longest)
		for index = raised + 1, due do
			raiseSegment(enemy, attack, wave, index, clock)
		end
		state.Raised[wave] = math.max(raised, due)
		state.Tipped[wave] = state.Tipped[wave] or {}
		for spoke = 1, count do
			if not state.Tipped[wave][spoke] and clock >= runEnd(attack, at, spoke) then
				state.Tipped[wave][spoke] = true
				raiseTip(enemy, attack, wave, spoke)
			end
		end
	end
end

-- Whether every lane of the last wave has reached its end.
local function allTipped(attack): boolean
	local tipped = attack.State.Tipped[attack.Config.Ticks or 1]
	if not tipped then
		return false
	end
	for spoke = 1, laneCount(attack) do
		if not tipped[spoke] then
			return false
		end
	end
	return true
end

-- The code pose: fists up and reared back through the wind-up, slammed down
-- at the first wave, dipping again for each later one, then back up.
local function codePose(enemy, attack, clock: number, holdUntil: number): CFrame
	local config = attack.Config
	-- Each later wave: a quick dip over DipTime, landing as it erupts.
	local dipTime = get(config, "DipTime")
	local drop = 0
	for wave = 2, config.Ticks or 1 do
		local alpha = (clock - (eruptsAt(attack, wave) - dipTime / 2)) / dipTime
		if alpha > 0 and alpha < 1 then
			drop += get(config, "DipDepth") * math.sin(math.pi * alpha)
		end
	end
	return Stance.Slam(enemy, attack, clock, holdUntil, drop)
end

function Spokes.Draw(enemy, attack, clock: number, now: number): (CFrame?, boolean)
	local config, state = attack.Config, attack.State
	if not state.Strips then
		state.Strips, state.Warned, state.Raised, state.Tipped = {}, {}, {}, {}
	end
	telegraph(enemy, attack, now)
	erupt(enemy, attack, clock)

	local glowing = WindupGlow.Update(enemy, attack, clock)
	if clock < attack.StartAt then
		return nil, false
	end
	local waves = config.Ticks or 1
	local lastAt = eruptsAt(attack, waves)
	local holdUntil = lastAt + get(config, "HoldTime")
	local finished = clock >= holdUntil + get(config, "SettleTime") and allTipped(attack)
	if state.Animated == nil then
		state.Animated = AttackAnimations.Available(enemy, config.StompAnimation)
	end
	if state.Animated then
		AttackAnimations.Play(enemy, state, config.StompAnimation, clock - attack.StartAt)
		return nil, finished and not glowing
	end
	if finished then
		Arms.Lower(state.Arms)
		return nil, not glowing
	end
	return codePose(enemy, attack, clock, holdUntil), false
end

function Spokes.Stop(enemy, attack)
	local state = attack.State
	removeStrips(state)
	AttackAnimations.StopAll(enemy, state)
	Arms.Lower(state.Arms)
	WindupGlow.Stop(enemy)
end

return Spokes
