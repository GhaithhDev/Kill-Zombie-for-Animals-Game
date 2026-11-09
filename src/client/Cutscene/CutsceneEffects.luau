--[[
	CutsceneEffects

	One-off visuals the scenes fire: tracers, sparks, muzzle flashes, floating
	damage text, dust and the giant's shadow. All go under the set's Folder and
	the director's Trove, so a skip clears anything still on screen.
]]

local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local CutsceneConfig = require(ReplicatedStorage.Shared.Configs.CutsceneConfig)

local Props = CutsceneConfig.Props

local CutsceneEffects = {}

local function makePart(folder: Instance, size: Vector3, color: Color3, material: Enum.Material?): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Size = size
	part.Color = color
	part.Material = material or Enum.Material.Neon
	part.Parent = folder
	return part
end

-- Fires a streak from `from` to `to`.
function CutsceneEffects.Tracer(director, folder: Instance, from: Vector3, to: Vector3, spec, stretch: number?)
	local part = makePart(folder, Vector3.new(spec.Width, spec.Width, spec.Length), spec.Color)
	if spec.Rounded then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = part
	end
	director.Trove:Add(part)
	local rotation = CFrame.lookAt(from, to).Rotation
	part.CFrame = CFrame.new(from) * rotation
	local seconds = spec.Seconds * (stretch or 1)
	local tween = TweenService:Create(part, TweenInfo.new(seconds, Enum.EasingStyle.Linear), { CFrame = CFrame.new(to) * rotation })
	tween:Play()
	Debris:AddItem(part, seconds + 0.05)
end

local function burstEmitter(folder: Instance, position: Vector3): (Part, Attachment)
	local holder = makePart(folder, Vector3.one * 0.1, Color3.new(), Enum.Material.SmoothPlastic)
	holder.Transparency = 1
	holder.Position = position
	return holder, Instance.new("Attachment", holder)
end

local function burst(director, folder: Instance, position: Vector3, count: number, properties)
	local holder, attachment = burstEmitter(folder, position)
	director.Trove:Add(holder)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Enabled = false
	emitter.SpreadAngle = Vector2.new(180, 180)
	for key, value in properties do
		emitter[key] = value
	end
	emitter.Parent = attachment
	emitter:Emit(count)
	Debris:AddItem(holder, 3)
end

function CutsceneEffects.Sparks(director, folder: Instance, position: Vector3, count: number, color: Color3?)
	burst(director, folder, position, count, {
		Texture = Props.HeartTexture,
		Color = ColorSequence.new(color or Props.Tracer.Color),
		Size = NumberSequence.new(0.35, 0),
		Speed = NumberRange.new(10, 18),
		Lifetime = NumberRange.new(0.15, 0.3),
		LightEmission = 1,
	})
end

function CutsceneEffects.Hearts(director, folder: Instance, position: Vector3, count: number)
	burst(director, folder, position, count, {
		Texture = Props.HeartTexture,
		Color = ColorSequence.new(Props.HeartColor),
		Size = NumberSequence.new(0.5, 0.1),
		Speed = NumberRange.new(2, 5),
		Lifetime = NumberRange.new(0.5, 0.9),
		Acceleration = Vector3.new(0, 4, 0),
		LightEmission = 0.6,
	})
end

function CutsceneEffects.Dust(director, folder: Instance, position: Vector3, count: number, size: number)
	burst(director, folder, position, count, {
		Texture = Props.DustTexture,
		Color = ColorSequence.new(Props.DustColor),
		Size = NumberSequence.new(size * 0.5, size),
		Transparency = NumberSequence.new(0.1, 1),
		Speed = NumberRange.new(size * 1.2, size * 2.6),
		Lifetime = NumberRange.new(0.6, 1.2),
		Drag = 3,
	})
end

function CutsceneEffects.Flash(director, folder: Instance, position: Vector3, size: number, color: Color3?)
	local part = makePart(folder, Vector3.one * size, color or Color3.fromRGB(255, 230, 150))
	part.Shape = Enum.PartType.Ball
	part.Position = position
	director.Trove:Add(part)
	local tween = TweenService:Create(part, TweenInfo.new(0.1), { Size = Vector3.one * size * 1.6, Transparency = 1 })
	tween:Play()
	Debris:AddItem(part, 0.15)
end

function CutsceneEffects.FloatText(director, folder: Instance, position: Vector3, text: string)
	local holder = makePart(folder, Vector3.one * 0.1, Color3.new(), Enum.Material.SmoothPlastic)
	holder.Transparency = 1
	holder.Position = position
	director.Trove:Add(holder)

	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(160, 70)
	gui.AlwaysOnTop = true
	gui.Parent = holder

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextScaled = true
	label.TextColor3 = Props.DamageTextColor
	label.FontFace = Font.new("rbxasset://fonts/families/FredokaOne.json")
	label.TextStrokeTransparency = 0
	label.Parent = gui

	TweenService:Create(holder, TweenInfo.new(0.8), { Position = position + Vector3.new(0, 2.5, 0) }):Play()
	TweenService:Create(label, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	Debris:AddItem(holder, 0.9)
end

-- The giant's shadow sliding over the ground, one flat block for each body part
-- (FirstRescueGiant.ShadowPieces), so it has the giant's blocky shape. It arrives
-- with its feet at the giant's feet. Returns the parts, for removing later.
function CutsceneEffects.GiantShadow(director, folder: Instance, origin: Vector3, feet: Vector3, pieces, seconds: number): { BasePart }
	local config = Props.Shadow
	local y = origin.Y + config.GroundLift
	local info = TweenInfo.new(seconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	local parts = {}

	for _, piece in pieces do
		local part = makePart(folder, Vector3.new(piece.Width, 0.05, piece.Length), Color3.new(), Enum.Material.SmoothPlastic)
		part.Transparency = config.Transparency
		director.Trove:Add(part)
		table.insert(parts, part)

		local function at(feetZ: number): CFrame
			return CFrame.new(origin.X + feet.X + piece.X, y, origin.Z + feetZ + piece.Along)
		end
		part.CFrame = at(config.StartZ)
		TweenService:Create(part, info, { CFrame = at(feet.Z) }):Play()
	end
	return parts
end

-- Darkens the whole picture.
function CutsceneEffects.Darken(director, spec, seconds: number): ColorCorrectionEffect
	local effect = Instance.new("ColorCorrectionEffect")
	effect.Name = "CutsceneDarken"
	effect.Parent = Lighting
	director.Trove:Add(effect)
	TweenService:Create(effect, TweenInfo.new(seconds, Enum.EasingStyle.Sine), {
		Brightness = spec.Brightness,
		Saturation = spec.Saturation,
	}):Play()
	return effect
end

return CutsceneEffects
