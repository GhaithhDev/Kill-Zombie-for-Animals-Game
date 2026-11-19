--!strict
--[[
	GroundLift

	How far a flat telegraph must rise above the ground it was placed on so
	that nothing on the ground under it covers it: the path down the middle
	of every area stands proud of the grass, so a strip, circle or cone laid
	at the grass's height vanished where it crossed the path. Every ground
	telegraph (GroundCircle, GroundSector, GroundStrip, Flood's glow) samples
	its footprint here and draws on the highest surface it finds.

	Only surfaces up to EnemyAttacksConfig.GROUND_LIFT.MAX_STEP above the
	base count, so a wall, tree or rock in the footprint doesn't lift it into
	the air. Client only (it excludes the props folder through WorldFilter).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local WorldFilter = require(script.Parent.Parent.Parent.WorldFilter)

local SETTINGS = EnemyAttacksConfig.GROUND_LIFT

local GroundLift = {}

local function params(): RaycastParams
	local raycastParams = RaycastParams.new()
	raycastParams.FilterType = Enum.RaycastFilterType.Exclude
	raycastParams.FilterDescendantsInstances = WorldFilter.Exclude({})
	raycastParams.RespectCanCollide = true
	return raycastParams
end

-- Studs above `baseY` of the highest walkable surface under any of `points`
-- (only X and Z are read), 0 if none is higher.
function GroundLift.Over(points: { Vector3 }, baseY: number): number
	local raycastParams = params()
	local top = baseY
	local down = Vector3.new(0, -(SETTINGS.MAX_STEP + SETTINGS.PROBE_BELOW), 0)
	for _, point in points do
		local from = Vector3.new(point.X, baseY + SETTINGS.MAX_STEP, point.Z)
		local hit = Workspace:Raycast(from, down, raycastParams)
		if hit and hit.Position.Y > top then
			top = hit.Position.Y
		end
	end
	return top - baseY
end

-- Points on a grid over a flat rectangle: its centre `center`, `forward` the
-- flat direction of its `length`, `width` across it. Edges included.
function GroundLift.Rectangle(center: Vector3, forward: Vector3, length: number, width: number): { Vector3 }
	local flat = Vector3.new(forward.X, 0, forward.Z)
	local along = if flat.Magnitude > 0.001 then flat.Unit else Vector3.zAxis
	local across = along:Cross(Vector3.yAxis)
	local spacing = math.max(SETTINGS.SAMPLE_SPACING, math.sqrt(length * width / SETTINGS.MAX_SAMPLES))
	local stepsAlong = math.max(1, math.ceil(length / spacing))
	local stepsAcross = math.max(1, math.ceil(width / spacing))
	local points = {}
	for i = 0, stepsAlong do
		for j = 0, stepsAcross do
			local a = (i / stepsAlong - 0.5) * length
			local b = (j / stepsAcross - 0.5) * width
			table.insert(points, center + along * a + across * b)
		end
	end
	return points
end

-- Points over a flat pie slice from `apex` along `direction`, `range` studs
-- out and `angle` radians wide (a full circle at 2π).
function GroundLift.Sector(apex: Vector3, direction: Vector3, range: number, angle: number): { Vector3 }
	local flat = Vector3.new(direction.X, 0, direction.Z)
	local forward = if flat.Magnitude > 0.001 then flat.Unit else Vector3.zAxis
	-- The slice's area is angle / 2 x range².
	local spacing = math.max(SETTINGS.SAMPLE_SPACING, math.sqrt(angle / 2 * range * range / SETTINGS.MAX_SAMPLES))
	local points = { apex }
	local rings = math.max(1, math.ceil(range / spacing))
	for ring = 1, rings do
		local radius = range * ring / rings
		local count = math.max(2, math.ceil(radius * angle / spacing))
		for k = 0, count do
			local turn = -angle / 2 + angle * k / count
			table.insert(points, apex + CFrame.Angles(0, turn, 0):VectorToWorldSpace(forward) * radius)
		end
	end
	return points
end

return GroundLift
