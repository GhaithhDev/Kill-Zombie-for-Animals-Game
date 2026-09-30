--[[
	CombatDevController

	Studio-only test keys for combat. The server ignores both remotes outside
	Studio too.
	  Z  spawn a group of test enemies around the player
	  Q  cycle the equipped weapon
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

function CombatDevController.Start()
	if not RunService:IsStudio() then
		return
	end

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then
			return
		end
		if input.KeyCode == Enum.KeyCode.Z then
			Net:RemoteEvent(RemoteConfig.Combat.SpawnTestEnemies.Name):FireServer()
		elseif input.KeyCode == Enum.KeyCode.Q then
			Net:RemoteEvent(RemoteConfig.Combat.CycleWeapon.Name):FireServer()
		end
	end)
end

return CombatDevController
