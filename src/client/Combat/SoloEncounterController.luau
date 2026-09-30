--[[
	SoloEncounterController

	Follows the server's solo encounters for the local player: the first enemy
	batch of a new encounter id builds a SoloContext and makes it the active
	combat context, later batches add to it, and EncounterEnded tears it down.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Combat
local ContextRouter = require(ReplicatedStorage.Shared.Combat.ContextRouter)
local SoloContext = require(ReplicatedStorage.Shared.Combat.SoloContext)

local SoloEncounterController = {}

local current = nil -- SoloContext

local function endCurrent()
	if not current then
		return
	end
	if ContextRouter.Get() == current then
		ContextRouter.Set(nil)
	end
	current:Destroy()
	current = nil
end

function SoloEncounterController.Start()
	Net:Connect(RemoteConfig.Combat.EnemiesSpawned.Name, function(encounterId: number, enemies)
		if not current or current.Id ~= encounterId then
			endCurrent()
			current = SoloContext.new(encounterId)
			ContextRouter.Set(current)
		end
		current:AddEnemies(enemies)
	end)

	Net:Connect(RemoteConfig.Combat.EncounterEnded.Name, function(encounterId: number)
		if current and current.Id == encounterId then
			endCurrent()
		end
	end)

	Net:Connect(RemoteConfig.Combat.EnemyResync.Name, function(encounterId: number, enemyId: number, health: number)
		if current and current.Id == encounterId then
			current:Resync(enemyId, health)
		end
	end)
end

return SoloEncounterController
