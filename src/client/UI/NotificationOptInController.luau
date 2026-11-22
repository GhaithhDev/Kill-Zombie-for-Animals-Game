--!strict
--[[
	NotificationOptInController

	Asks the player to turn on this game's Experience Notifications, with
	Roblox's own standard prompt (ExperienceNotificationService), the moment
	they finish the guided first run: right after its confetti, their first
	big win, when they're most likely to say yes. Roblox shows it only to
	players aged 13+ who haven't turned them on, at most once every 30 days,
	so a player who joined already past the tutorial is never asked here.

	Saying yes is what lets DailyReminderService's daily-reward reminder reach
	them. Nothing in the game depends on the answer.

	Tunables: NotificationsConfig.
]]

--//Services
local ExperienceNotificationService = game:GetService("ExperienceNotificationService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local NotificationsConfig = require(ReplicatedStorage.Shared.Configs.NotificationsConfig)

--//Controllers
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)
local ScreenGate = require(script.Parent.ScreenGate)

local NotificationOptInController = {}

local asked = false

local function prompt()
	if asked then
		return
	end
	asked = true
	task.delay(NotificationsConfig.OPT_IN_DELAY, function()
		-- Not over the boss's cage drop or its reveal.
		ScreenGate.WaitUntilClear()
		local ok, canPrompt = pcall(ExperienceNotificationService.CanPromptOptInAsync, ExperienceNotificationService)
		if ok and canPrompt then
			pcall(ExperienceNotificationService.PromptOptIn, ExperienceNotificationService)
		end
	end)
end

function NotificationOptInController.Start()
	task.spawn(function()
		-- Only a tutorial finished in this session asks: false first, then true.
		local seenUnfinished = false
		PlayerDataClient.Observe("TutorialCompleted", function(completed)
			if completed == false then
				seenUnfinished = true
			elseif completed == true and seenUnfinished then
				prompt()
			end
		end)
	end)
end

return NotificationOptInController
