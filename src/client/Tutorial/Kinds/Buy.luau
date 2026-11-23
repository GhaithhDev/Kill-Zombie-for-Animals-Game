--!strict
--[[
	Tutorial kind: Buy (client)

	With the step's Frame (the weapon shop) closed, its HUD icon is spotlit (the
	frame's ToggleButton ObjectValue); open, the step's weapon's Buy button is.
	Opening the shop scrolls to the next weapon to buy, which is this one. The
	banner's icon is that weapon's shop artwork.

	Reads from Studio: Main.Frames.<step.Frame> and its ToggleButton ObjectValue.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local TutorialConfig = require(ReplicatedStorage.Shared.Configs.TutorialConfig)

--//Controllers
local UIRef = require(script.Parent.Parent.Parent.UI.UIRef)
local WeaponShopController = require(script.Parent.Parent.Parent.Combat.WeaponShopController)

local Kind = require(script.Parent.Kind)

local Buy = {}

local function frameOf(step: TutorialConfig.Step): Frame?
	local frames = UIRef.Main():FindFirstChild("Frames")
	local frame = frames and step.Frame and frames:FindFirstChild(step.Frame)
	return if frame and frame:IsA("Frame") then frame else nil
end

local function toggleOf(frame: Frame): GuiObject?
	local value = frame:FindFirstChild("ToggleButton")
	local button = if value and value:IsA("ObjectValue") then value.Value else nil
	return if button and button:IsA("GuiObject") then button else nil
end

function Buy.Guide(step: TutorialConfig.Step, device: string): Kind.Guide
	local frame = frameOf(step)
	local hint = TutorialConfig.HintFor(step.Hints, device)
	local icon = WeaponShopController.ArtworkOf(step.Weapon :: string)
	if not frame then
		return { Hint = hint, Icon = icon }
	end
	if frame.Visible then
		return { Hint = hint, Icon = icon, Button = WeaponShopController.GetBuyButton(step.Weapon :: string) }
	end
	return { Hint = hint, Icon = icon, Button = toggleOf(frame) }
end

return Buy
