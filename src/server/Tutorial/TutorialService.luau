--[[
	TutorialService

	Owns TutorialCompleted, which makes a player's session a tutorial session while
	it's false. There is no tutorial yet, so the opening cutscene ending completes
	it (CutsceneConfig.FinishesTutorial). A tutorial should turn that off and set
	TutorialCompleted itself when it ends.

	A client firing this early only skips its own cutscene and tutorial.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local CutsceneConfig = require(ReplicatedStorage.Shared.Configs.CutsceneConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local DataManager = require(ServerScriptService.Server.Data.Manager)

local TutorialService = {}

function TutorialService.Start()
	Net:Connect(RemoteConfig.Tutorial.CutsceneFinished.Name, function(player: Player)
		if CutsceneConfig.FinishesTutorial then
			DataManager.Set(player, "TutorialCompleted", true)
		end
	end)
end

return TutorialService
