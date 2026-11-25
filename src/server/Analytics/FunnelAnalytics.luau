--[[
	FunnelAnalytics

	Logs the game's Creator Hub funnels (Analytics > Funnels), ported from Throw
	Food for Animals. Every call is pcall'd so an analytics failure can never
	break the gameplay it reports on. The onboarding funnel is one-time (no
	funnel session id), so Roblox counts each step once per user and logging a
	step again (a rejoin) is harmless.

	- Onboarding: TutorialService logs reaching the tutorial, the end of the
	  opening cutscene, then each TutorialConfig.Steps entry.
	- Per device (AnalyticsConfig): every onboarding step is logged again to
	  "Onboarding_<Device>" (Phone, Tablet, Desktop, Console, VR), so a drop at
	  a step can be split by device. These are recurring funnels with the
	  player's UserId as the funnel session id, so each player still counts once
	  per step. The device comes from the client (Analytics.Device,
	  DeviceReportController); steps logged before it arrives wait for it, and
	  go to "Onboarding_Unknown" if it never comes (REPORT_TIMEOUT, or leaving).
]]

--//Services
local AnalyticsService = game:GetService("AnalyticsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local AnalyticsConfig = require(ReplicatedStorage.Shared.Configs.AnalyticsConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

local FunnelAnalytics = {}

type PendingStep = { Step: number, Name: string }

-- Each player's device once known, and the steps waiting for it until then.
local devices: { [Player]: string } = {}
local pending: { [Player]: { PendingStep } } = {}

local function logDeviceStep(player: Player, device: string, step: number, stepName: string)
	local funnel = AnalyticsConfig.FUNNEL_PREFIX .. device
	local ok, err = pcall(
		AnalyticsService.LogFunnelStepEvent,
		AnalyticsService,
		player,
		funnel,
		tostring(player.UserId),
		step,
		stepName
	)
	if not ok then
		warn(`FunnelAnalytics: {funnel} step {step} ({stepName}) failed to log - {err}`)
	end
end

-- Settles the player's device and logs every step that was waiting for it.
local function settle(player: Player, device: string)
	if devices[player] then
		return
	end
	devices[player] = device
	player:SetAttribute(AnalyticsConfig.DEVICE_ATTRIBUTE, device)
	local waiting = pending[player]
	pending[player] = nil
	if waiting then
		for _, entry in waiting do
			logDeviceStep(player, device, entry.Step, entry.Name)
		end
	end
end

function FunnelAnalytics.LogOnboardingStep(player: Player, step: number, stepName: string)
	local ok, err = pcall(AnalyticsService.LogOnboardingFunnelStepEvent, AnalyticsService, player, step, stepName)
	if not ok then
		warn(`FunnelAnalytics: onboarding step {step} ({stepName}) failed to log - {err}`)
	end

	local device = devices[player]
	if device then
		logDeviceStep(player, device, step, stepName)
	elseif player.Parent == Players then
		local waiting = pending[player]
		if not waiting then
			waiting = {}
			pending[player] = waiting
			task.delay(AnalyticsConfig.REPORT_TIMEOUT, function()
				if pending[player] == waiting then
					settle(player, AnalyticsConfig.UNKNOWN_DEVICE)
				end
			end)
		end
		table.insert(waiting, { Step = step, Name = stepName })
	end
end

-- The device a player's client reported, or nil until it has.
function FunnelAnalytics.GetDevice(player: Player): string?
	return devices[player]
end

function FunnelAnalytics.Start()
	Net:Connect(RemoteConfig.Analytics.Device.Name, function(player: Player, device: any)
		if typeof(device) ~= "string" or not table.find(AnalyticsConfig.DEVICES, device) then
			return
		end
		settle(player, device)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		if pending[player] then
			settle(player, AnalyticsConfig.UNKNOWN_DEVICE)
		end
		devices[player] = nil
		pending[player] = nil
	end)
end

return FunnelAnalytics
