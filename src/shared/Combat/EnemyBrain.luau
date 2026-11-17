--[[
	EnemyBrain

	Moves a group of enemies one step: each walks toward the nearest target
	until StopDistance, spreads out from the others, rides out any knockback,
	stays inside its bounds and out of their Obstacles, and faces where it's
	going. One that's Rooted (it's
	attacking) doesn't walk, but still turns to face its target and can be
	pushed. One that's Frozen (a weapon's Freeze) doesn't move or turn at all,
	though the others still keep their distance from it.

	Pure math on positions, flat on the ground plane: no parts, no physics, no
	raycasts. The server runs it for encounters (EncounterService) and clients
	only draw the result, sticking each enemy to the ground themselves.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EncounterConfig = require(ReplicatedStorage.Shared.Configs.EncounterConfig)

local EnemyBrain = {}

local KNOCKBACK_DECAY = 8 -- per second, exponential
local FLAT = Vector3.new(1, 0, 1)
-- Studs of floating-point slack when telling whether a point is past the edge.
local EDGE_TOLERANCE = 1e-3

EnemyBrain.KNOCKBACK_DECAY = KNOCKBACK_DECAY

export type Bounds = {
	CFrame: CFrame,
	Size: Vector3,
	-- Studs kept between enemies and the edge.
	Margin: number,
	-- Round things standing in the area (a boss's volcano) that enemies are
	-- kept out of: flat Center and Radius in studs.
	Obstacles: { { Center: Vector3, Radius: number } }?,
}

-- Moves `position` out of any obstacle it's in, to its edge plus the
-- enemy's own `radius`.
local function outsideObstacles(position: Vector3, radius: number, bounds: Bounds): Vector3
	for _, obstacle in bounds.Obstacles or {} do
		local away = (position - obstacle.Center) * FLAT
		local reach = obstacle.Radius + radius
		if away.Magnitude < reach then
			local direction = if away.Magnitude > 0.01 then away.Unit else Vector3.xAxis
			position = Vector3.new(obstacle.Center.X, position.Y, obstacle.Center.Z) + direction * reach
		end
	end
	return position
end

-- Studs from `position` (inside the bounds) along the flat `direction` to
-- their edge, minus the margin: how far something can travel in a straight
-- line before it would leave the area (a rolling log). 0 if already outside.
function EnemyBrain.DistanceToEdge(position: Vector3, direction: Vector3, bounds: Bounds): number
	local from = bounds.CFrame:PointToObjectSpace(position)
	local along = bounds.CFrame:VectorToObjectSpace(direction)
	local halves = {
		X = math.max(0, bounds.Size.X / 2 - bounds.Margin),
		Z = math.max(0, bounds.Size.Z / 2 - bounds.Margin),
	}
	local nearest = math.huge
	for axis, half in halves do
		local start, speed = from[axis], along[axis]
		-- A point clamped onto the edge can come back a hair outside it.
		if math.abs(start) > half + EDGE_TOLERANCE then
			return 0
		end
		start = math.clamp(start, -half, half)
		if math.abs(speed) > 1e-6 then
			nearest = math.min(nearest, ((if speed > 0 then half else -half) - start) / speed)
		end
	end
	return math.max(nearest, 0)
end

-- The nearest point to `position` inside the bounds (minus the margin).
function EnemyBrain.ClampToBounds(position: Vector3, bounds: Bounds): Vector3
	local localPosition = bounds.CFrame:PointToObjectSpace(position)
	local halfX = math.max(0, bounds.Size.X / 2 - bounds.Margin)
	local halfZ = math.max(0, bounds.Size.Z / 2 - bounds.Margin)
	local clamped = Vector3.new(
		math.clamp(localPosition.X, -halfX, halfX),
		localPosition.Y,
		math.clamp(localPosition.Z, -halfZ, halfZ)
	)
	if clamped == localPosition then
		return position
	end
	return bounds.CFrame:PointToWorldSpace(clamped)
end

-- A random point inside the bounds (minus the margin), on the ground plane:
-- where a boss drops something anywhere in its area.
function EnemyBrain.RandomPoint(bounds: Bounds): Vector3
	local halfX = math.max(0, bounds.Size.X / 2 - bounds.Margin)
	local halfZ = math.max(0, bounds.Size.Z / 2 - bounds.Margin)
	local localSpot = Vector3.new((math.random() * 2 - 1) * halfX, 0, (math.random() * 2 - 1) * halfZ)
	return bounds.CFrame:PointToWorldSpace(localSpot) * FLAT
end

-- Each enemy needs: Alive, Position (Vector3), Config (EnemiesConfig entry),
-- Knockback (Vector3) and Facing (flat unit Vector3), and may set Rooted or
-- Frozen.
-- `targets` are the positions enemies may chase; with none, they stand still.
function EnemyBrain.Step(enemies: { any }, targets: { Vector3 }, dt: number, bounds: Bounds?)
	for _, enemy in enemies do
		if not enemy.Alive or enemy.Frozen then
			continue
		end
		local position = enemy.Position
		local config = enemy.Config

		local nearest, nearestDistance = nil, math.huge
		for _, target in targets do
			local distance = ((target - position) * FLAT).Magnitude
			if distance < nearestDistance then
				nearest, nearestDistance = target, distance
			end
		end

		local velocity = Vector3.zero
		local toTarget = if nearest then (nearest - position) * FLAT else Vector3.zero
		local reach = config.StopDistance + (config.Radius or 0)
		if nearest and nearestDistance > reach and not enemy.Rooted then
			-- No further than its stop point in one step: a fast enemy would
			-- otherwise jump past the player and jitter back and forth.
			-- SpeedMultiplier: a boost it's under (a Howl), set by EncounterService.
			local walkSpeed = config.WalkSpeed * (enemy.SpeedMultiplier or 1)
			local speed = if dt > 0 then math.min(walkSpeed, (nearestDistance - reach) / dt) else 0
			velocity = toTarget.Unit * speed
		end

		local push = Vector3.zero
		for _, other in enemies do
			if other == enemy or not other.Alive then
				continue
			end
			local away = (position - other.Position) * FLAT
			local gap = away.Magnitude
			local separation = math.max(config.Separation, other.Config.Separation)
			if gap > 0.01 and gap < separation then
				push += away.Unit * (separation - gap)
			end
		end
		-- A fixed rate, not one that grows with walk speed: a fast enemy would
		-- push past the overlap in one step and the group would shake apart.
		velocity += push * EncounterConfig.SEPARATION_RATE

		velocity += enemy.Knockback
		enemy.Knockback *= math.exp(-KNOCKBACK_DECAY * dt)

		local nextPosition = position + velocity * dt
		if bounds then
			nextPosition = EnemyBrain.ClampToBounds(outsideObstacles(nextPosition, config.Radius or 0, bounds), bounds)
		end
		enemy.Position = nextPosition

		if nearest and nearestDistance > 0.01 then
			enemy.Facing = toTarget.Unit
		end
	end
end

return EnemyBrain
