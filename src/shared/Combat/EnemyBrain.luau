--[[
	EnemyBrain

	Moves a group of enemies toward a target position, one step per frame:
	walk until StopDistance, spread out from each other, ride out any
	knockback, stick to the ground and face the target. Enemies are moved by
	CFrame, never by physics, so they can't collide with or push anything.

	Knows nothing about where it runs, so the same step can drive client-side
	solo enemies now and server-side ones later.
]]

--//Services
local Workspace = game:GetService("Workspace")

local EnemyBrain = {}

local KNOCKBACK_DECAY = 8 -- per second, exponential
local GROUND_PROBE_UP = 4
local GROUND_PROBE_DOWN = 20

-- Each enemy passed in needs: Alive, Root (anchored PrimaryPart), Config
-- (EnemiesConfig entry), Knockback (Vector3), HipHeight and Emerge (0 to 1,
-- how far out of the ground it has risen).
function EnemyBrain.Step(enemies: { any }, targetPosition: Vector3, dt: number, groundParams: RaycastParams)
	for _, enemy in enemies do
		if not enemy.Alive then
			continue
		end
		local root = enemy.Root
		local position = root.Position
		local config = enemy.Config

		local toTarget = (targetPosition - position) * Vector3.new(1, 0, 1)
		local distance = toTarget.Magnitude
		local velocity = Vector3.zero
		if distance > config.StopDistance then
			velocity = toTarget.Unit * config.WalkSpeed
		end

		local push = Vector3.zero
		for _, other in enemies do
			if other == enemy or not other.Alive then
				continue
			end
			local away = (position - other.Root.Position) * Vector3.new(1, 0, 1)
			local gap = away.Magnitude
			if gap > 0.01 and gap < config.Separation then
				push += away.Unit * (config.Separation - gap)
			end
		end
		velocity += push * config.WalkSpeed * 0.5

		velocity += enemy.Knockback
		enemy.Knockback *= math.exp(-KNOCKBACK_DECAY * dt)

		local nextPosition = position + velocity * dt
		local ground = Workspace:Raycast(
			nextPosition + Vector3.new(0, GROUND_PROBE_UP, 0),
			Vector3.new(0, -GROUND_PROBE_DOWN, 0),
			groundParams
		)
		local groundY = if ground then ground.Position.Y else position.Y - enemy.HipHeight
		local sink = (1 - enemy.Emerge) * enemy.HipHeight * 2
		nextPosition = Vector3.new(nextPosition.X, groundY + enemy.HipHeight - sink, nextPosition.Z)

		local look = if distance > 0.01 then toTarget.Unit else root.CFrame.LookVector
		root.CFrame = CFrame.lookAt(nextPosition, nextPosition + look)
	end
end

return EnemyBrain
