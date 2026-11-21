--!strict
--[[
	NumberPlacement

	Where a damage number appears: on a ring round the hit enemy's outline as
	the camera sees it (its bounding box widened by a margin, in the camera's
	right/up plane), never on top of it, so even a huge boss's numbers stay
	clear of its body. Each new number on the same enemy steps further round
	the ring (DamageNumberConfig.PLACEMENT), so consecutive numbers spread out.

	Without a model (gone already, or a target that isn't one) it falls back
	to just above the hit position.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local DamageNumberConfig = require(ReplicatedStorage.Shared.Configs.DamageNumberConfig)

local PLACEMENT = DamageNumberConfig.PLACEMENT

local NumberPlacement = {}

-- The next step round the ring, per enemy (weak, so dead enemies drop out).
local nextStep: { [any]: number } = setmetatable({}, { __mode = "k" }) :: any

local function nextAngle(key: any): number
	local step = nextStep[key] or math.random(0, 7)
	nextStep[key] = step + 1
	local span = PLACEMENT.MAX_ANGLE - PLACEMENT.MIN_ANGLE
	local along = (step * PLACEMENT.STEP_ANGLE) % span
	local jitter = (math.random() * 2 - 1) * PLACEMENT.JITTER_ANGLE
	return math.rad(PLACEMENT.MIN_ANGLE + along + jitter)
end

-- A world point for the next number on `key`, round `model` if it's still in
-- the world, else `fallback`.
function NumberPlacement.Around(key: any, model: Model?, fallback: Vector3): Vector3
	local camera = Workspace.CurrentCamera
	if not (model and model.Parent and camera) then
		return fallback + Vector3.yAxis * PLACEMENT.FALLBACK_LIFT
	end

	local boxCFrame, size = model:GetBoundingBox()
	local halfWidth = math.max(size.X, size.Z) / 2 + PLACEMENT.MARGIN
	local halfHeight = (size.Y / 2) * PLACEMENT.VERTICAL_SHARE + PLACEMENT.MARGIN

	local look = camera.CFrame.LookVector
	local right = Vector3.new(-look.Z, 0, look.X)
	right = if right.Magnitude > 1e-3 then right.Unit else Vector3.xAxis

	local angle = nextAngle(key)
	return boxCFrame.Position + right * (math.cos(angle) * halfWidth) + Vector3.yAxis * (math.sin(angle) * halfHeight)
end

return NumberPlacement
