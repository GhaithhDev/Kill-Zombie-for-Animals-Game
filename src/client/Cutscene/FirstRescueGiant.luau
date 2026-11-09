--[[
	FirstRescueGiant

	The enormous zombie. Its template is one glued-together body with no joints,
	so this anchors every part and places them itself each time it's posed: the
	head tips about the neck, and the kicking leg swings from the hip.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CutsceneConfig = require(ReplicatedStorage.Shared.Configs.CutsceneConfig)
local CutsceneActors = require(script.Parent.CutsceneActors)

local Assets = ReplicatedStorage.Shared.Assets
local Config = CutsceneConfig.Giant

local FirstRescueGiant = {}
FirstRescueGiant.__index = FirstRescueGiant

function FirstRescueGiant.new(director, folder: Instance, origin: Vector3)
	local model = CutsceneActors.Spawn(director, Assets.Bosses[Config.Model], folder, Config.Scale, true)
	for _, joint in model:GetDescendants() do
		if joint:IsA("WeldConstraint") then
			joint:Destroy()
		end
	end

	local ground = origin + Config.Position
	CutsceneActors.Place(model, ground, ground + Vector3.new(0, 0, 100))

	local root = model.PrimaryPart
	local self = setmetatable({
		Model = model,
		Director = director,
		Rest = root.CFrame,
		Parts = {},
		HeadTilt = 0,
		HeadRoll = 0,
		KickAngle = 0,
	}, FirstRescueGiant)

	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			self.Parts[part.Name] = {
				Part = part,
				Offset = root.CFrame:ToObjectSpace(part.CFrame),
				Size = part.Size,
				Transparency = part.Transparency, -- the Root is an invisible box
			}
		end
	end

	self:_light()
	self:Apply()
	return self
end

function FirstRescueGiant:_light()
	for _, name in { "LeftEye", "RightEye" } do
		local entry = self.Parts[name]
		if entry then
			entry.Part.Color = Config.EyeColor
			local light = Instance.new("PointLight")
			light.Color = Config.EyeColor
			light.Brightness = Config.EyeLightBrightness
			light.Range = Config.EyeLightRange
			light.Parent = entry.Part
		end
	end
end

-- Puts every part where the current pose says.
function FirstRescueGiant:Apply()
	local rest = self.Rest
	local neck = CFrame.new(0, Config.NeckY * Config.Scale, 0)
	local headTurn = neck * CFrame.Angles(math.rad(self.HeadTilt), 0, math.rad(self.HeadRoll)) * neck:Inverse()

	for name, entry in self.Parts do
		if table.find(Config.HeadParts, name) then
			entry.Part.CFrame = rest * headTurn * entry.Offset
		elseif name == Config.KickPart then
			local hip = CFrame.new(entry.Offset.X, entry.Offset.Y + entry.Size.Y / 2, entry.Offset.Z)
			entry.Part.CFrame = rest * hip * CFrame.Angles(math.rad(self.KickAngle), 0, 0) * hip:Inverse() * entry.Offset
		else
			entry.Part.CFrame = rest * entry.Offset
		end
	end
end

-- Runs a pose change over `seconds`, calling update(alpha) each frame.
function FirstRescueGiant:Animate(seconds: number, update: (number) -> ())
	local elapsed = 0
	while elapsed < seconds do
		elapsed += RunService.Heartbeat:Wait()
		update(math.min(elapsed / seconds, 1))
		self:Apply()
	end
end

function FirstRescueGiant:Smirk(seconds: number)
	self:Animate(seconds, function(alpha)
		local eased = math.sin(alpha * math.pi / 2)
		self.HeadTilt = Config.SmirkTilt * eased
		self.HeadRoll = Config.SmirkRoll * eased
	end)
end

-- Draws the leg back, then swings it through. onContact runs as it meets the hero.
function FirstRescueGiant:Kick(windupSeconds: number, swingSeconds: number, onContact: () -> ())
	self:Animate(windupSeconds, function(alpha)
		self.KickAngle = Config.KickWindup * math.sin(alpha * math.pi / 2)
	end)

	local contacted = false
	self:Animate(swingSeconds, function(alpha)
		self.KickAngle = Config.KickWindup + (Config.KickFollow - Config.KickWindup) * alpha * alpha
		if not contacted and self.KickAngle >= Config.KickContact then
			contacted = true
			task.spawn(onContact)
		end
	end)
end

function FirstRescueGiant:SetVisible(visible: boolean)
	for _, entry in self.Parts do
		entry.Part.Transparency = if visible then entry.Transparency else 1
	end
end

-- Each visible body part as a rectangle on the ground: X across, Along measured
-- forward from the feet (the giant's height), for its shadow.
function FirstRescueGiant:ShadowPieces(exclude: { string })
	local feet = math.huge
	for name, entry in self.Parts do
		if not table.find(exclude, name) then
			feet = math.min(feet, entry.Offset.Y - entry.Size.Y / 2)
		end
	end

	local pieces = {}
	for name, entry in self.Parts do
		if not table.find(exclude, name) then
			table.insert(pieces, {
				X = entry.Offset.X,
				Along = entry.Offset.Y - feet,
				Width = entry.Size.X,
				Length = entry.Size.Y,
			})
		end
	end
	return pieces
end

return FirstRescueGiant
