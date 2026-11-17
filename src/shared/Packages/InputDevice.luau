--[[
	InputDevice

	What the local player is playing with, for prompts and labels that name
	a key: "Keyboard" (keyboard and mouse), "Touch" or "Gamepad", by the last
	input type. Of(inputType) is nil for input that says nothing about it
	(focus, text input).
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

-- The device in use now: the last input's, else the first the platform has.
function InputDevice.Current(): Device
	return InputDevice.Of(UserInputService:GetLastInputType())
		or (if UserInputService.KeyboardEnabled then "Keyboard" elseif UserInputService.TouchEnabled then "Touch" else "Gamepad")
end

return InputDevice
