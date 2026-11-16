--[[
	AutoShoot

	Whether the local player's weapon fires by itself at the nearest enemy
	(WeaponController asks IsOn every frame). It's the saved AutoShoot setting
	(SettingsClient) once the player has picked one with the HUD button; until
	then it follows the input they last used: on for touch and gamepads, where
	aiming by hand is awkward, off for keyboard and mouse. Changed fires (on)
	whenever it flips, for the button.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

--//Packages
local Signal = require(ReplicatedStorage.Shared.Packages.Signal)

--//Controllers
local SettingsClient = require(script.Parent.Parent.Settings.SettingsClient)

local SETTING = "AutoShoot"

local AutoShoot = {}

-- Fires (on).
AutoShoot.Changed = Signal.new()

local current = false

local function isAutoInput(inputType: Enum.UserInputType): boolean?
	if inputType == Enum.UserInputType.Touch or inputType.Name:find("^Gamepad") then
		return true
	elseif inputType == Enum.UserInputType.Keyboard or inputType.Name:find("^Mouse") then
		return false
	end
	return nil -- focus, text input...: says nothing about the device
end

-- On for a touch screen or a gamepad, by what the player used last (or, before
-- any input, what the device has).
local function deviceDefault(): boolean
	local fromInput = isAutoInput(UserInputService:GetLastInputType())
	if fromInput ~= nil then
		return fromInput
	end
	return not UserInputService.KeyboardEnabled and (UserInputService.TouchEnabled or UserInputService.GamepadEnabled)
end

local function refresh()
	local on = if SettingsClient.IsChosen(SETTING) then SettingsClient.Get(SETTING) == true else deviceDefault()
	if on ~= current then
		current = on
		AutoShoot.Changed:Fire(on)
	end
end

function AutoShoot.IsOn(): boolean
	return current
end

-- The player's pick, saved from now on.
function AutoShoot.Set(on: boolean)
	SettingsClient.Set(SETTING, on)
end

function AutoShoot.Start()
	refresh()
	SettingsClient.Changed:Connect(function(key: string)
		if key == SETTING then
			refresh()
		end
	end)
	UserInputService.LastInputTypeChanged:Connect(function(inputType)
		if not SettingsClient.IsChosen(SETTING) and isAutoInput(inputType) ~= nil then
			refresh()
		end
	end)
end

return AutoShoot
