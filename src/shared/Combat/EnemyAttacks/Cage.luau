--[[
	Cage

	A ring of walls bursting up round a player, trapping whoever doesn't get
	out in time: the Blossom Colossus's Root Cage. It punishes standing
	still. With a member between MinDistance and MaxDistance, the boss
	slams its fists into the ground (Common/Stance, or its StabAnimation),
	and round up to MaxTargets members (the nearest first) a circle of
	CageRadius lights up and fills until Windup. Then the walls (SpikeAsset
	copies from Shared.Assets.BossAttacks.<AssetFolder>, enough to close the
	ring, each lying along it, Common/Spikes) burst up round it, hitting
	anyone on the ring, and stand HoldTime: once risen, solid for each
	player as soon as they're out of them (Common/SolidWhenClear), so a
	player caught inside is stuck there. They sink away on their own,
	outliving the attack.

	Its hazards (Shared.Combat.Hazards) are a Box per wall, dangerous as it
	bursts up, once between them all. Its look is in
	EnemyAttacksConfig.Kinds.Cage.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)
local EncounterConfig = require(ReplicatedStorage.Shared.Configs.EncounterConfig)
local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local Arms = require(script.Parent.Common.Arms)
local AttackAnimations = require(script.Parent.Common.AttackAnimations)
local AttackAssets = require(script.Parent.Common.AttackAssets)
local GroundCircle = require(script.Parent.Common.GroundCircle)
local HoldStill = require(script.Parent.Common.HoldStill)
local Impact = require(script.Parent.Common.Impact)
local SolidWhenClear = require(script.Parent.Common.SolidWhenClear)
local Spikes = require(script.Parent.Common.Spikes)
local Stance = require(script.Parent.Common.Stance)
local WindupGlow = require(script.Parent.Common.WindupGlow)

local FLAT = Vector3.new(1, 0, 1)
local UP = Vector3.yAxis
local DELAY = EncounterConfig.INTERPOLATION_DELAY

local get = EnemyAttacksConfig.Get

type Config = { [string]: any }

local Cage = {}

------------------------------------------------------------------------
-- Server
------------------------------------------------------------------------

function Cage.Validate(config: Config, where: string)
	for _, field in { "CageRadius", "MaxDistance", "MaxTargets" } do
		if typeof(config[field]) ~= "number" or config[field] <= 0 then
			error(`{where}: a Cage attack needs a {field}, above 0`)
		end
	end
	local pose = get(config, "SettleTime") + DELAY
	if (config.Recovery or 0) < pose then
		error(`{where}: its Recovery must cover SettleTime and the drawing delay ({pose}s)`)
	end
	AttackAnimations.Check(config, { "StabAnimation" }, where)
	AttackAssets.Check(config.AssetFolder, get(config, "SpikeAsset"), where)
end

function Cage.Plan(enemy, config: Config, context)
	local inReach = {}
	for _, target in context.Targets do
		local distance = ((target.Root.Position - enemy.Position) * FLAT).Magnitude
		if distance >= (config.MinDistance or 0) and distance <= config.MaxDistance then
			table.insert(inReach, { Position = target.Root.Position, Distance = distance })
		end
	end
	if #inReach == 0 then
		return nil
	end
	table.sort(inReach, function(a, b)
		return a.Distance < b.Distance
	end)
	local points = {}
	for index = 1, math.min(config.MaxTargets, #inReach) do
		table.insert(points, inReach[index].Position.X)
		table.insert(points, inReach[index].Position.Z)
	end
	return { X = enemy.Position.X, Z = enemy.Position.Z, DirX = enemy.Facing.X, DirZ = enemy.Facing.Z, Points = points }
end

-- Holds still through the stab, facing the first cage.
function Cage.Step(enemy, attack)
	local plan = attack.Plan
	local toward = (Vector3.new(plan.Points[1], 0, plan.Points[2]) - Vector3.new(plan.X, 0, plan.Z))
	local facing = if toward.Magnitude > 0.01 then toward.Unit else Vector3.new(plan.DirX, 0, plan.DirZ)
	HoldStill(enemy, plan, facing.X, facing.Z)
end

------------------------------------------------------------------------
-- Both
------------------------------------------------------------------------

-- How many walls close a ring, each WallOverlap of its width overlapping
-- the next, and how wide each is.
local function wallsOf(config: Config): (number, number)
	local template = AttackAssets.Find(config.AssetFolder, get(config, "SpikeAsset")) :: BasePart
	local width = template.Size.X * get(config, "SpikeScale")
	local circumference = math.pi * 2 * config.CageRadius
	return math.max(3, math.ceil(circumference / (width * (1 - get(config, "WallOverlap"))))), width
end

-- Every wall of every cage: its middle (flat) and its facing (along the ring).
local function walls(config: Config, plan): { { Center: Vector3, Along: Vector3 } }
	local count = wallsOf(config)
	local list = {}
	for cage = 1, #plan.Points // 2 do
		local middle = Vector3.new(plan.Points[cage * 2 - 1], 0, plan.Points[cage * 2])
		for wall = 1, count do
			local angle = (wall - 1) / count * math.pi * 2
			local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
			table.insert(list, { Center = middle + out * config.CageRadius, Along = out:Cross(UP) })
		end
	end
	return list
end

function Cage.Hazards(attack)
	local config = attack.Config
	local _, width = wallsOf(config)
	local hazards = {}
	for index, wall in walls(config, attack.Plan) do
		hazards[index] = {
			Shape = "Box",
			Center = wall.Center,
			Direction = wall.Along,
			Length = width,
			Width = get(config, "HitThickness"),
			From = attack.LandsAt,
			To = attack.LandsAt + CombatConfig.HAZARDS.INSTANT,
			Damage = config.Damage,
			Group = "Walls",
			-- From just inside the ring (Along x UP points in), so a player on
			-- the wall is thrown out of the cage, not into it.
			KnockFrom = wall.Center + wall.Along:Cross(UP) * 4,
		}
	end
	return hazards
end

------------------------------------------------------------------------
-- Client
------------------------------------------------------------------------

-- The walls bursting up, solid once clear, then sinking after HoldTime.
local function raise(enemy, attack)
	local config = attack.Config
	local nearest, nearestDistance = nil, math.huge
	for _, wall in walls(config, attack.Plan) do
		local ground = Vector3.new(wall.Center.X, enemy:GroundAt(wall.Center.X, wall.Center.Z), wall.Center.Z)
		-- Its width (X) along the ring, so the walls close it.
		local facing = CFrame.lookAt(Vector3.zero, wall.Along:Cross(UP))
		local part = Spikes.Raise(config, ground, false, facing)
		-- Solid only once it's up: turned while buried, it would rise through
		-- whoever stands on the ring.
		task.delay(get(config, "RiseTime"), function()
			if part.Parent then
				SolidWhenClear.Turn(part)
			end
		end)
		task.delay(get(config, "RiseTime") + get(config, "HoldTime"), function()
			if part.Parent then
				SolidWhenClear.Release(part)
				Spikes.Sink(config, part)
			end
		end)
		local away = Impact.DistanceTo(ground)
		if away < nearestDistance then
			nearest, nearestDistance = ground, away
		end
	end
	if nearest then
		Impact.Land(config, nearest)
	end
end

local function clearCircles(state)
	for index, circle in state.Circles or {} do
		circle:Destroy()
		state.Circles[index] = nil
	end
end

function Cage.Draw(enemy, attack, clock: number, now: number): (CFrame?, boolean)
	local config, plan, state = attack.Config, attack.Plan, attack.State
	if not state.Circles then
		state.Circles = {}
		for cage = 1, #plan.Points // 2 do
			local x, z = plan.Points[cage * 2 - 1], plan.Points[cage * 2]
			state.Circles[cage] = GroundCircle.new(config, Vector3.new(x, enemy:GroundAt(x, z), z), config.CageRadius)
		end
	end
	if not state.Raised then
		for _, circle in state.Circles do
			circle:SetProgress((now - attack.StartAt) / math.max(attack.LandsAt - attack.StartAt, 0.01))
		end
	end
	if not state.Raised and clock >= attack.LandsAt then
		state.Raised = true
		clearCircles(state)
		raise(enemy, attack)
	end

	local glowing = WindupGlow.Update(enemy, attack, clock)
	if clock < attack.StartAt then
		return nil, false
	end
	local finished = clock >= attack.LandsAt + get(config, "SettleTime")
	if state.Animated == nil then
		state.Animated = AttackAnimations.Available(enemy, config.StabAnimation)
	end
	if state.Animated then
		AttackAnimations.Play(enemy, state, config.StabAnimation, clock - attack.StartAt)
		return nil, finished and not glowing
	end
	if finished then
		Arms.Lower(state.Arms)
		return nil, not glowing
	end
	return Stance.Slam(enemy, attack, clock, attack.LandsAt), false
end

function Cage.Stop(enemy, attack)
	local state = attack.State
	clearCircles(state)
	AttackAnimations.StopAll(enemy, state)
	Arms.Lower(state.Arms)
	WindupGlow.Stop(enemy)
end

return Cage
