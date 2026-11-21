--[[
	GroundStrip

	A red strip on the ground where a line attack will run (FenceLine): a
	faint band the attack's full length and width, and an inner band that
	grows along it from the start as the hit gets close. Its colors come
	from the attack's TelegraphColor, TelegraphTransparency and
	TelegraphFillTransparency (EnemyAttacksConfig.Get), like GroundCircle.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local GroundLift = require(script.Parent.GroundLift)

local THICKNESS = EnemyAttacksConfig.GROUND_LIFT.THICKNESS
-- The shortest the fill is drawn, so a zero-size part never shows up.
local MIN_LENGTH = 0.05

local get = EnemyAttacksConfig.Get

local GroundStrip = {}
GroundStrip.__index = GroundStrip

export type GroundStrip = typeof(setmetatable(
	{} :: {
		Start: Vector3,
		Direction: Vector3,
		Length: number,
		Width: number,
		-- Studs it's raised so the path under it doesn't cover it (GroundLift).
		Lift: number,
		Band: BasePart?,
		Fill: BasePart?,
	},
	GroundStrip
))

local function band(config, transparency: number): BasePart
	local part = Instance.new("Part")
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
	return part
end

-- `length` studs of it, from `start` along `direction`, `lift` above the
-- ground so the fill draws over the band.
local function place(self: GroundStrip, part: BasePart, length: number, lift: number)
	local middle = self.Start + self.Direction * (length / 2) + Vector3.new(0, self.Lift + lift, 0)
	part.Size = Vector3.new(self.Width, THICKNESS, length)
	part.CFrame = CFrame.lookAt(middle, middle + self.Direction)
end

-- `start` is the point on the ground it begins at; `direction` is flat.
function GroundStrip.new(config, start: Vector3, direction: Vector3, length: number, width: number): GroundStrip
	local self = setmetatable({
		Start = start,
		Direction = direction,
		Length = length,
		Width = width,
		Lift = GroundLift.Over(GroundLift.Rectangle(start + direction * (length / 2), direction, length, width), start.Y),
		Band = band(config, get(config, "TelegraphTransparency")),
		Fill = band(config, get(config, "TelegraphFillTransparency")),
	}, GroundStrip)
	place(self, self.Band :: BasePart, length, EnemyAttacksConfig.GROUND_LIFT.OUTLINE_LIFT)
	self:SetProgress(0)
	return self
end

-- `alpha` (0 to 1) is how far along the fill has grown.
function GroundStrip.SetProgress(self: GroundStrip, alpha: number)
	if self.Fill then
		place(self, self.Fill, math.max(self.Length * math.clamp(alpha, 0, 1), MIN_LENGTH), EnemyAttacksConfig.GROUND_LIFT.FILL_LIFT)
	end
end

function GroundStrip.Destroy(self: GroundStrip)
	if self.Band then
		self.Band:Destroy()
		self.Band = nil
	end
	if self.Fill then
		self.Fill:Destroy()
		self.Fill = nil
	end
end

return GroundStrip
