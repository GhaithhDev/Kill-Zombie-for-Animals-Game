--[[
	IntroGate

	Whether the player is still in the opening: the loading screen and logo (see
	src/first), then the first-join cutscene. Anything that would pop up, play or
	attack on join checks this, so it waits until the player can actually see the
	game instead of happening behind the screen.
]]

local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CutsceneConfig = require(ReplicatedStorage.Shared.Configs.CutsceneConfig)

-- The bootstrap has already waited for this. No intro means nothing to hold back.
local intro = ReplicatedFirst:FindFirstChild("Intro")
local introConfig = intro and intro:FindFirstChild("IntroConfig")

local LocalPlayer = Players.LocalPlayer
local FINISHED_ATTRIBUTE = introConfig and require(introConfig).Attributes.Finished
local CUTSCENE_ATTRIBUTE = CutsceneConfig.Attribute

local IntroGate = {}

local function introActive(): boolean
	return FINISHED_ATTRIBUTE ~= nil and LocalPlayer:GetAttribute(FINISHED_ATTRIBUTE) == false
end

local function cutsceneActive(): boolean
	return LocalPlayer:GetAttribute(CUTSCENE_ATTRIBUTE) == true
end

function IntroGate.IsActive(): boolean
	return introActive() or cutsceneActive()
end

-- Runs the callback once the loading screen and logo are gone.
function IntroGate.WhenIntroFinished(callback: () -> ())
	if not introActive() then
		task.spawn(callback)
		return
	end
	local connection
	connection = LocalPlayer:GetAttributeChangedSignal(FINISHED_ATTRIBUTE):Connect(function()
		if not introActive() then
			connection:Disconnect()
			callback()
		end
	end)
end

-- Runs the callback once the whole opening is over, or right away if it is.
function IntroGate.WhenFinished(callback: () -> ())
	IntroGate.WhenIntroFinished(function()
		if not cutsceneActive() then
			callback()
			return
		end
		local connection
		connection = LocalPlayer:GetAttributeChangedSignal(CUTSCENE_ATTRIBUTE):Connect(function()
			if not cutsceneActive() then
				connection:Disconnect()
				callback()
			end
		end)
	end)
end

return IntroGate
