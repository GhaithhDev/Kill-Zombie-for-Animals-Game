--[[
	GroundSector

	A slice of a circle on the ground, for attacks that hit a cone in front of
	the enemy (Cone): a faint outline the attack's full reach, and a fill that
	grows outward from its point as the hit gets close. Its colors come from
	the attack's TelegraphColor, TelegraphTransparency and
	TelegraphFillTransparency (EnemyAttacksConfig.Get).

	Each layer is SLICES thin triangles fanned around the point; each triangle
	is two WedgeParts back to back.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local GroundLift = require(script.Parent.GroundLift)

local SLICES = 8
local THICKNESS = EnemyAttacksConfig.GROUND_LIFT.THICKNESS
-- The smallest a wedge is drawn, so a zero-size part never shows up.
local MIN_SIZE = 0.05
local UP = Vector3.yAxis

local get = EnemyAttacksConfig.Get

local GroundSector = {}
GroundSector.__index = GroundSector

export type GroundSector = typeof(setmetatable(
	{} :: {
		Apex: Vector3,
		Direction: Vector3,
		Range: number,
		Angle: number,
		-- Studs it's raised so the path under it doesn't cover it (GroundLift).
		Lift: number,
		Outline: { WedgePart },
		Fill: { WedgePart },
	},
	GroundSector
))

local function wedges(config, transparency: number): { WedgePart }
	local parts = {}
	for _ = 1, SLICES * 2 do
		local part = Instance.new("WedgePart")
		part.Name = "AttackTelegraph"
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Material = Enum.Material.Neon
		part.Color = get(config, "TelegraphColor")
		part.Transparency = transparency
		part.Parent = Workspace
		table.insert(parts, part)
	end
	return parts
end

-- Lays a wedge flat as the right triangle with its right angle at `corner`
-- and its other corners at `apex` and `tip`.
local function placeRightTriangle(part: WedgePart, apex: Vector3, corner: Vector3, tip: Vector3)
	local toTip, toApex = tip - corner, apex - corner
	local height, length = math.max(toTip.Magnitude, MIN_SIZE), math.max(toApex.Magnitude, MIN_SIZE)
	-- The wedge's right angle is at its local (0, -Y/2, +Z/2), with its -Z
	-- edge running to `apex` and its +Y edge to `tip`.
	local yAxis = if toTip.Magnitude > 0 then toTip.Unit else Vector3.xAxis
	local zAxis = if toApex.Magnitude > 0 then -toApex.Unit else Vector3.zAxis
	-- Thickness is either way up; pick the one that keeps the axes right-handed.
	local xAxis = if UP:Cross(yAxis):Dot(zAxis) >= 0 then UP else -UP
	part.Size = Vector3.new(THICKNESS, height, length)
	part.CFrame = CFrame.fromMatrix(corner + yAxis * height / 2 - zAxis * length / 2, xAxis, yAxis, zAxis)
end

local function placeLayer(self: GroundSector, parts: { WedgePart }, range: number, lift: number)
	local apex = self.Apex + Vector3.new(0, self.Lift + lift, 0)
	local half = self.Angle / 2
	for slice = 1, SLICES do
		local from = -half + self.Angle * (slice - 1) / SLICES
		local to = -half + self.Angle * slice / SLICES
		local left = apex + CFrame.Angles(0, from, 0):VectorToWorldSpace(self.Direction) * range
		local right = apex + CFrame.Angles(0, to, 0):VectorToWorldSpace(self.Direction) * range
		local middle = (left + right) / 2
		placeRightTriangle(parts[slice * 2 - 1], apex, middle, left)
		placeRightTriangle(parts[slice * 2], apex, middle, right)
	end
end

-- `apex` is the point on the ground it fans out from, `direction` the flat
-- direction of its middle, `range` its radius in studs and `angle` its full
-- width in degrees.
function GroundSector.new(config, apex: Vector3, direction: Vector3, range: number, angle: number): GroundSector
	local self = setmetatable({
		Apex = apex,
		Direction = (direction * Vector3.new(1, 0, 1)).Unit,
		Range = range,
		Angle = math.rad(angle),
		Lift = GroundLift.Over(GroundLift.Sector(apex, direction, range, math.rad(angle)), apex.Y),
		Outline = wedges(config, get(config, "TelegraphTransparency")),
		Fill = wedges(config, get(config, "TelegraphFillTransparency")),
	}, GroundSector)
	placeLayer(self, self.Outline, range, EnemyAttacksConfig.GROUND_LIFT.OUTLINE_LIFT)
	self:SetProgress(0)
	return self
end

-- `alpha` (0 to 1) is how far the fill has grown out from the point.
function GroundSector.SetProgress(self: GroundSector, alpha: number)
	placeLayer(self, self.Fill, math.max(self.Range * math.clamp(alpha, 0, 1), MIN_SIZE), EnemyAttacksConfig.GROUND_LIFT.FILL_LIFT)
end

function GroundSector.Destroy(self: GroundSector)
	for _, part in self.Outline do
		part:Destroy()
	end
	for _, part in self.Fill do
		part:Destroy()
	end
	table.clear(self.Outline)
	table.clear(self.Fill)
end

return GroundSector
