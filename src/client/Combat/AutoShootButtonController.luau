--[[
	AutoShootButtonController

	The HUD's auto-shoot button (AutoShoot): green "Auto Shoot: ON" while the
	weapon fires by itself, red "Auto Shoot: OFF" while it waits for a press.
	A keyboard and mouse player sees the key in front ("[T]  Auto Shoot: ON"),
	since only they can press it; it's wider then. Clicking it, or the key,
	flips it and saves the pick.

	On a keyboard or gamepad it stays where it was placed in Studio, at the
	right of the screen. On a touch screen it moves over the Attack button
	(ContextActionService's, CombatConfig.ATTACK_ACTION), sized from it, and
	follows it if the screen resizes. Which one the player is on comes from
	the input they used last, and the button follows it as it changes.

	Reads from StarterGui.HUD: AutoShoot (a raised two-look TextButton, Main
	with ReadyColor/NotReadyColor and TextLabel, ReadyShade/NotReadyShade, and
	a UIAspectRatioConstraint). Tunables: CombatConfig.AUTO_SHOOT.
]]

--//Services
local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

--//Configs
local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)

--//Packages
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

--//Controllers
local AutoShoot = require(script.Parent.AutoShoot)
local ToggleButton = require(script.Parent.Parent.Settings.ToggleButton)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local CONFIG = CombatConfig.AUTO_SHOOT

type Device = "Keyboard" | "Touch" | "Gamepad"

local AutoShootButtonController = {}

-- What the player is using, by an input type; nil for one that says nothing
-- about it (focus, text input).
local function deviceOf(inputType: Enum.UserInputType): Device?
	if inputType == Enum.UserInputType.Touch then
		return "Touch"
	elseif inputType.Name:find("^Gamepad") then
		return "Gamepad"
	elseif inputType == Enum.UserInputType.Keyboard or inputType.Name:find("^Mouse") then
		return "Keyboard"
	end
	return nil
end

local function currentDevice(): Device
	return deviceOf(UserInputService:GetLastInputType())
		or (if UserInputService.KeyboardEnabled then "Keyboard" elseif UserInputService.TouchEnabled then "Touch" else "Gamepad")
end

local function labelFor(device: Device): (boolean) -> string
	return function(on: boolean): string
		return TextTemplate.Fill(if device == "Keyboard" then CONFIG.KEY_LABEL else CONFIG.LABEL, {
			key = CONFIG.KEY.Name,
			state = if on then CONFIG.ON_TEXT else CONFIG.OFF_TEXT,
		})
	end
end

-- Keeps the button's place, size and text in line with the device: Studio's
-- spot on a keyboard or gamepad, over the Attack button on a touch screen.
local function followDevice(button: TextButton, toggle: any)
	local studio = { Position = button.Position, Size = button.Size, AnchorPoint = button.AnchorPoint }
	local aspect = button:FindFirstChildOfClass("UIAspectRatioConstraint")
	local follow = Trove.new()
	local device: Device? = nil

	local function overAttack(attack: GuiObject)
		-- Into the HUD's own space (the button sits right in it). AbsolutePositions
		-- share one space, so this holds whatever either ScreenGui's insets are.
		local hud = button:FindFirstAncestorOfClass("ScreenGui") :: ScreenGui
		local origin = attack.AbsolutePosition - hud.AbsolutePosition
		local width = attack.AbsoluteSize.X * CONFIG.TOUCH_WIDTH
		button.AnchorPoint = Vector2.new(0.5, 1)
		button.Size = UDim2.fromOffset(width, width / CONFIG.ASPECT)
		button.Position = UDim2.fromOffset(origin.X + attack.AbsoluteSize.X / 2, origin.Y - CONFIG.TOUCH_GAP)
	end

	local function place()
		follow:Clean()
		device = currentDevice()
		toggle.labelFor = labelFor(device :: Device)
		toggle:Set(AutoShoot.IsOn())
		if aspect then
			aspect.AspectRatio = if device == "Keyboard" then CONFIG.KEY_ASPECT else CONFIG.ASPECT
		end
		local attack = device == "Touch" and ContextActionService:GetButton(CombatConfig.ATTACK_ACTION)
		if not attack then
			button.Position, button.Size, button.AnchorPoint = studio.Position, studio.Size, studio.AnchorPoint
			if device == "Touch" then
				-- The Attack button is made when the weapon binds its input; look again.
				follow:Add(task.delay(CONFIG.TOUCH_RETRY, place))
			end
			return
		end
		local function update()
			overAttack(attack)
		end
		update()
		follow:Connect(attack:GetPropertyChangedSignal("AbsolutePosition"), update)
		follow:Connect(attack:GetPropertyChangedSignal("AbsoluteSize"), update)
	end

	place()
	UserInputService.LastInputTypeChanged:Connect(function(inputType)
		local newDevice = deviceOf(inputType)
		if newDevice and newDevice ~= device then
			place()
		end
	end)
end

function AutoShootButtonController.Start()
	UIRef.OnReady({ "HUD", "AutoShoot" }, function(resolved)
		local button = resolved :: TextButton
		local toggle = ToggleButton.new(button, AutoShoot.Set, AutoShoot.IsOn(), labelFor(currentDevice()))
		AutoShoot.Changed:Connect(function(on: boolean)
			toggle:Set(on)
		end)
		-- It may have flipped between reading it above and connecting.
		toggle:Set(AutoShoot.IsOn())

		UserInputService.InputBegan:Connect(function(input, gameProcessed)
			if not gameProcessed and input.KeyCode == CONFIG.KEY then
				toggle:OnToggle()
			end
		end)

		followDevice(button, toggle)
	end)
end

return AutoShootButtonController
