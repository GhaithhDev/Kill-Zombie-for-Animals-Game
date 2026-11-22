--!strict
--[[
	ScreenGate

	Whether something already holds the player's screen: a panel (the HUD
	hidden), the intro, or a cutscene's camera (the cage drop, the weapon
	reveal, a boss phase). Anything that pops up on its own (the new-item
	popup, the starter pack, the notifications opt-in) waits for it to clear,
	so it never lands on top of a moment.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Packages
local ScriptedCamera = require(ReplicatedStorage.Shared.Packages.ScriptedCamera)

--//Controllers
local HideHUDController = require(script.Parent.HideHUDController)
local IntroGate = require(script.Parent.IntroGate)

-- Seconds between checks while waiting.
local POLL_INTERVAL = 0.5

local ScreenGate = {}

function ScreenGate.IsBusy(): boolean
	return HideHUDController.IsHidden() or IntroGate.IsActive() or ScriptedCamera.IsHeld()
end

-- Yields until nothing holds the screen.
function ScreenGate.WaitUntilClear()
	while ScreenGate.IsBusy() do
		task.wait(POLL_INTERVAL)
	end
end

return ScreenGate
