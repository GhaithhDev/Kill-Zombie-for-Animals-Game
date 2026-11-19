--[[
	Flood

	The whole area turning on players bar a few safe circles: the Cosmic
	Behemoth's Supernova, the Blossom Colossus's Canopy Shelter and
	Moldmaw's Spore Bloom. With any member standing in the area, the boss
	raises its arms (Common/Stance, or its SummonAnimation); through its
	Windup the area glows red, filling, and its safe circles show green. At
	Windup the area erupts: everyone outside a safe circle is hit, and keeps
	being hit every Rehit seconds for HoldTime (0: once).

	The area is the fight's box (sent in the plan, Common/AreaFrame). Three
	layouts place the safe circles:

	  Spots   SafeCount circles of SafeRadius: first one within reach of
	          each member who has none (AreaFrame.Reach of the Windup), then
	          the rest anywhere, kept apart.
	  Ring    one ring round the boss's spot, between SafeInner and SafeRadius
	          studs: shelter under it, in reach of its blows.
	  Shrink  one circle somewhere every member can reach, closing in from
	          the whole area to SafeRadius over ShrinkTime, ending at Windup.

	Decoys more circles (Spots and Shrink) look safe, within DecoyDistance of
	a real one, until DecoyReveal seconds before Windup, when they turn red:
	the real one is then still in reach.

	At the eruption, StrikeBursts bursts of StrikeColor go off across the
	area outside the safe circles, with a SpikeAsset rising at some
	(StrikeProps, Common/Spikes) and one landing (Impact.Land) nearby; while
	it lingers, LingerBursts more every LingerInterval. Its hazard
	(Shared.Combat.Hazards) is one Flood: the area's box less the safe
	circles. Its look is in EnemyAttacksConfig.Kinds.Flood.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)
local EncounterConfig = require(ReplicatedStorage.Shared.Configs.EncounterConfig)
local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local AreaFrame = require(script.Parent.Common.AreaFrame)
local Arms = require(script.Parent.Common.Arms)
local AttackAnimations = require(script.Parent.Common.AttackAnimations)
local AttackAssets = require(script.Parent.Common.AttackAssets)
local Effects = require(script.Parent.Parent.Juice.Effects)
local GroundCircle = require(script.Parent.Common.GroundCircle)
local GroundLift = require(script.Parent.Common.GroundLift)
local HoldStill = require(script.Parent.Common.HoldStill)
local Impact = require(script.Parent.Common.Impact)
local JuiceDirector = require(script.Parent.Parent.Juice.JuiceDirector)
local Spikes = require(script.Parent.Common.Spikes)
local Stance = require(script.Parent.Common.Stance)
local WindupGlow = require(script.Parent.Common.WindupGlow)
local WorldFilter = require(script.Parent.Parent.WorldFilter)

local FLAT = Vector3.new(1, 0, 1)
local UP = Vector3.yAxis
local DELAY = EncounterConfig.INTERPOLATION_DELAY

local get = EnemyAttacksConfig.Get

type Config = { [string]: any }
-- A circle in the plan: its middle (flat), radius, and for a ring its inner edge.
type Circle = { X: number, Z: number, Radius: number, Inner: number? }

local Flood = {}

------------------------------------------------------------------------
-- Server
------------------------------------------------------------------------

local LAYOUTS = { Spots = true, Ring = true, Shrink = true }

function Flood.Validate(config: Config, where: string)
	if not LAYOUTS[config.Layout] then
		error(`{where}: a Flood's Layout must be "Spots", "Ring" or "Shrink"`)
	end
	if typeof(config.SafeRadius) ~= "number" or config.SafeRadius <= 0 then
		error(`{where}: a Flood needs a SafeRadius, above 0`)
	end
	if config.Layout == "Spots" and (typeof(config.SafeCount) ~= "number" or config.SafeCount < 1) then
		error(`{where}: a Spots Flood needs a SafeCount, at least 1`)
	end
	if config.Layout == "Ring" and (typeof(config.SafeInner) ~= "number" or config.SafeInner >= config.SafeRadius) then
		error(`{where}: a Ring Flood needs a SafeInner below its SafeRadius`)
	end
	if config.Layout == "Shrink" and get(config, "ShrinkTime") > config.Windup then
		error(`{where}: its ShrinkTime must fit in its Windup`)
	end
	if (config.Decoys or 0) > 0 and get(config, "DecoyReveal") >= config.Windup then
		error(`{where}: its DecoyReveal must be shorter than its Windup`)
	end
	local pose = get(config, "HoldTime") + get(config, "SettleTime") + DELAY
	if (config.Recovery or 0) < pose then
		error(`{where}: its Recovery must cover HoldTime, SettleTime and the drawing delay ({pose}s)`)
	end
	AttackAnimations.Check(config, { "SummonAnimation" }, where)
	if get(config, "SpikeAsset") then
		AttackAssets.Check(config.AssetFolder, get(config, "SpikeAsset"), where)
	end
end

-- A random point in the area, at least `margin` studs in from its edges.
local function randomPoint(area: AreaFrame.Area, margin: number): Vector3
	local halfW, halfL = math.max(area.W / 2 - margin, 0), math.max(area.L / 2 - margin, 0)
	return AreaFrame.Point(area, (math.random() * 2 - 1) * halfW, (math.random() * 2 - 1) * halfL)
end

-- `point` moved inside the area, `margin` from its edges.
local function clampInside(area: AreaFrame.Area, point: Vector3, margin: number): Vector3
	local x, z = AreaFrame.ToLocal(area, point)
	local halfW, halfL = math.max(area.W / 2 - margin, 0), math.max(area.L / 2 - margin, 0)
	return AreaFrame.Point(area, math.clamp(x, -halfW, halfW), math.clamp(z, -halfL, halfL))
end

local function toCircle(point: Vector3, radius: number): Circle
	return { X = point.X, Z = point.Z, Radius = radius }
end

local function centerOf(circle: Circle): Vector3
	return Vector3.new(circle.X, 0, circle.Z)
end

local function apart(circles: { Circle }, point: Vector3, gap: number): boolean
	for _, circle in circles do
		if (centerOf(circle) - point).Magnitude < gap then
			return false
		end
	end
	return true
end

-- A point within `reach` of `from`, inside the area.
local function nearPoint(area: AreaFrame.Area, from: Vector3, reach: number, margin: number): Vector3
	local angle = math.random() * math.pi * 2
	local point = from * FLAT + Vector3.new(math.cos(angle), 0, math.sin(angle)) * (math.random() * reach)
	return clampInside(area, point, margin)
end

local function spots(config: Config, area: AreaFrame.Area, context): { Circle }
	local radius = config.SafeRadius
	local margin = radius + get(config, "EdgeMargin")
	-- The middle of a circle within this of a member puts its edge in their reach.
	local reach = AreaFrame.Reach(config.Windup) + radius * 0.5
	local circles = {}
	for _, target in context.Targets do
		local position = target.Root.Position * FLAT
		local covered = false
		for _, circle in circles do
			covered = covered or (centerOf(circle) - position).Magnitude <= reach
		end
		if not covered then
			local point = nearPoint(area, position, reach, margin)
			for _ = 2, get(config, "SpotTries") do
				if apart(circles, point, radius * 2) then
					break
				end
				point = nearPoint(area, position, reach, margin)
			end
			table.insert(circles, toCircle(point, radius))
		end
	end
	while #circles < config.SafeCount do
		local point = randomPoint(area, margin)
		for _ = 2, get(config, "SpotTries") do
			if apart(circles, point, radius * 2) then
				break
			end
			point = randomPoint(area, margin)
		end
		table.insert(circles, toCircle(point, radius))
	end
	return circles
end

-- One circle every member can reach: around the middle of them, moved at
-- random as far as the furthest of them leaves room for.
local function shrinkSpot(config: Config, area: AreaFrame.Area, context): { Circle }
	local margin = config.SafeRadius + get(config, "EdgeMargin")
	local middle = Vector3.zero
	for _, target in context.Targets do
		middle += target.Root.Position * FLAT
	end
	middle /= #context.Targets
	local furthest = 0
	for _, target in context.Targets do
		furthest = math.max(furthest, (target.Root.Position * FLAT - middle).Magnitude)
	end
	local room = math.max(AreaFrame.Reach(config.Windup) + config.SafeRadius * 0.5 - furthest, 0)
	return { toCircle(nearPoint(area, middle, room, margin), config.SafeRadius) }
end

-- Fake circles, each within DecoyDistance of a real one and clear of every
-- real one (a decoy turning red over the only safe spot would leave nowhere
-- to stand). Pushed back against a wall, one is tried at other angles, and
-- failing that set toward the area's middle.
local function decoys(config: Config, area: AreaFrame.Area, real: { Circle }): { Circle }
	local list = {}
	local margin = config.SafeRadius + get(config, "EdgeMargin")
	local distance = math.max(get(config, "DecoyDistance"), config.SafeRadius * 2)
	local middle = Vector3.new(area.X, 0, area.Z)
	for i = 1, config.Decoys or 0 do
		local from = centerOf(real[(i - 1) % #real + 1])
		local point
		for _ = 1, get(config, "SpotTries") do
			local angle = math.random() * math.pi * 2
			local candidate = clampInside(area, from + Vector3.new(math.cos(angle), 0, math.sin(angle)) * distance, margin)
			if apart(real, candidate, config.SafeRadius * 2) then
				point = candidate
				break
			end
		end
		if not point then
			local inward = middle - from
			point = clampInside(area, from + (if inward.Magnitude > 0.01 then inward.Unit else Vector3.zAxis) * distance, margin)
		end
		table.insert(list, toCircle(point, config.SafeRadius))
	end
	return list
end

function Flood.Plan(enemy, config: Config, context)
	if #context.Targets == 0 then
		return nil
	end
	local area = AreaFrame.FromBounds(context.Bounds)
	local safe
	if config.Layout == "Ring" then
		safe = { { X = enemy.Position.X, Z = enemy.Position.Z, Radius = config.SafeRadius, Inner = config.SafeInner } }
	elseif config.Layout == "Shrink" then
		safe = shrinkSpot(config, area, context)
	else
		safe = spots(config, area, context)
	end
	return {
		X = enemy.Position.X,
		Z = enemy.Position.Z,
		DirX = enemy.Facing.X,
		DirZ = enemy.Facing.Z,
		Area = area,
		Safe = safe,
		Decoys = if config.Layout ~= "Ring" then decoys(config, area, safe) else {},
	}
end

-- Stands still with its arms up.
function Flood.Step(enemy, attack)
	local plan = attack.Plan
	HoldStill(enemy, plan, plan.DirX, plan.DirZ)
end

------------------------------------------------------------------------
-- Both
------------------------------------------------------------------------

function Flood.Hazards(attack)
	local config, plan = attack.Config, attack.Plan
	local area = plan.Area
	local safe = {}
	for _, circle in plan.Safe do
		table.insert(safe, { Center = centerOf(circle), Radius = circle.Radius, Inner = circle.Inner })
	end
	local hold = get(config, "HoldTime")
	return {
		{
			Shape = "Flood",
			Center = Vector3.new(area.X, 0, area.Z),
			Direction = AreaFrame.Back(area),
			Length = area.L,
			Width = area.W,
			Safe = safe,
			From = attack.LandsAt,
			To = attack.LandsAt + math.max(hold, CombatConfig.HAZARDS.INSTANT),
			Damage = config.Damage,
			Rehit = if hold > 0 then get(config, "Rehit") else nil,
			Knock = get(config, "Knock"),
			KnockFrom = function(position: Vector3): Vector3
				return position * FLAT - UP
			end,
		},
	}
end

------------------------------------------------------------------------
-- Client
------------------------------------------------------------------------

local function look(config: Config, color: Color3)
	return {
		TelegraphColor = color,
		TelegraphTransparency = get(config, "SafeTransparency"),
		TelegraphFillTransparency = get(config, "SafeFillTransparency"),
	}
end

-- The glow over the whole area, on the ground at its middle.
local function newGlow(enemy, config: Config, area: AreaFrame.Area): BasePart
	local part = Instance.new("Part")
	part.Name = "AttackTelegraph"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = get(config, "TelegraphColor")
	part.Transparency = 1
	part.Size = Vector3.new(area.W, get(config, "GlowThickness"), area.L)
	local ground = enemy:GroundAt(area.X, area.Z)
	local center = Vector3.new(area.X, ground, area.Z)
	-- Over the path too, which stands above the grass (GroundLift).
	local lift = GroundLift.Over(GroundLift.Rectangle(center, AreaFrame.Back(area), area.L, area.W), ground)
	local middle = center + Vector3.new(0, lift + get(config, "GlowLift"), 0)
	part.CFrame = CFrame.lookAt(middle, middle + AreaFrame.Back(area))
	part.Parent = WorldFilter.PropsFolder()
	return part
end

-- Every circle shown green: the real ones, then the decoys. A ring is a
-- green disc with the area's colour over its middle.
local function newCircles(enemy, config: Config, plan)
	local circles = {}
	local safeLook = look(config, get(config, "SafeColor"))
	local holeLook = look(config, get(config, "TelegraphColor"))
	for _, list in { plan.Safe, plan.Decoys } do
		for _, circle in list do
			local ground = Vector3.new(circle.X, enemy:GroundAt(circle.X, circle.Z), circle.Z)
			local entry = { Circle = GroundCircle.new(safeLook, ground, circle.Radius), Data = circle }
			entry.Circle:SetProgress(1)
			if circle.Inner then
				entry.Hole = GroundCircle.new(holeLook, ground + UP * 0.1, circle.Inner)
				entry.Hole:SetProgress(1)
			end
			table.insert(circles, entry)
		end
	end
	return circles
end

-- A circle's radius as it closes (Shrink): from wide enough to cover the
-- whole area down to its own, ending at Windup.
local function shrinkRadius(config: Config, attack, plan, circle: Circle, now: number): number
	local area = plan.Area
	local start = (Vector3.new(area.W, 0, area.L)).Magnitude / 2 + (centerOf(circle) - Vector3.new(area.X, 0, area.Z)).Magnitude
	local shrink = get(config, "ShrinkTime")
	local alpha = math.clamp((now - (attack.LandsAt - shrink)) / shrink, 0, 1)
	return start + (circle.Radius - start) * (1 - (1 - alpha) * (1 - alpha))
end

-- Whether `point` is in a real safe circle (for where the bursts may go).
local function inSafe(plan, point: Vector3): boolean
	for _, circle in plan.Safe do
		local distance = (centerOf(circle) - point * FLAT).Magnitude
		if distance <= circle.Radius and distance >= (circle.Inner or 0) then
			return true
		end
	end
	return false
end

-- `count` bursts at random points across the area outside the safe circles,
-- a few with a prop rising; returns the one nearest the local player.
local function bursts(enemy, config: Config, plan, count: number, props: number): Vector3?
	local nearest, nearestDistance = nil, math.huge
	local spikeAsset = get(config, "SpikeAsset")
	for i = 1, count do
		local point = randomPoint(plan.Area, 2)
		if inSafe(plan, point) then
			continue
		end
		local ground = Vector3.new(point.X, enemy:GroundAt(point.X, point.Z), point.Z)
		Effects.Burst(ground + UP, get(config, "StrikeColor"), get(config, "StrikeParticles"))
		if spikeAsset and i <= props then
			Spikes.Raise(config, ground)
		end
		local away = Impact.DistanceTo(ground)
		if away < nearestDistance then
			nearest, nearestDistance = ground, away
		end
	end
	return nearest
end

local function clearDrawn(state)
	for _, entry in state.Circles or {} do
		entry.Circle:Destroy()
		if entry.Hole then
			entry.Hole:Destroy()
		end
	end
	state.Circles = nil
	if state.Glow then
		state.Glow:Destroy()
		state.Glow = nil
	end
end

function Flood.Draw(enemy, attack, clock: number, now: number): (CFrame?, boolean)
	local config, plan, state = attack.Config, attack.Plan, attack.State
	local hold = get(config, "HoldTime")
	if not state.Started and now >= attack.StartAt then
		state.Started = true
		state.Glow = newGlow(enemy, config, plan.Area)
		state.Circles = newCircles(enemy, config, plan)
	end

	-- The warning, by the server's time: the glow fills, circles close or
	-- give themselves away.
	if state.Glow and now < attack.LandsAt + hold then
		local fill = math.clamp((now - attack.StartAt) / math.max(attack.LandsAt - attack.StartAt, 0.01), 0, 1)
		local from, to = get(config, "TelegraphTransparency"), get(config, "TelegraphFillTransparency")
		state.Glow.Transparency = if now >= attack.LandsAt then to else from + (to - from) * fill
		local decoyFrom = #plan.Safe + 1
		for index, entry in state.Circles or {} do
			if config.Layout == "Shrink" then
				entry.Circle:SetRadius(shrinkRadius(config, attack, plan, entry.Data, now))
			end
			if index >= decoyFrom and not entry.Revealed and now >= attack.LandsAt - get(config, "DecoyReveal") then
				entry.Revealed = true
				entry.Circle:SetColor(get(config, "TelegraphColor"))
				local ground = entry.Circle.Ground
				Effects.Burst(ground + UP, get(config, "TelegraphColor"), get(config, "StrikeParticles"))
				if Impact.DistanceTo(ground) < get(config, "ImpactRange") then
					JuiceDirector.PlaySound(get(config, "DecoySound"), 0.05)
				end
			end
		end
	end

	-- The eruption, on the clock the body is drawn at, then the linger.
	if not state.Erupted and clock >= attack.LandsAt then
		state.Erupted = true
		state.NextLinger = clock + get(config, "LingerInterval")
		local nearest = bursts(enemy, config, plan, get(config, "StrikeBursts"), get(config, "StrikeProps"))
		if nearest then
			Impact.Land(config, nearest)
		end
	end
	if state.Erupted and clock < attack.LandsAt + hold and clock >= (state.NextLinger or math.huge) then
		state.NextLinger = clock + get(config, "LingerInterval")
		bursts(enemy, config, plan, get(config, "LingerBursts"), 0)
	end
	if state.Erupted and clock >= attack.LandsAt + hold + get(config, "FadeTime") then
		clearDrawn(state)
	elseif state.Erupted and state.Glow and clock >= attack.LandsAt + hold then
		local alpha = (clock - (attack.LandsAt + hold)) / get(config, "FadeTime")
		local to = get(config, "TelegraphFillTransparency")
		state.Glow.Transparency = to + (1 - to) * alpha
	end

	local glowing = WindupGlow.Update(enemy, attack, clock)
	if clock < attack.StartAt then
		return nil, false
	end
	local holdUntil = attack.LandsAt + hold
	local finished = clock >= holdUntil + get(config, "SettleTime") and state.Circles == nil
	if state.Animated == nil then
		state.Animated = AttackAnimations.Available(enemy, config.SummonAnimation)
	end
	if state.Animated then
		AttackAnimations.Play(enemy, state, config.SummonAnimation, clock - attack.StartAt)
		return nil, finished and not glowing
	end
	if finished then
		Arms.Lower(state.Arms)
		return nil, not glowing
	end
	return Stance.Slam(enemy, attack, clock, holdUntil), false
end

function Flood.Stop(enemy, attack)
	local state = attack.State
	clearDrawn(state)
	AttackAnimations.StopAll(enemy, state)
	Arms.Lower(state.Arms)
	WindupGlow.Stop(enemy)
end

return Flood
