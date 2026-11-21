--[[
	GroundCircle

	The red circle on the ground where an attack will land (JumpSmash, Lob, Spin):
	a faint ring the attack's full size, and an inner disc that grows to fill
	it as the hit gets close. Its colors come from the attack's
	TelegraphColor, TelegraphTransparency and TelegraphFillTransparency
	(EnemyAttacksConfig.Get).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local GroundLift = require(script.Parent.GroundLift)

local DISC_THICKNESS = EnemyAttacksConfig.GROUND_LIFT.THICKNESS
-- The smallest the fill is drawn, so a zero-size part never shows up.
local MIN_DIAMETER = 0.05

local get = EnemyAttacksConfig.Get

local GroundCircle = {}
GroundCircle.__index = GroundCircle

export type GroundCircle = typeof(setmetatable(
	{} :: { Ground: Vector3, Radius: number, Lift: number, LiftAt: Vector3, Progress: number?, Ring: BasePart?, Fill: BasePart? },
	GroundCircle
))

local function disc(config, transparency: number): BasePart
	local part = Instance.new("Part")
	part.Name = "AttackTelegraph"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Shape = Enum.PartType.Cylinder
	part.Color = get(config, "TelegraphColor")
	part.Transparency = transparency
	part.Parent = Workspace
	return part
end

-- A flat cylinder's circle lies in its local Y/Z plane, so it's turned onto
-- its side.
local function place(part: BasePart, ground: Vector3, diameter: number, lift: number)
	part.Size = Vector3.new(DISC_THICKNESS, diameter, diameter)
	part.CFrame = CFrame.new(ground + Vector3.new(0, lift, 0)) * CFrame.Angles(0, 0, math.pi / 2)
end

-- How far above `ground` the highest ground under a circle of `radius` is
-- (the path), so it's drawn on top of that.
local function liftOver(ground: Vector3, radius: number): number
	return GroundLift.Over(GroundLift.Sector(ground, Vector3.zAxis, radius, math.pi * 2), ground.Y)
end

-- `ground` is the point on the ground at its centre.
function GroundCircle.new(config, ground: Vector3, radius: number): GroundCircle
	local self = setmetatable({
		Ground = ground,
		Radius = radius,
		Lift = liftOver(ground, radius),
		LiftAt = ground,
		Ring = disc(config, get(config, "TelegraphTransparency")),
		Fill = disc(config, get(config, "TelegraphFillTransparency")),
	}, GroundCircle)
	place(self.Ring :: BasePart, ground, radius * 2, self.Lift + EnemyAttacksConfig.GROUND_LIFT.OUTLINE_LIFT)
	self:SetProgress(0)
	return self
end

-- Moves it to centre on `ground`, for an attack whose reach travels (Spin).
function GroundCircle.MoveTo(self: GroundCircle, ground: Vector3)
	self.Ground = ground
	-- Resampled only once it has moved a fair way, as Spin moves it every frame.
	if (ground - self.LiftAt).Magnitude > EnemyAttacksConfig.GROUND_LIFT.SAMPLE_SPACING / 2 then
		self.Lift = liftOver(ground, self.Radius)
		self.LiftAt = ground
	end
	if self.Ring then
		place(self.Ring, ground, self.Radius * 2, self.Lift + EnemyAttacksConfig.GROUND_LIFT.OUTLINE_LIFT)
	end
end

-- `alpha` (0 to 1) is how far the fill has grown.
function GroundCircle.SetProgress(self: GroundCircle, alpha: number)
	self.Progress = alpha
	if self.Fill then
		place(self.Fill, self.Ground, math.max(self.Radius * 2 * math.clamp(alpha, 0, 1), MIN_DIAMETER), self.Lift + EnemyAttacksConfig.GROUND_LIFT.FILL_LIFT)
	end
end

-- Resizes it, for a circle that shrinks (Flood's closing safe circle).
function GroundCircle.SetRadius(self: GroundCircle, radius: number)
	self.Radius = math.max(radius, MIN_DIAMETER)
	if self.Ring then
		place(self.Ring, self.Ground, self.Radius * 2, self.Lift + EnemyAttacksConfig.GROUND_LIFT.OUTLINE_LIFT)
	end
	self:SetProgress(self.Progress or 0)
end

-- Recolours both its parts (a safe-looking circle revealed as a trap).
function GroundCircle.SetColor(self: GroundCircle, color: Color3)
	for _, part in { self.Ring, self.Fill } do
		if part then
			part.Color = color
		end
	end
end

function GroundCircle.Destroy(self: GroundCircle)
	if self.Ring then
		self.Ring:Destroy()
		self.Ring = nil
	end
	if self.Fill then
		self.Fill:Destroy()
		self.Fill = nil
	end
end

return GroundCircle
