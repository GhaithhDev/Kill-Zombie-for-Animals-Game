--[[
	AimCursorController

	While the player aims by hand, the mouse cursor turns into a crosshair:
	auto-shoot off (AutoShoot), a gun in hand that aims at clicks (its fire
	mode's AimsAtClick, so not a melee weapon) and usable (no Tool held, not
	knocked down), on a keyboard and mouse, with no panel open. Anything else
	puts the normal
	cursor back. Only this module sets the cursor, so it restores "" (the
	default) rather than remembering an earlier one.

	Tunables: CombatConfig.AIM_CURSOR.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

--//Configs
local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)

--//Controllers
local AutoShoot = require(script.Parent.AutoShoot)
local HideHUDController = require(script.Parent.Parent.UI.HideHUDController)
local WeaponController = require(script.Parent.WeaponController)

local AimCursorController = {}

local function onMouse(): boolean
	local inputType = UserInputService:GetLastInputType()
	return inputType == Enum.UserInputType.Keyboard or inputType.Name:find("^Mouse") ~= nil
end

local function aimingByHand(): boolean
	-- A panel open (the HUD hidden) wants the normal cursor for its buttons.
	if AutoShoot.IsOn() or not onMouse() or HideHUDController.IsHidden() then
		return false
	end
	return WeaponController.HoldsAimingGun()
end

function AimCursorController.Start()
	local showing = false
	RunService.RenderStepped:Connect(function()
		local want = aimingByHand()
		if want ~= showing then
			showing = want
			UserInputService.MouseIcon = if want then CombatConfig.AIM_CURSOR.IMAGE else ""
		end
	end)
end

return AimCursorController
