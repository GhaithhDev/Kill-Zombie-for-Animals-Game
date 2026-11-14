--[[
	EnemyBrain

	Moves a group of enemies one step: each walks toward the nearest target
	until StopDistance, spreads out from the others, rides out any knockback,
	stays inside its bounds and faces where it's going. One that's Rooted (it's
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

EnemyBrain.KNOCKBACK_DECAY = KNOCKBACK_DECAY

export type Bounds = {
	CFrame: CFrame,
	Size: Vector3,
	-- Studs kept between enemies and the edge.
	Margin: number,
}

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
			local speed = if dt > 0 then math.min(config.WalkSpeed, (nearestDistance - reach) / dt) else 0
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
			nextPosition = EnemyBrain.ClampToBounds(nextPosition, bounds)
		end
		enemy.Position = nextPosition

		if nearest and nearestDistance > 0.01 then
			enemy.Facing = toTarget.Unit
		end
	end
end

return EnemyBrain
