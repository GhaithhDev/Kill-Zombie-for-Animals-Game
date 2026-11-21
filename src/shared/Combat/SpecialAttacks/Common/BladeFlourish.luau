--[[
	BladeFlourish

	The bigger set pieces of the blade specials:
	  Whirlwind     (the Sword's) a tornado (Shared.Assets.Effects.Whirlwind)
	                grows round the player and spins away, with ribbons
	                spiralling up a funnel.
	  PhantomCuts   (the Katana's Phantom Dash) a run of crossing slashes
	                down the dash's path, then an ink-ray impact at its end.
	  Earthsplitter (the Greatsword's) an ink-ray impact where it lands and
	                glowing cracks running out over the ground round it.
	Each takes a style table from SpecialAttacksConfig (the weapon's special:
	Whirlwind, PhantomCuts, Earthsplitter); the shape of each curve is drawn
	here. Everything is drawn in Workspace.EnemyAttackProps and removed on its
	own timer. Client only.

	Reads from Studio: Shared.Assets.Effects.Whirlwind, a Model with a
	CrownDiameter attribute (studs across its top at scale 1). Shared look:
	SpecialAttacksConfig.LOOK.BLADE.
]]

--//Services
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

--//Configs
local SpecialAttacksConfig = require(ReplicatedStorage.Shared.Configs.SpecialAttacksConfig)

--//Modules
local Fx = require(script.Parent.Fx)
local WorldFilter = require(script.Parent.Parent.Parent.WorldFilter)

local UP = Vector3.yAxis
local TAU = 2 * math.pi
-- The golden angle, so impact rays spread evenly whatever their count.
local GOLDEN_ANGLE = 2.39996

-- A tornado that grows round the player, spins and lifts away, plus Strands
-- ribbons spiralling FunnelHeight studs up over FunnelLife seconds.
export type WhirlwindStyle = {
	TornadoLife: number, -- seconds the tornado lasts
	TornadoScale: number, -- its top across, as a share of the special's radius
	GrowShare: number, -- share of its life it takes to grow to full size
	FadeFrom: number, -- share of its life it starts fading and lifting at
	Lift: number, -- studs it rises as it fades
	Turns: number, -- full turns it spins over its life
	Transparency: number, -- how see-through it is at its most solid
	FunnelLife: number, -- seconds the ribbons last
	Strands: number,
	FunnelHeight: number, -- studs
	HighlightShare: number, -- each ribbon this much paler than the last
}

-- Cuts crossing the dash's path, one per Spacing studs (MinCuts to MaxCuts),
-- Stagger seconds apart, then an Impact of ImpactRays rays ImpactSize studs
-- across at its end.
export type PhantomCutsStyle = {
	Spacing: number,
	MinCuts: number,
	MaxCuts: number,
	Stagger: number,
	Reach: number, -- studs each cut runs either side of the path
	Width: number,
	Time: number, -- seconds each cut fades over
	CoreWidth: number, -- its white core
	CoreTime: number,
	ImpactSize: number,
	ImpactRays: number,
}

-- An Impact of ImpactShare of the radius with ImpactRays rays, then Cracks
-- cracks of Segments pieces each running out to the radius, glowing then
-- fading over Life seconds (the last FadeShare of it).
export type EarthsplitterStyle = {
	ImpactShare: number,
	ImpactRays: number,
	Cracks: number,
	Segments: number,
	Width: number, -- studs at a crack's root, a quarter thinner each piece out
	Life: number,
	FadeShare: number,
	CrackColor: Color3, -- the dark groove under the glow
}

local BLADE = SpecialAttacksConfig.LOOK.BLADE

local BladeFlourish = {}

local function holder(name: string, frame: CFrame, life: number): BasePart
	local part = Fx.Part(BLADE.WHITE, Vector3.one * 0.1, frame)
	part.Name = name
	part.Transparency = 1
	Debris:AddItem(part, life)
	return part
end

local function node(parent: Instance, position: Vector3): Attachment
	local attachment = Instance.new("Attachment")
	attachment.Position = position
	attachment.Parent = parent
	return attachment
end

local function ribbon(a: Attachment, b: Attachment, width0: number, width1: number, color: Color3, emission: number): Beam
	local beam = Instance.new("Beam")
	beam.Attachment0 = a
	beam.Attachment1 = b
	beam.Color = ColorSequence.new(color)
	beam.FaceCamera = true
	beam.Width0 = width0
	beam.Width1 = width1
	beam.Transparency = NumberSequence.new(0)
	beam.LightEmission = emission
	beam.LightInfluence = 0
	beam.Segments = 1
	beam.Parent = a.Parent
	return beam
end

-- Calls `update(alpha)` every frame for `life` seconds, then destroys `instance`.
local function animate(instance: Instance, life: number, update: (number) -> ())
	local elapsed = 0
	local connection: RBXScriptConnection
	connection = RunService.Heartbeat:Connect(function(dt: number)
		elapsed += dt
		if not instance.Parent or elapsed >= life then
			connection:Disconnect()
			instance:Destroy()
			return
		end
		update(elapsed / life)
	end)
end

local function setTransparency(beams: { Beam }, value: number)
	local sequence = NumberSequence.new(value)
	for _, beam in beams do
		beam.Transparency = sequence
	end
end

-- Tapered ink rays round a brief white core: a hit with a crisp outline.
local function impact(frame: CFrame, size: number, color: Color3, count: number)
	local part = holder("BladeImpact", frame, BLADE.IMPACT_LIFE + BLADE.CLEANUP_GRACE)
	local beams = {}
	for i = 1, count do
		local angle = i * GOLDEN_ANGLE
		local direction = Vector3.new(math.cos(angle), (i % 5) * 0.18, math.sin(angle)).Unit
		local reach = size * (0.63 + (i % 4) * 0.12)
		local shade = if i % 3 == 0 then BLADE.INK elseif i % 3 == 1 then BLADE.WHITE else color
		table.insert(beams, ribbon(node(part, direction * size * 0.11), node(part, direction * reach), reach * 0.13, 0.02, shade, 0))
	end
	local core = Fx.Part(BLADE.WHITE, Vector3.one * size * 0.38, frame, Enum.PartType.Ball)
	Fx.FadeOut(core, BLADE.IMPACT_CORE_TIME, { Size = Vector3.one * 0.15 })
	animate(part, BLADE.IMPACT_LIFE, function(alpha: number)
		setTransparency(beams, alpha ^ 2)
	end)
end

local function showTornado(center: Vector3, radius: number, style: WhirlwindStyle)
	local effects = ReplicatedStorage.Shared.Assets:FindFirstChild("Effects")
	local template = effects and effects:FindFirstChild("Whirlwind")
	if not (template and template:IsA("Model")) then
		warn("BladeFlourish: Shared.Assets.Effects.Whirlwind is missing, so the Whirlwind has no tornado")
		return
	end
	local tornado = template:Clone()
	local parts = {}
	for _, part in tornado:GetDescendants() do
		if part:IsA("BasePart") then
			table.insert(parts, part)
		end
	end
	local crown = tornado:GetAttribute("CrownDiameter")
	local fullScale = tornado:GetScale() * radius * style.TornadoScale / (if typeof(crown) == "number" then crown else 1)
	local function pose(alpha: number)
		local grow = 1 - (1 - math.min(alpha / style.GrowShare, 1)) ^ 2
		local fade = math.clamp((alpha - style.FadeFrom) / (1 - style.FadeFrom), 0, 1)
		-- Starts a little over half size and keeps swelling as it fades.
		tornado:ScaleTo(fullScale * (0.54 + 0.46 * grow + 0.08 * fade))
		-- Spins fast at first, slowing toward the end.
		local spin = -TAU * style.Turns * (alpha - 0.25 * alpha * alpha)
		tornado:PivotTo(CFrame.new(center + UP * (0.12 + style.Lift * fade)) * CFrame.Angles(0, spin, 0))
		for _, part in parts do
			part.LocalTransparencyModifier = style.Transparency + (1 - style.Transparency) * fade
		end
	end
	pose(0)
	tornado.Parent = WorldFilter.PropsFolder()
	Debris:AddItem(tornado, style.TornadoLife + BLADE.CLEANUP_GRACE)
	animate(tornado, style.TornadoLife, pose)
end

function BladeFlourish.Whirlwind(center: Vector3, radius: number, color: Color3, style: WhirlwindStyle)
	showTornado(center, radius, style)
	local frame = CFrame.new(center)
	local part = holder("WhirlwindFunnel", frame, style.FunnelLife + BLADE.CLEANUP_GRACE)
	local strips = {}
	local steps = BLADE.FUNNEL_STEPS
	for strand = 1, style.Strands do
		local previous: Attachment? = nil
		local previousWidth = 0
		local shade = color:Lerp(BLADE.WHITE, strand * style.HighlightShare)
		for step = 0, steps do
			local t = step / steps
			-- Each strand winds most of a turn as it climbs and widens.
			local angle = strand * TAU / style.Strands + t * TAU * 0.86
			local out = radius * (0.13 + 0.68 * t)
			local point = node(part, Vector3.new(out * math.cos(angle), 0.35 + t * style.FunnelHeight, out * math.sin(angle)))
			local width = (0.05 + math.sin(math.pi * t)) * (0.8 + t)
			if previous then
				table.insert(strips, ribbon(previous, point, previousWidth, width, shade, 0.55))
			end
			previous, previousWidth = point, width
		end
	end
	animate(part, style.FunnelLife, function(alpha: number)
		part.CFrame = frame * CFrame.new(0, alpha * alpha * 2, 0) * CFrame.Angles(0, -TAU * (1.65 * alpha - 0.4 * alpha * alpha), 0)
		setTransparency(strips, 0.12 + 0.88 * alpha ^ 3)
	end)
end

function BladeFlourish.PhantomCuts(start: Vector3, finish: Vector3, facing: Vector3, color: Color3, style: PhantomCutsStyle)
	local delta = finish - start
	local direction = if delta.Magnitude > 0.05 then delta.Unit else facing
	local frame = CFrame.lookAt(finish, finish + direction)
	local count = math.clamp(math.ceil(delta.Magnitude / style.Spacing), style.MinCuts, style.MaxCuts)
	for i = 1, count do
		task.delay((i - 1) * style.Stagger, function()
			local center = start:Lerp(finish, i / count)
			-- Alternate sides, each a little different, so they cross.
			local side = if i % 2 == 0 then 1 else -1
			local axis = frame.RightVector * side * (style.Reach + i % 3) + UP * (2 + i % 2) + direction * 1.3
			Fx.Line(center - axis, center + axis, style.Width, color, style.Time)
			Fx.Line(center - axis * 1.18 + UP * 0.17, center + axis * 1.18 + UP * 0.17, style.CoreWidth, BLADE.WHITE, style.CoreTime)
		end)
	end
	task.delay((count - 1) * style.Stagger, impact, frame, style.ImpactSize, color, style.ImpactRays)
end

function BladeFlourish.Earthsplitter(point: Vector3, radius: number, color: Color3, style: EarthsplitterStyle)
	impact(CFrame.new(point + UP * 0.7), radius * style.ImpactShare, color, style.ImpactRays)
	local part = holder("EarthsplitterCracks", CFrame.new(point), style.Life + BLADE.CLEANUP_GRACE)
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = WorldFilter.Exclude({})
	params.RespectCanCollide = true
	local cracks = {}
	-- The ground at `offset` from the point (nil off a ledge or a wall).
	local function ground(offset: Vector3): Vector3?
		local hit = workspace:Raycast(point + offset + UP * 3, -UP * 7, params)
		if hit and hit.Normal.Y > 0.55 then
			return hit.Position - point + hit.Normal * 0.13
		end
		return nil
	end
	local function crack(a: Vector3?, b: Vector3?, width: number)
		if not a or not b or math.abs(a.Y - b.Y) > 1.6 then
			return
		end
		table.insert(cracks, ribbon(node(part, a), node(part, b), width, width * 0.48, style.CrackColor, 0))
		table.insert(cracks, ribbon(node(part, a + UP * 0.035), node(part, b + UP * 0.035), width * 0.32, 0.025, color, 0.75))
	end
	for i = 1, style.Cracks do
		local angle = i * TAU / style.Cracks + math.sin(i * 4) * 0.13
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local side = Vector3.new(-out.Z, 0, out.X)
		local previous = ground(out * 0.6)
		for j = 1, style.Segments do
			-- Wandering a little sideways, each crack a slightly different length.
			local offset = out * radius * j / style.Segments * (0.78 + i % 3 * 0.075) + side * math.sin(i + j * 2.8) * 1.5
			local nextPoint = ground(offset)
			crack(previous, nextPoint, style.Width * (1 - (j - 1) * 0.25))
			if j == 2 then
				crack(nextPoint, ground(offset + out * 2 + side * 3), style.Width * 0.42)
			end
			previous = nextPoint
		end
	end
	animate(part, style.Life, function(alpha: number)
		setTransparency(cracks, math.clamp((alpha - (1 - style.FadeShare)) / style.FadeShare, 0, 1))
	end)
end

return BladeFlourish
