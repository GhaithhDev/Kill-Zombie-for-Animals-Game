--!strict
--[[
	DeviceReportController

	Tells the server once a session what the player plays on (Analytics.Device,
	one of AnalyticsConfig.DEVICES), for the per-device onboarding funnels
	(FunnelAnalytics). Roblox doesn't tell the server, so the client decides:
	VR on, a TV/console interface, touch with no keyboard or mouse (a phone or
	tablet by the screen's shorter side), else a desktop or laptop.
]]

--//Services
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local VRService = game:GetService("VRService")
local Workspace = game:GetService("Workspace")

--//Configs
local AnalyticsConfig = require(ReplicatedStorage.Shared.Configs.AnalyticsConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

local DeviceReportController = {}

local function shortSide(): number
	local camera = Workspace.CurrentCamera
	-- The viewport can read 1x1 for the first frames.
	for _ = 1, 30 do
		camera = Workspace.CurrentCamera
		if camera and camera.ViewportSize.X > 1 then
			break
		end
		task.wait()
	end
	local size = camera and camera.ViewportSize or Vector2.zero
	return math.min(size.X, size.Y)
end

function DeviceReportController.Detect(): string
	if VRService.VREnabled then
		return "VR"
	elseif GuiService:IsTenFootInterface() then
		return "Console"
	elseif UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled and not UserInputService.MouseEnabled then
		return if shortSide() >= AnalyticsConfig.TABLET_MIN_SHORT_SIDE then "Tablet" else "Phone"
	end
	return "Desktop"
end

function DeviceReportController.Start()
	task.spawn(function()
		Net:RemoteEvent(RemoteConfig.Analytics.Device.Name):FireServer(DeviceReportController.Detect())
	end)
end

return DeviceReportController
