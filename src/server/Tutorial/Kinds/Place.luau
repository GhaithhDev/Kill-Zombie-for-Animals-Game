--!strict
--[[
	Tutorial kind: Place

	Finished when the player puts an animal in their base, by clicking with its
	Tool or from the Pets panel (AnimalsService.Placed). Already done with any
	animal in the base, or with none left to place, so it can't stall: an
	animal leaving the backpack another way (sold, gifted:
	InventoryService.AnimalRemoved) rechecks it.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local TutorialConfig = require(ReplicatedStorage.Shared.Configs.TutorialConfig)

--//Services
local DataManager = require(ServerScriptService.Server.Data.Manager)

local Kind = require(script.Parent.Kind)

local Place = {}

function Place.Connect(step: TutorialConfig.Step, context: Kind.Context)
	context.Services.AnimalsService.Placed:Connect(function(player: Player)
		context.Complete(player, step.Id)
	end)
	context.Services.InventoryService.AnimalRemoved:Connect(context.Recheck)
end

function Place.IsDone(player: Player): boolean
	return next(DataManager.Get(player, "BaseAnimals") or {}) ~= nil
		or next(DataManager.Get(player, "InventoryAnimals") or {}) == nil
end

return Place
