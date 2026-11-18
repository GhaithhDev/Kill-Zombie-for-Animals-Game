--[[
	SlashAssets

	Copies the slash effect templates from
	ReplicatedStorage.Shared.Assets.Effects.Slash (Studio; SlashConfig's header
	lists them): beams, particle emitters and the invisible Holder part their
	attachments hang on. Holders go in the props folder, out of every world
	raycast.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Modules
local WorldFilter = require(script.Parent.Parent.Parent.WorldFilter)

local SlashAssets = {}

local TEMPLATES = { "Holder", "GlowBeam", "CoreBeam", "StreakGlow", "StreakCore", "ImageQuad", "Sparks", "Flare", "Burst" }

local folder: Instance? = nil
local warned = false

local function templates(): Instance?
	if folder and folder.Parent then
		return folder
	end
	local effects = ReplicatedStorage.Shared.Assets:FindFirstChild("Effects")
	folder = effects and effects:FindFirstChild("Slash")
	return folder
end

-- A copy of template `name` (unparented), or nil (warning once) when it's missing.
function SlashAssets.Clone(name: string): Instance?
	local source = templates()
	local template = source and source:FindFirstChild(name)
	if not template then
		if not warned then
			warned = true
			warn(`SlashAssets: Shared.Assets.Effects.Slash.{name} is missing; slash effects are off`)
		end
		return nil
	end
	return template:Clone()
end

-- A copy of the Holder part, placed at `cframe` in the props folder.
function SlashAssets.Holder(cframe: CFrame): BasePart?
	local holder = SlashAssets.Clone("Holder") :: BasePart?
	if holder then
		holder.CFrame = cframe
		holder.Parent = WorldFilter.PropsFolder()
	end
	return holder
end

-- Whether every template exists (checked by the Slash component as it attaches).
function SlashAssets.Check(): boolean
	local source = templates()
	if not source then
		return false
	end
	for _, name in TEMPLATES do
		if not source:FindFirstChild(name) then
			return false
		end
	end
	return true
end

return SlashAssets
