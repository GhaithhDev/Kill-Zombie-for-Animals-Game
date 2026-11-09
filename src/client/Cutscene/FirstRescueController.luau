--[[
	FirstRescueController

	Plays The First Rescue once the intro hands over, on a tutorial session only
	(TutorialCompleted is false, so a new player). Leaving part way through plays
	it again next time; finishing or skipping it tells the server.

	The attribute goes up in Start, before the intro can end, so IntroGate keeps
	popups and attacks held back with no gap between the two.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CutsceneConfig = require(ReplicatedStorage.Shared.Configs.CutsceneConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)
local IntroGate = require(script.Parent.Parent.UI.IntroGate)
local CutsceneDirector = require(script.Parent.CutsceneDirector)
local FirstRescueScenes = require(script.Parent.FirstRescueScenes)
local FirstRescueSet = require(script.Parent.FirstRescueSet)

local LocalPlayer = Players.LocalPlayer

local FirstRescueController = {}

local function playScenes(director, set)
	local startAt = if RunService:IsStudio() then CutsceneConfig.StartAt else nil
	local started = startAt == nil
	director:FadeIn()
	for _, scene in FirstRescueScenes.Order do
		started = started or scene.Name == startAt
		if started then
			scene.Play(director, set)
		end
	end
end

local function play()
	local director = CutsceneDirector.new()
	local ok, err = xpcall(function()
		director:Prepare()
		local set = FirstRescueSet.Build(director)
		director:Run(function()
			playScenes(director, set)
		end)
	end, debug.traceback)
	if not ok then
		warn(`[Cutscene] failed, handing the game back: {err}`)
	end

	local closed, closeErr = pcall(director.Close, director)
	if not closed then
		warn(`[Cutscene] failed to close cleanly: {closeErr}`)
	end
	-- Before the attribute drops, so what IntroGate releases sees the tutorial as done.
	Net:RemoteEvent(RemoteConfig.Tutorial.CutsceneFinished.Name):FireServer()
	LocalPlayer:SetAttribute(CutsceneConfig.Attribute, false)
end

local function shouldPlay(): boolean
	if RunService:IsStudio() and CutsceneConfig.ForceInStudio then
		return true
	end
	-- == false, not `not`: nil means the save still hasn't arrived. Nothing is lost
	-- by waiting, since a new player who misses it here gets it next session.
	return PlayerDataClient.Get("TutorialCompleted") == false
end

function FirstRescueController.Start()
	local enabled = if RunService:IsStudio() then CutsceneConfig.PlayInStudio else CutsceneConfig.PlayLive
	if not enabled then
		return
	end
	LocalPlayer:SetAttribute(CutsceneConfig.Attribute, true)
	IntroGate.WhenIntroFinished(function()
		if shouldPlay() then
			task.spawn(play)
		else
			LocalPlayer:SetAttribute(CutsceneConfig.Attribute, false)
		end
	end)
end

return FirstRescueController
