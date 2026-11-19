--[[
	FuseService

	Backend for the fuse station. Three backpack animals of the same species
	and the same size are used up for one of that species a size bigger
	(AnimalsConfig.SIZE_ORDER: Small -> Normal -> Big -> Huge). The biggest
	size can't be fused. There's no roll: what you put in decides what comes out.

	The new animal is saved at once (InventoryService.GrantAnimalAfter), so
	leaving during the reveal can't lose it, and its Tool lands in the backpack
	as the reveal ends. The player has to be at the station
	(Workspace.Functional.OpenFrames.Fuse, Studio).

	(Ported from Throw Food for Animals, whose fuse averages weights instead.)
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local FuseConfig = require(ReplicatedStorage.Shared.Configs.FuseConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Modules
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Services
local DataManager = require(ServerScriptService.Server.Data.Manager)
local InventoryService = require(ServerScriptService.Server.Inventory.InventoryService)

local TEXT = FuseConfig.TEXT

local FuseService = {}

export type FuseResult = { AnimalName: string, Size: string }

-- [player] = os.clock() of their last accepted fuse.
local lastFuseAt: { [Player]: number } = {}

local function IsAtFuseStation(player: Player): boolean
	local character = player.Character
	local functional = Workspace:FindFirstChild("Functional")
	local openFrames = functional and functional:FindFirstChild("OpenFrames")
	local zone = openFrames and openFrames:FindFirstChild(FuseConfig.STATION_NAME)
	if not (character and zone and zone:IsA("BasePart")) then
		return false
	end

	local reach = zone.Size.Magnitude / 2 + FuseConfig.STATION_SLACK
	return (character:GetPivot().Position - zone.Position).Magnitude <= reach
end

-- The species and size every one of `animalIds` shares, or nil (with a toast
-- for anything the player can fix) when they can't be fused together.
local function SharedAnimal(player: Player, inventoryAnimals: any, animalIds: { any }): (string?, string?)
	local animalName: string?, size: string? = nil, nil
	local seen = {}
	for _, animalId in animalIds do
		if typeof(animalId) ~= "string" or seen[animalId] then
			return nil, nil
		end
		seen[animalId] = true

		local entry = inventoryAnimals[animalId]
		if not entry then
			Notify.Send(player, "error", TEXT.GONE)
			return nil, nil
		end
		if animalName and (entry.AnimalName ~= animalName or entry.Size ~= size) then
			Notify.Send(player, "error", TEXT.NOT_SAME)
			return nil, nil
		end
		animalName, size = entry.AnimalName, entry.Size
	end
	return animalName, size
end

-- Every check runs before anything is removed, and nothing between the checks
-- and the grant yields, so a refused fuse never costs the player an animal.
local function OnFusePets(player: Player, animalIds: any): FuseResult?
	if typeof(animalIds) ~= "table" or #animalIds ~= FuseConfig.PETS_REQUIRED then
		return nil
	end
	local now = os.clock()
	if now - (lastFuseAt[player] or -math.huge) < FuseConfig.COOLDOWN then
		return nil
	end

	if not IsAtFuseStation(player) then
		Notify.Send(player, "error", TEXT.TOO_FAR)
		return nil
	end

	local inventoryAnimals = DataManager.Get(player, "InventoryAnimals")
	if not inventoryAnimals then
		return nil
	end

	local animalName, size = SharedAnimal(player, inventoryAnimals, animalIds)
	if not (animalName and size and AnimalsConfig.Pets[animalName]) then
		return nil
	end
	local nextSize = AnimalsConfig.NextSize(size)
	if not nextSize then
		Notify.Send(player, "error", TEXT.MAX_SIZE)
		return nil
	end

	lastFuseAt[player] = now
	for _, animalId in animalIds do
		InventoryService.RemoveAnimal(player, animalId)
	end
	InventoryService.GrantAnimalAfter(player, animalName, nextSize, FuseConfig.REVEAL_DURATION + FuseConfig.REVEAL_GRANT_LAG)

	return { AnimalName = animalName, Size = nextSize }
end

function FuseService.Start()
	Net:Handle(RemoteConfig.Fuse.FusePets.Name, OnFusePets)
	Players.PlayerRemoving:Connect(function(player)
		lastFuseAt[player] = nil
	end)
end

return FuseService
