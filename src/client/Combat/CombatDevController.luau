--[[
	CombatDevController

	Studio-only test keys for combat. The server ignores these remotes outside
	Studio too.
	  Z  spawn a group of test enemies around the player
	  Q  cycle the equipped weapon
	  B  spawn the world boss now, skipping the schedule and countdown
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

--//Configs
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

local CombatDevController = {}

local KEYS = {
	[Enum.KeyCode.Z] = RemoteConfig.Combat.SpawnTestEnemies.Name,
	[Enum.KeyCode.Q] = RemoteConfig.Combat.CycleWeapon.Name,
	[Enum.KeyCode.B] = RemoteConfig.WorldBoss.SpawnNow.Name,
}

function CombatDevController.Start()
	if not RunService:IsStudio() then
		return
	end

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		local remoteName = not gameProcessed and KEYS[input.KeyCode]
		if remoteName then
			Net:RemoteEvent(remoteName):FireServer()
		end
	end)
end

return CombatDevController
