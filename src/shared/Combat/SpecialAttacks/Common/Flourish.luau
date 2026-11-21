--[[
	Flourish

	The light strokes specials draw on top of their rings, lines and
	fireballs, so each reads as its own move: glowing brush-stroke arcs that
	turn as they thin away, splinters shooting out of a point, and arcs
	spinning off a gun's muzzle. Each takes a style table from
	SpecialAttacksConfig (a Kind's default or a weapon's own); the shared look
	(the highlight colour, how many curved pieces an arc has, shard sizes) is
	SpecialAttacksConfig.LOOK.FLOURISH. Angles in styles are degrees.

	Everything is drawn in Workspace.EnemyAttackProps (Fx.Part) and removed on
	its own timer. Client only.
]]

--//Services
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

--//Configs
local SpecialAttacksConfig = require(ReplicatedStorage.Shared.Configs.SpecialAttacksConfig)

--//Modules
local Fx = require(script.Parent.Fx)

local LOOK = SpecialAttacksConfig.LOOK.FLOURISH

-- An arc: a tapered stroke `Sweep` degrees round a circle, `Width` studs at
-- its fattest, turning `Turn` degrees about its centre as it thins to nothing
-- over `Life` seconds. Radius / RadiusShare and Color are read by the caller.
export type ArcStyle = {
	Width: number,
	Life: number,
	Turn: number,
	Sweep: number,
	Radius: number?,
	RadiusShare: number?,
	Color: Color3?,
}

-- Splinters: `Count` shards shooting out from near a point to its radius,
-- tips `Height` studs up (negative: down), fading over `Life` seconds.
export type SplinterStyle = {
	Count: number,
	Height: number,
	Life: number,
	Radius: number?,
}

local Flourish = {}

local random = Random.new()

-- An arc in the local XZ plane of `frame`, `radius` studs out. The whole
-- stroke turns while it thins, so a sweep reads even on a character standing
-- still.
function Flourish.Arc(frame: CFrame, radius: number, color: Color3, style: ArcStyle)
	local holder = Fx.Part(color, Vector3.one * 0.1, frame)
	holder.Name = "SpecialArc"
	holder.Transparency = 1
	local span = math.rad(style.Sweep)
	local sections = LOOK.ARC_SECTIONS
	local info = TweenInfo.new(style.Life)
	-- Bezier handles that bend each straight piece onto the circle.
	local curve = 4 / 3 * math.tan(span / sections / 4) * radius
	local previous: Attachment? = nil
	for i = 0, sections do
		local angle = span * i / sections
		local node = Instance.new("Attachment")
		node.Position = Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
		node.Axis = Vector3.new(-math.sin(angle), 0, math.cos(angle))
		node.Parent = holder
		if previous then
			local beam = Instance.new("Beam")
			beam.Attachment0 = previous
			beam.Attachment1 = node
			beam.FaceCamera = true
			-- Thin at both ends, fattest in the middle.
			beam.Width0 = style.Width * (LOOK.ARC_TIP_WIDTH + math.sin(math.pi * (i - 1) / sections))
			beam.Width1 = style.Width * (LOOK.ARC_TIP_WIDTH + math.sin(math.pi * i / sections))
			beam.CurveSize0 = curve
			beam.CurveSize1 = curve
			beam.Segments = LOOK.ARC_SEGMENTS
			beam.Color = ColorSequence.new(color, color:Lerp(LOOK.HIGHLIGHT, LOOK.ARC_HIGHLIGHT_SHARE))
			beam.LightEmission = LOOK.ARC_LIGHT_EMISSION
			beam.LightInfluence = 0
			beam.Parent = holder
			TweenService:Create(beam, info, { Width0 = 0, Width1 = 0 }):Play()
		end
		previous = node
	end
	TweenService:Create(holder, info, { CFrame = frame * CFrame.Angles(0, math.rad(style.Turn), 0) }):Play()
	Debris:AddItem(holder, style.Life + LOOK.CLEANUP_GRACE)
end

-- Shards shooting out from `center` to about `radius`, each a little paler
-- than `color`. Raised tips give ice and broken ground a different outline
-- from the flat slash strokes.
function Flourish.Splinters(center: Vector3, radius: number, color: Color3, style: SplinterStyle)
	local phase = random:NextNumber(0, 2 * math.pi)
	for i = 1, style.Count do
		local angle = phase + i * 2 * math.pi / style.Count
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local start = center + out * radius * LOOK.SHARD_START_SHARE
		local finish = center
			+ out * radius * random:NextNumber(LOOK.SHARD_REACH.Min, LOOK.SHARD_REACH.Max)
			+ Vector3.yAxis * style.Height * random:NextNumber(LOOK.SHARD_RISE.Min, LOOK.SHARD_RISE.Max)
		local length = (finish - start).Magnitude
		local shade = color:Lerp(LOOK.HIGHLIGHT, random:NextNumber(LOOK.SHARD_PALE.Min, LOOK.SHARD_PALE.Max))
		local shard = Fx.Part(shade, Vector3.new(LOOK.SHARD_SIZE.X, LOOK.SHARD_SIZE.Y, length * LOOK.SHARD_LENGTH_SHARE), CFrame.lookAt(start, finish))
		shard.Name = "SpecialShard"
		Fx.FadeOut(shard, style.Life, {
			CFrame = CFrame.lookAt(finish, finish + (finish - start)),
			Size = LOOK.SHARD_END_SIZE,
		})
	end
end

-- An arc spinning off the gun's muzzle, across the barrel. `spin` flips its
-- turn (1 or -1), so alternate shots spin opposite ways.
function Flourish.MuzzleArc(view: Fx.View, color: Color3, style: ArcStyle, spin: number?)
	local from = view:Muzzle()
	local plane = CFrame.lookAt(from, from + view.Root.CFrame.LookVector) * CFrame.Angles(math.pi / 2, 0, 0)
	local turned = table.clone(style)
	turned.Turn = style.Turn * (spin or 1)
	Flourish.Arc(plane, style.Radius or 1, color, turned)
end

-- The CFrame of an arc lying across `direction` at `point` (a ring round a
-- line), turned `roll` degrees about it.
function Flourish.Across(point: Vector3, direction: Vector3, roll: number?): CFrame
	return CFrame.lookAt(point, point + direction) * CFrame.Angles(math.pi / 2, math.rad(roll or 0), 0)
end

return Flourish
