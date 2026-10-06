--[[
	SoundController

	Single entry point for every non-positional local sound (UI/feedback cues).
	Each call clones sourceSound into SoundService so overlapping triggers layer
	instead of retriggering one shared instance, and the clone's Volume is scaled
	by the multiplier that the Settings SFX slider drives through SetVolume.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local Net = require(ReplicatedStorage.Shared.Packages.Net)

local SoundController = {}

local volumeMultiplier = 1

function SoundController.SetVolume(multiplier: number)
	volumeMultiplier = math.clamp(multiplier, 0, 2)
end

function SoundController.GetVolume(): number
	return volumeMultiplier
end

-- A sound under SoundService.SFX by name or "Folder/Name" path, or a table
-- that also starts it StartAt seconds in.
export type SoundSpec = string | { Path: string, StartAt: number? }

local warnedMissing: { [string]: true } = {}

local function findSound(path: string): Sound?
	local found: Instance? = SoundService:FindFirstChild("SFX")
	for _, part in string.split(path, "/") do
		found = found and found:FindFirstChild(part)
	end
	if found and found:IsA("Sound") then
		return found
	end
	if not warnedMissing[path] then
		warnedMissing[path] = true
		warn(`SoundController: no sound "{path}" under SoundService.SFX`)
	end
	return nil
end

-- Plays a Sound, or a SoundSpec looked up under SoundService.SFX. Returns the
-- playing clone (nil when there was nothing to play) for callers that want to
-- watch or stop it.
function SoundController.PlayLocalSound(source: Sound | SoundSpec | nil): Sound?
	local sourceSound: Sound?, startAt: number? = nil, nil
	if type(source) == "string" then
		sourceSound = findSound(source)
	elseif type(source) == "table" then
		sourceSound, startAt = findSound(source.Path), source.StartAt
	else
		sourceSound = source
	end
	if not sourceSound then
		return nil
	end

	local sound = sourceSound:Clone()
	sound.Volume = sound.Volume * volumeMultiplier
	sound.Parent = SoundService
	sound:Play()
	if startAt then
		sound.TimePosition = startAt
	end

	sound.Ended:Once(function()
		sound:Destroy()
	end)
	return sound
end

-- Lets the server cue a UI/feedback sound for one player by SFX name or path.
function SoundController.Start()
	Net:Connect(RemoteConfig.Sounds.PlayLocalSound.Name, function(sfxName: string)
		SoundController.PlayLocalSound(sfxName)
	end)
end

return SoundController
