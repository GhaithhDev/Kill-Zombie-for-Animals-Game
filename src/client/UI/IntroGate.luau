--[[
	IntroGate

	Whether the loading screen / logo intro is still up (see src/first). Anything
	that would pop up, play or attack on join checks this, so it waits for the
	player to press start instead of happening behind the screen.
]]

local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")

-- The bootstrap has already waited for this. No intro means nothing to hold back.
local intro = ReplicatedFirst:FindFirstChild("Intro")
local introConfig = intro and intro:FindFirstChild("IntroConfig")

local LocalPlayer = Players.LocalPlayer
local FINISHED_ATTRIBUTE = introConfig and require(introConfig).Attributes.Finished

local IntroGate = {}

function IntroGate.IsActive(): boolean
	return FINISHED_ATTRIBUTE ~= nil and LocalPlayer:GetAttribute(FINISHED_ATTRIBUTE) == false
end

-- Runs the callback once the intro is over, or right away if it already is.
function IntroGate.WhenFinished(callback: () -> ())
	if not IntroGate.IsActive() then
		task.spawn(callback)
		return
	end
	local connection
	connection = LocalPlayer:GetAttributeChangedSignal(FINISHED_ATTRIBUTE):Connect(function()
		if not IntroGate.IsActive() then
			connection:Disconnect()
			callback()
		end
	end)
end

return IntroGate
