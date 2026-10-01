--[[
	IndexService

	Backs the AnimalIndex UI: reports which animals a player has ever
	discovered (owned at least once - see InventoryService.GrantAnimal) and
	which per-animal Cash rewards they've claimed, then validates and pays out
	a claim - one animal at a time, or every unclaimed one at once for the
	header's Claim All. IndexConfig.GetAnimalsForArea derives "what animals
	live in this biome" from AnimalsConfig, so this service never needs its
	own copy of that list.

	DiscoveredAnimals / ClaimedIndexRewards are tables, so Manager.SyncToClient
	never replicates them and the client can only pull them through GetStatus
	when the panel opens. The LeftIcons Index badge has to light up while the
	panel is closed, so this pushes a derived PlayerData.UnclaimedIndexRewards
	count (never saved - same trick as PlaytimeSessionStartedAt) on load, after
	every discovery and after every claim. Discovery goes through
	MarkDiscovered rather than a raw SetOwned so that push can't be missed.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local IndexConfig = require(ReplicatedStorage.Shared.Configs.IndexConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

--//Services
local CurrencyService = require(ServerScriptService.Server.Currency.CurrencyService)
local DataManager = require(ServerScriptService.Server.Data.Manager)

local OWNED_CATEGORY = "ClaimedIndexRewards"
local DISCOVERED_CATEGORY = "DiscoveredAnimals"
local UNCLAIMED_KEY = "UnclaimedIndexRewards"

local IndexService = {}

local function getStatus(player: Player)
	local data = DataManager.GetData(player)
	return {
		Discovered = (data and data[DISCOVERED_CATEGORY]) or {},
		Claimed = (data and data[OWNED_CATEGORY]) or {},
	}
end

-- Every discovered animal that has a reward the player hasn't taken yet.
local function getUnclaimed(player: Player): { string }
	local data = DataManager.GetData(player)
	local discovered = data and data[DISCOVERED_CATEGORY]
	if not discovered then
		return {}
	end

	local unclaimed = {}
	for animalName, isDiscovered in discovered do
		if isDiscovered and IndexConfig.GetAnimalReward(animalName) and not DataManager.Owns(player, OWNED_CATEGORY, animalName) then
			table.insert(unclaimed, animalName)
		end
	end
	return unclaimed
end

local function pushUnclaimed(player: Player)
	DataManager.SyncToClient(player, UNCLAIMED_KEY, #getUnclaimed(player))
end

-- Exported: the one way an animal gets marked discovered (InventoryService.
-- GrantAnimal, GiftingService on receiving a pet), so the badge count is
-- re-pushed whenever a new reward becomes claimable.
function IndexService.MarkDiscovered(player: Player, animalName: string)
	if DataManager.Owns(player, DISCOVERED_CATEGORY, animalName) then
		return
	end
	DataManager.SetOwned(player, DISCOVERED_CATEGORY, animalName, true)
	pushUnclaimed(player)
end

-- Both claim paths pay out through here and nothing else calls it, so the
-- toast lives here rather than being duplicated at each call site.
-- Unthrottled on purpose: claiming two animals worth the same amount back to
-- back has to show both.
local function grantRewards(player: Player, cash: number)
	CurrencyService.Add(player, cash)

	Notify.Send(player, "success", `+{NumberFormat.Format(cash)} Cash!`)
end

local function claimAnimalReward(player: Player, animalName: string): boolean
	local reward = typeof(animalName) == "string" and IndexConfig.GetAnimalReward(animalName)
	if not reward then
		return false
	end

	if DataManager.Owns(player, OWNED_CATEGORY, animalName) then
		Notify.Send(player, "error", "You've already claimed this reward!")
		return false
	end

	if not DataManager.Owns(player, DISCOVERED_CATEGORY, animalName) then
		Notify.Send(player, "error", "Discover this animal first!")
		return false
	end

	DataManager.SetOwned(player, OWNED_CATEGORY, animalName, true)
	grantRewards(player, reward.Cash)
	pushUnclaimed(player)

	return true
end

-- Sums every unclaimed reward and pays it out in one go. Each animal is marked
-- claimed before anything is granted, so a yielding grant can't be claimed
-- twice by a second press landing mid-way (same ordering PlaytimeRewardsService
-- uses).
local function claimAllAnimalRewards(player: Player): number
	local unclaimed = getUnclaimed(player)
	if #unclaimed == 0 then
		Notify.Send(player, "error", "No rewards to claim!")
		return 0
	end

	local totalCash = 0
	for _, animalName in unclaimed do
		local reward = IndexConfig.GetAnimalReward(animalName)
		DataManager.SetOwned(player, OWNED_CATEGORY, animalName, true)
		totalCash += reward.Cash
	end

	grantRewards(player, totalCash)
	pushUnclaimed(player)

	return #unclaimed
end

local function setupPlayer(player: Player)
	DataManager.YieldUntilLoadedOrReleased(player)
	if not player:IsDescendantOf(Players) then
		return
	end
	pushUnclaimed(player)
end

function IndexService.Start(Services)
	CurrencyService = Services.CurrencyService

	for _, player in Players:GetPlayers() do
		task.spawn(setupPlayer, player)
	end
	Players.PlayerAdded:Connect(function(player)
		task.spawn(setupPlayer, player)
	end)

	Net:Handle(RemoteConfig.AnimalIndex.GetStatus.Name, getStatus)
	Net:Handle(RemoteConfig.AnimalIndex.ClaimAnimalReward.Name, claimAnimalReward)
	Net:Handle(RemoteConfig.AnimalIndex.ClaimAllAnimalRewards.Name, claimAllAnimalRewards)
end

return IndexService
