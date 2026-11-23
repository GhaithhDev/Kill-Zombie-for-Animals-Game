--[[
	AutoShoot

	Whether the local player's weapon fires by itself at the nearest enemy
	(WeaponController asks IsOn every frame). On a touch screen or a gamepad
	it's always on: aiming by hand there is awkward, so those players can't
	turn it off (the HUD button hides for them). On a keyboard and mouse it's
	the saved AutoShoot setting (SettingsClient), on until the player turns it
	off with the HUD button or its key. Which device that is comes from the
	input they used last (InputDevice), and it follows as that changes.
	Changed fires (on) whenever it flips. CanToggle says whether the player
	may flip it now, for the button.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

--//Packages
local InputDevice = require(ReplicatedStorage.Shared.Packages.InputDevice)
local Signal = require(ReplicatedStorage.Shared.Packages.Signal)

--//Controllers
local SettingsClient = require(script.Parent.Parent.Settings.SettingsClient)

local SETTING = "AutoShoot"

local AutoShoot = {}

-- Fires (on).
AutoShoot.Changed = Signal.new()

local current = false

-- Only a keyboard and mouse player picks; everyone else always auto-shoots.
function AutoShoot.CanToggle(): boolean
	return InputDevice.Current() == "Keyboard"
end

local function refresh()
	local on = not AutoShoot.CanToggle() or SettingsClient.Get(SETTING) ~= false
	if on ~= current then
		current = on
		AutoShoot.Changed:Fire(on)
	end
end

function AutoShoot.IsOn(): boolean
	return current
end

-- The keyboard and mouse player's pick, saved from now on. Ignored on other
-- devices, where it's always on.
function AutoShoot.Set(on: boolean)
	if AutoShoot.CanToggle() then
		SettingsClient.Set(SETTING, on)
	end
end

function AutoShoot.Start()
	refresh()
	SettingsClient.Changed:Connect(function(key: string)
		if key == SETTING then
			refresh()
		end
	end)
	UserInputService.LastInputTypeChanged:Connect(function(inputType)
		if InputDevice.Of(inputType) ~= nil then
			refresh()
		end
	end)
end

return AutoShoot
