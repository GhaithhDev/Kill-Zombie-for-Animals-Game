--[[
	AutoShootButtonController

	The HUD's auto-shoot button (AutoShoot): green "[T]  Auto Shoot: ON" while
	the weapon fires by itself, red "[T]  Auto Shoot: OFF" while it waits for
	a press. Only a keyboard and mouse player can flip it, so only they see
	it; on a touch screen or a gamepad auto-shoot is always on and the button
	hides. Which device that is comes from the input they used last, and the
	button follows it as it changes. Clicking it, or the key, flips it and
	saves the pick. Its place, size and shape are Studio's.

	Reads from StarterGui.HUD: AutoShoot (a raised two-look TextButton, Main
	with ReadyColor/NotReadyColor and TextLabel, ReadyShade/NotReadyShade, and
	a UIAspectRatioConstraint). Tunables: CombatConfig.AUTO_SHOOT.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

--//Configs
local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)

--//Packages
local InputDevice = require(ReplicatedStorage.Shared.Packages.InputDevice)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Controllers
local AutoShoot = require(script.Parent.AutoShoot)
local HUDGate = require(script.Parent.Parent.UI.HUDGate)
local ToggleButton = require(script.Parent.Parent.Settings.ToggleButton)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local CONFIG = CombatConfig.AUTO_SHOOT

local AutoShootButtonController = {}

local function labelFor(on: boolean): string
	return TextTemplate.Fill(CONFIG.LABEL, {
		key = CONFIG.KEY.Name,
		state = if on then CONFIG.ON_TEXT else CONFIG.OFF_TEXT,
	})
end

function AutoShootButtonController.Start()
	UIRef.OnReady({ "HUD", "AutoShoot" }, function(resolved)
		local button = resolved :: TextButton
		local toggle = ToggleButton.new(button, AutoShoot.Set, AutoShoot.IsOn(), labelFor)

		-- Shown only where it can be flipped; redrawn with the state either way.
		local function refresh()
			HUDGate.SetVisible(button, AutoShoot.CanToggle())
			toggle:Set(AutoShoot.IsOn())
		end
		AutoShoot.Changed:Connect(refresh)
		UserInputService.LastInputTypeChanged:Connect(function(inputType)
			-- Focus and text input say nothing about the device.
			if InputDevice.Of(inputType) ~= nil then
				refresh()
			end
		end)
		-- It may have flipped between reading it above and connecting.
		refresh()

		UserInputService.InputBegan:Connect(function(input, gameProcessed)
			if not gameProcessed and input.KeyCode == CONFIG.KEY and AutoShoot.CanToggle() then
				toggle:OnToggle()
			end
		end)
	end)
end

return AutoShootButtonController
