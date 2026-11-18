--[[
	InputDevice

	What the local player is playing with, for prompts and labels that name
	a key: "Keyboard" (keyboard and mouse), "Touch" or "Gamepad", by the last
	input type. Of(inputType) is nil for input that says nothing about it
	(focus, text input). Current remembers the last device an input named, so
	a focus change (alt-tabbing back) doesn't turn a gamepad player on PC into
	"Keyboard".
]]

--!strict

local UserInputService = game:GetService("UserInputService")

export type Device = "Keyboard" | "Touch" | "Gamepad"

local InputDevice = {}

function InputDevice.Of(inputType: Enum.UserInputType): Device?
	if inputType == Enum.UserInputType.Touch then
		return "Touch"
	elseif inputType.Name:find("^Gamepad") then
		return "Gamepad"
	elseif inputType == Enum.UserInputType.Keyboard or inputType.Name:find("^Mouse") then
		return "Keyboard"
	end
	return nil
end

-- The last device an input named; nil until one has.
local lastKnown: Device? = nil

-- The device in use now: the last input's, else the last one known, else the
-- first the platform has.
function InputDevice.Current(): Device
	local device = InputDevice.Of(UserInputService:GetLastInputType()) or lastKnown
	if device then
		lastKnown = device
		return device
	end
	return if UserInputService.KeyboardEnabled then "Keyboard" elseif UserInputService.TouchEnabled then "Touch" else "Gamepad"
end

return InputDevice
