--[[
	FavoritePromptController

	Asks the player to favourite the game, at most once per session, from one of two
	moments:
	  - finishing the guided first run (PlayerData.TutorialCompleted turning
	    true during this session), and
	  - FavoritePromptConfig.SessionMinutes into a session, for a player who has
	    already finished it.

	Whichever comes first wins; the other is skipped. A request waits until the
	player is free to see it - no panel open, no intro or cutscene, nothing holding
	the camera (a cage drop, a weapon reveal) and not standing in a fight -
	rather than interrupting.

	There's no "already favourited" check: AvatarEditorService.GetFavorite needs
	its own inventory-access permission prompt first, which would be a second
	prompt to get to the first. A player who has already favourited just sees
	the prompt showing it as favourited. (Ported from Throw Food for Animals.)
]]

--//Services
local AvatarEditorService = game:GetService("AvatarEditorService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local FavoritePromptConfig = require(ReplicatedStorage.Shared.Configs.FavoritePromptConfig)

--//Packages
local ScriptedCamera = require(ReplicatedStorage.Shared.Packages.ScriptedCamera)

--//Controllers
local IntroGate = require(script.Parent.IntroGate)
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)
local PopupController = require(script.Parent.PopupController)

-- The Player attribute AreaPresence sets while the player stands in a fight.
local AREA_ATTRIBUTE = "CombatArea"

local localPlayer = Players.LocalPlayer

local FavoritePromptController = {}

--//Cache
local claimed = false -- a request has taken this session's one prompt

local function IsInFight(): boolean
	local area = localPlayer:GetAttribute(AREA_ATTRIBUTE)
	return typeof(area) == "string" and area ~= ""
end

local function IsBusy(): boolean
	return PopupController.IsAnyOpen() or IntroGate.IsActive() or ScriptedCamera.IsHeld() or IsInFight()
end

-- Shows the favourite prompt once per session, `delay` seconds from now and then
-- as soon as the player isn't busy. `reason` is only for the output log.
function FavoritePromptController.Request(reason: string, delay: number?)
	if claimed then
		return
	end
	claimed = true

	task.spawn(function()
		task.wait(delay or 0)
		while IsBusy() do
			task.wait(FavoritePromptConfig.BusyRetryInterval)
		end
		local ok, err = pcall(AvatarEditorService.PromptSetFavorite, AvatarEditorService, game.PlaceId, Enum.AvatarItemType.Asset, true)
		if not ok then
			warn(`[FavoritePrompt] prompt for "{reason}" failed: {err}`)
		end
	end)
end

function FavoritePromptController.Start()
	-- Seen false first, then true: the run was finished in this session.
	local seenUnfinished = false
	PlayerDataClient.Observe("TutorialCompleted", function(completed)
		if completed == false then
			seenUnfinished = true
		elseif completed == true and seenUnfinished then
			FavoritePromptController.Request("TutorialComplete", FavoritePromptConfig.TutorialCompleteDelay)
		end
	end)

	task.delay(FavoritePromptConfig.SessionMinutes * 60, function()
		-- Mid-tutorial it would interrupt a step; finishing the tutorial asks instead.
		if PlayerDataClient.Get("TutorialCompleted") == true then
			FavoritePromptController.Request("SessionTime")
		end
	end)
end

return FavoritePromptController
