--[[
	StrawBurst

	The Undead Scarecrow's Straw Burst. With a member within MaxDistance, it
	stops, raises its arms and spins on the spot (Common/Whirl, as Spin does
	but without chasing), flinging a clump of straw every TickInterval (each a
	tick). Each clump flies on an arc and bursts where it lands into a spray
	of straw spikes, hitting everyone within Radius of that spot.

	Each clump's landing spot is decided on the server just before it's
	thrown (AimAhead seconds, so word reaches clients in time) and sent to
	the party (Step returns it; Update takes it). Every AimEvery-th clump
	goes at a member in reach (taking turns), within AimJitter studs of
	where they are right then; the rest scatter between ScatterMin and
	ScatterMax studs around it. All are kept inside the area. So it tracks:
	running in a straight line gets you hit, changing direction doesn't. A
	red circle (Common/GroundCircle) appears under each clump as it's thrown
	and fills as it falls.

	The first clump lands at the attack's Windup; each is thrown FlightTime
	before it lands, and the spin runs from the first throw to the last. The
	bursts outlive the attack: each stands BurstLinger, then sinks away. Its
	look is in EnemyAttacksConfig.Kinds.StrawBurst; the straw comes from
	Shared.Assets.BossAttacks.<AssetFolder> (Common/AttackAssets).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)
local EncounterConfig = require(ReplicatedStorage.Shared.Configs.EncounterConfig)
local EnemiesConfig = require(ReplicatedStorage.Shared.Configs.EnemiesConfig)
local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local AttackAssets = require(script.Parent.Common.AttackAssets)
local EnemyBrain = require(script.Parent.Parent.EnemyBrain)
local GroundCircle = require(script.Parent.Common.GroundCircle)
local Impact = require(script.Parent.Common.Impact)
local JuiceDirector = require(script.Parent.Parent.Juice.JuiceDirector)
local Whirl = require(script.Parent.Common.Whirl)
local WindupGlow = require(script.Parent.Common.WindupGlow)
local WorldFilter = require(script.Parent.Parent.WorldFilter)

local FLAT = Vector3.new(1, 0, 1)
local UP = Vector3.yAxis

local get = EnemyAttacksConfig.Get

local StrawBurst = {}

------------------------------------------------------------------------
-- Server
------------------------------------------------------------------------

function StrawBurst.Validate(config, where: string)
	for _, field in { "Radius", "MaxDistance", "AimEvery", "AimJitter", "ScatterMin", "ScatterMax" } do
		if typeof(config[field]) ~= "number" or config[field] < 0 then
			error(`{where}: a StrawBurst attack needs a {field}, at least 0`)
		end
	end
	if config.Radius <= 0 or config.AimEvery < 1 or config.AimEvery % 1 ~= 0 or config.ScatterMax < config.ScatterMin then
		error(`{where}: its Radius must be above 0, AimEvery a whole number at least 1 and ScatterMax at least ScatterMin`)
	end
	local flight = get(config, "FlightTime")
	if flight <= 0 or flight >= config.Windup then
		error(`{where}: its FlightTime must be above 0 and shorter than its Windup, or it throws before it starts`)
	end
	-- Under one server tick it would really be anywhere from 0 to a tick
	-- ahead, too late for a slow connection.
	local aimAhead = get(config, "AimAhead")
	if aimAhead < 1 / EncounterConfig.TICK_RATE or aimAhead >= config.Windup - flight then
		error(`{where}: its AimAhead must be at least one server tick and shorter than its wind-up before the first throw`)
	end
	Whirl.Validate(config, where, config.Windup - flight)
	if (config.Recovery or 0) < EnemiesConfig.HitWindow(config) + get(config, "SettleTime") then
		error(`{where}: its Recovery must cover its ticks plus its SettleTime, or it walks off still spinning`)
	end
	AttackAssets.Check(config.AssetFolder, get(config, "ClumpAsset"), where)
end

local function membersInReach(enemy, config, context)
	local inReach = {}
	for _, target in context.Targets do
		if ((target.Root.Position - enemy.Position) * FLAT).Magnitude <= config.MaxDistance then
			table.insert(inReach, target)
		end
	end
	return inReach
end

-- Starts with a member in reach. Where the clumps land is decided as each
-- is thrown (Step).
function StrawBurst.Plan(enemy, config, context)
	if #membersInReach(enemy, config, context) == 0 then
		return nil
	end
	return { X = enemy.Position.X, Z = enemy.Position.Z, DirX = enemy.Facing.X, DirZ = enemy.Facing.Z }
end

-- Server time clump `index` is thrown.
local function throwAt(attack, index: number): number
	local config = attack.Config
	return attack.LandsAt + (index - 1) * (config.TickInterval or 0) - get(config, "FlightTime")
end

-- Where clump `index` lands: at a member in reach as they stand now (every
-- AimEvery-th, taking turns), else anywhere around it; inside the area.
local function chooseSpot(enemy, attack, index: number, context): Vector3
	local config = attack.Config
	local inReach = membersInReach(enemy, config, context)
	local spot
	if #inReach > 0 and (config.AimEvery == 1 or index % config.AimEvery == 1) then
		attack.SpotsAimed = (attack.SpotsAimed or 0) + 1
		local target = inReach[(attack.SpotsAimed - 1) % #inReach + 1]
		local angle = math.random() * math.pi * 2
		spot = target.Root.Position + Vector3.new(math.cos(angle), 0, math.sin(angle)) * (math.random() * config.AimJitter)
	else
		local angle = math.random() * math.pi * 2
		local distance = config.ScatterMin + math.random() * (config.ScatterMax - config.ScatterMin)
		spot = enemy.Position + Vector3.new(math.cos(angle), 0, math.sin(angle)) * distance
	end
	spot = EnemyBrain.ClampToBounds(Vector3.new(spot.X, enemy.Position.Y, spot.Z), context.Bounds)
	return Vector3.new(spot.X, 0, spot.Z)
end

-- Spins on its spot, facing the way it started, and picks where each clump
-- lands AimAhead before it's thrown. Returns the new spots for the party:
-- { Index = the first one's number, Points = { x, z, x, z... } }.
function StrawBurst.Step(enemy, attack, now: number, context)
	local plan, config = attack.Plan, attack.Config
	enemy.Facing = Vector3.new(plan.DirX, 0, plan.DirZ)
	enemy.Position = Vector3.new(plan.X, enemy.Position.Y, plan.Z)

	local spots = attack.Spots or {}
	attack.Spots = spots
	local first = #spots + 1
	local points = {}
	while #spots < (config.Ticks or 1) and now >= throwAt(attack, #spots + 1) - get(config, "AimAhead") do
		local spot = chooseSpot(enemy, attack, #spots + 1, context)
		table.insert(spots, spot)
		table.insert(points, spot.X)
		table.insert(points, spot.Z)
	end
	if #points == 0 then
		return nil
	end
	return { Index = first, Points = points }
end

------------------------------------------------------------------------
-- Both
------------------------------------------------------------------------

-- Seconds into the attack clump `index` lands (server and render clocks).
local function landsAt(attack, index: number): number
	return attack.LandsAt + (index - 1) * (attack.Config.TickInterval or 0)
end

-- One circle per clump whose landing spot is known (Shared.Combat.Hazards),
-- dangerous the moment it lands. The spots are the server's attack.Spots,
-- or on a client the ones its Update has had so far, so a clump not thrown
-- yet leaves a gap in the list.
function StrawBurst.Hazards(attack)
	local config = attack.Config
	local spots = attack.Spots or (attack.State and attack.State.Spots) or {}
	local hazards = {}
	for index, spot in spots do
		local landing = landsAt(attack, index)
		hazards[index] = {
			Shape = "Circle",
			Center = spot,
			Radius = config.Radius,
			From = landing,
			To = landing + CombatConfig.HAZARDS.INSTANT,
			Damage = config.Damage,
		}
	end
	return hazards
end

------------------------------------------------------------------------
-- Client
------------------------------------------------------------------------

-- The straw bursting up where a clump landed, standing BurstLinger, then
-- sinking away; it outlives the attack.
local function burst(enemy, config, ground: Vector3)
	local spikes = AttackAssets.Clone(config.AssetFolder, get(config, "ClumpAsset"))
	local height = spikes.Size.Y
	local final = CFrame.new(ground + UP * (height / 2 - get(config, "BurstSink")))
		* CFrame.Angles(0, math.random() * math.pi * 2, 0)
	spikes.CFrame = final - UP * height
	spikes.Parent = WorldFilter.PropsFolder()
	TweenService:Create(spikes, TweenInfo.new(get(config, "BurstRiseTime"), Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		CFrame = final,
	}):Play()
	Impact.Land(config, ground)

	local linger, fade = get(config, "BurstLinger"), get(config, "BurstFadeTime")
	task.delay(linger, function()
		local info = TweenInfo.new(fade, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		TweenService:Create(spikes, info, { Transparency = 1, CFrame = final - UP * height }):Play()
		task.delay(fade, function()
			spikes:Destroy()
		end)
	end)
end

-- Throws clump `index`: a small copy of the straw that tumbles along its
-- arc (moved each frame by flyClumps), and the circle where it will land.
local function throw(enemy, attack, index: number, spot: Vector3)
	local config, state = attack.Config, attack.State
	local ground = Vector3.new(spot.X, enemy:GroundAt(spot.X, spot.Z), spot.Z)
	local from = enemy.Root.Position + UP * get(config, "ThrowHeight")

	local clump = AttackAssets.Clone(config.AssetFolder, get(config, "ClumpAsset"))
	clump.Size *= get(config, "ClumpScale")
	clump.CFrame = CFrame.new(from)
	clump.Parent = WorldFilter.PropsFolder()
	state.Clumps[index] = {
		Part = clump,
		From = from,
		Ground = ground,
		Circle = GroundCircle.new(config, ground, config.Radius),
		Spin = Vector3.new(math.random(), math.random(), math.random()).Unit,
	}
	if Impact.DistanceTo(from) < get(config, "ImpactRange") then
		JuiceDirector.PlaySound(get(config, "ThrowSound"), 0.1)
	end
end

local function dropClump(clump)
	clump.Part:Destroy()
	if clump.Circle then
		clump.Circle:Destroy()
	end
end

-- Moves every clump in the air along its arc, and bursts the ones that
-- have landed.
local function flyClumps(enemy, attack, clock: number, now: number)
	local config, state = attack.Config, attack.State
	local flight = get(config, "FlightTime")
	local arc = get(config, "ArcHeight")
	for index, clump in state.Clumps do
		local landing = landsAt(attack, index)
		-- The circle fills by the server's time, full as the hit lands.
		clump.Circle:SetProgress((now - (landing - flight)) / flight)
		local alpha = (clock - (landing - flight)) / flight
		if alpha >= 1 then
			dropClump(clump)
			state.Clumps[index] = nil
			burst(enemy, config, clump.Ground)
			continue
		end
		local a = math.max(alpha, 0)
		local position = clump.From:Lerp(clump.Ground, a) + UP * (arc * 4 * a * (1 - a))
		clump.Part.CFrame = CFrame.new(position) * CFrame.fromAxisAngle(clump.Spin, a * math.pi * 4)
	end
end

local function ensureState(state)
	if not state.Clumps then
		state.Clumps = {}
		state.Spots = {}
		state.Thrown = 0
	end
end

-- Landing spots from the server, as each is decided (Step's update).
function StrawBurst.Update(_enemy, attack, update)
	local state = attack.State
	ensureState(state)
	if typeof(update) ~= "table" or typeof(update.Index) ~= "number" or typeof(update.Points) ~= "table" then
		return
	end
	for offset = 0, #update.Points // 2 - 1 do
		local x, z = update.Points[offset * 2 + 1], update.Points[offset * 2 + 2]
		if typeof(x) == "number" and typeof(z) == "number" then
			state.Spots[update.Index + offset] = Vector3.new(x, 0, z)
		end
	end
end

function StrawBurst.Draw(enemy, attack, clock: number, now: number): (CFrame?, boolean)
	local config, state = attack.Config, attack.State
	local ticks = config.Ticks or 1
	local flight = get(config, "FlightTime")
	ensureState(state)

	-- Throws on the clock the body is drawn at, so each leaves as it whirls,
	-- once its landing spot has arrived. One whose spot comes after it
	-- should already have landed is skipped.
	while state.Thrown < ticks and clock >= landsAt(attack, state.Thrown + 1) - flight do
		local index = state.Thrown + 1
		local spot = state.Spots[index]
		if not spot and clock < landsAt(attack, index) then
			break
		end
		state.Thrown = index
		if spot then
			throw(enemy, attack, index, spot)
		end
	end
	flyClumps(enemy, attack, clock, now)

	local glowing = WindupGlow.Update(enemy, attack, clock)
	local spinFrom = attack.LandsAt - flight
	local spinTo = spinFrom + EnemiesConfig.HitWindow(config)
	local offset, finished = Whirl.Draw(enemy, state, config, clock, attack.StartAt, spinFrom, spinTo)
	return offset, finished and not glowing and next(state.Clumps) == nil and state.Thrown >= ticks
end

function StrawBurst.Stop(enemy, attack)
	local state = attack.State
	for index, clump in state.Clumps or {} do
		dropClump(clump)
		state.Clumps[index] = nil
	end
	Whirl.Stop(state)
	WindupGlow.Stop(enemy)
end

return StrawBurst
