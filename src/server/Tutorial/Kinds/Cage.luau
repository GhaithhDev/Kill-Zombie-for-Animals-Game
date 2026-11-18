--!strict
--[[
	Tutorial kind: Cage

	Finished when a cage's animal reaches the player (CageService.Opened: the
	picked one after its reveal, or one opened for them). Already done once the
	player has any animal, in the backpack or the base. The step's Luck is read
	by CageService through TutorialService.CageLuck.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local TutorialConfig = require(ReplicatedStorage.Shared.Configs.TutorialConfig)

--//Services
local DataManager = require(ServerScriptService.Server.Data.Manager)

local Kind = require(script.Parent.Kind)

local Cage = {}

function Cage.Validate(step: TutorialConfig.Step)
	local size = step.Luck and step.Luck.Size
	assert(size == nil or AnimalsConfig.SIZES[size], `TutorialConfig: step {step.Id} has unknown Luck.Size {tostring(size)}`)
end

function Cage.Connect(step: TutorialConfig.Step, context: Kind.Context)
	context.Services.CageService.Opened:Connect(function(player: Player)
		context.Complete(player, step.Id)
	end)
end

function Cage.IsDone(player: Player): boolean
	return next(DataManager.Get(player, "InventoryAnimals") or {}) ~= nil
		or next(DataManager.Get(player, "BaseAnimals") or {}) ~= nil
end

return Cage
