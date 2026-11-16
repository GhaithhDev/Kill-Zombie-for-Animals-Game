--[[
	SettingsController

	The Settings frame's rows, each tied to a saved setting (SettingsClient):
	the SFX slider, hide your pets, hide others' pets and the cage drop
	cutscene. It also applies the ones that act here (the volume, the hidden
	animals) whenever they change, so the saved values take effect on join
	whether or not the frame is ever opened.

	Reads from StarterGui.Main.Frames.Settings.Content: SFX (a SettingSlider),
	and HiderPlayerPets, HideOthersPets and CageCutscene, each with
	ToggleFrame.Toggle (a raised ON/OFF button).
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local SettingsConfig = require(ReplicatedStorage.Shared.Configs.SettingsConfig)

--//Controllers
local HidePetsController = require(script.Parent.Parent.Animals.HidePetsController)
local SettingsClient = require(script.Parent.SettingsClient)
local SoundController = require(script.Parent.Parent.Sound.SoundController)

--//Modules
local SettingSlider = require(script.Parent.SettingSlider)
local ToggleButton = require(script.Parent.ToggleButton)
local UIRef = require(script.Parent.Parent.UI.UIRef)

-- Each Content row with an ON/OFF toggle, and the setting it holds.
local TOGGLE_ROWS = {
	HiderPlayerPets = "HideOwnPets",
	HideOthersPets = "HideOthersPets",
	CageCutscene = "CageCutscene",
}

-- What each setting does on this client, besides showing in the frame.
local APPLY = {
	SFXVolume = SoundController.SetVolume,
	HideOwnPets = HidePetsController.SetHideOwnPets,
	HideOthersPets = HidePetsController.SetHideOthersPets,
}

local SettingsController = {}

local function bindToggle(content: Instance, rowName: string, key: string): any
	local button = content:WaitForChild(rowName):WaitForChild("ToggleFrame"):WaitForChild("Toggle") :: TextButton
	return ToggleButton.new(button, function(enabled)
		SettingsClient.Set(key, enabled)
	end, SettingsClient.Get(key))
end

function SettingsController.Start()
	for key, apply in APPLY do
		apply(SettingsClient.Get(key))
	end

	local widgets = {}
	SettingsClient.Changed:Connect(function(key: string, value: any)
		local apply = APPLY[key]
		if apply then
			apply(value)
		end
		local widget = widgets[key]
		if widget and widget.Set then
			widget:Set(value)
		elseif widget then
			widget:SetValue(value, false)
		end
	end)

	UIRef.OnReady({ "Main", "Frames", "Settings" }, function(settingsFrame)
		local content = settingsFrame:WaitForChild("Content")
		local volume = SettingsConfig.Items.SFXVolume
		widgets.SFXVolume = SettingSlider.new(
			content:WaitForChild("SFX"),
			volume.Min :: number,
			volume.Max :: number,
			SettingsClient.Get("SFXVolume"),
			function(value)
				SettingsClient.Set("SFXVolume", value)
			end,
			true
		)
		for rowName, key in TOGGLE_ROWS do
			widgets[key] = bindToggle(content, rowName, key)
		end
	end)
end

return SettingsController
