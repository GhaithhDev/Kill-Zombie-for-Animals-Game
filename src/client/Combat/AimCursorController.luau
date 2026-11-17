--[[
	AimCursorController

	While the player aims by hand, the mouse cursor turns into a crosshair:
	auto-shoot off (AutoShoot), a gun in hand that aims at clicks (its fire
	mode's AimsAtClick, so not a melee weapon) and usable (no Tool held, not
	stunned), on a keyboard and mouse, with no panel open. Anything else
	puts the normal cursor back.

	Roblox's shift lock writes its own icon on toggle and restores the one
	from before (the default), so the crosshair is put back every frame while
	aiming, and cleared only while it's still ours.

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
	local image = CombatConfig.AIM_CURSOR.IMAGE
	RunService.RenderStepped:Connect(function()
		if aimingByHand() then
			if UserInputService.MouseIcon ~= image then
				UserInputService.MouseIcon = image
			end
		elseif UserInputService.MouseIcon == image then
			UserInputService.MouseIcon = ""
		end
	end)
end

return AimCursorController
