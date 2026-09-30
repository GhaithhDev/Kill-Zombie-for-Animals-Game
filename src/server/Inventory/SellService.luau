--[[
	SellService

	Backend for the sell booth. Owns both sell remotes SellAnimalsController
	fires: SellHoldingTool (the equipped egg or pet) and SellAll (every egg and
	pet in the backpack inventory). Neither takes arguments - what's held comes
	from EquipService, what's in the inventory comes off the profile.

	Placed BaseAnimals are out of scope: the booth says "in Inventory", and
	dumping a player's income base behind one button press would be a surprise.
]]

--//Services
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local SellConfig = require(ReplicatedStorage.Shared.Configs.SellConfig)
local Tags = require(ReplicatedStorage.Shared.Configs.Tags)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

--//Modules
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Services
local AnimalsService = require(ServerScriptService.Server.NPCs.AnimalsService)
local CurrencyService = require(ServerScriptService.Server.Currency.CurrencyService)
local DataManager = require(ServerScriptService.Server.Data.Manager)
local EquipService = require(ServerScriptService.Server.Inventory.EquipService)
local InventoryService = require(ServerScriptService.Server.Inventory.InventoryService)

local SellService = {}

-- Uses the raw species rate rather than AnimalsService.GetAnimalMoneyPerSecond:
-- that applies Money2x, which is confined to passive income, and this pays
-- through CurrencyService.Add.
function SellService.GetAnimalValue(animalName: string, scale: number): number
	local petConfig = AnimalsConfig.Pets[animalName]
	if not petConfig then
		return 0
	end

	return petConfig.MoneyPerSecond
		* AnimalsService.GetSizeMoneyMultiplier(animalName, scale)
		* SellConfig.PET_SECONDS_OF_INCOME
end

-- EggScale is the same roll GetSizeMoneyMultiplier recovers out of a hatched
-- animal's Scale, so it stands in for the size multiplier directly here.
function SellService.GetEggValue(eggName: string, eggScale: number): number
	local animalName = AnimalsConfig.PetForEgg[eggName]
	local petConfig = animalName and AnimalsConfig.Pets[animalName]
	if not petConfig then
		return 0
	end

	return petConfig.MoneyPerSecond
		* eggScale
		* SellConfig.PET_SECONDS_OF_INCOME
		* SellConfig.EGG_FRACTION_OF_PET
end

-- Under Server Authority a fired remote proves nothing about where the player
-- is standing, so the booth's own hitboxes are re-checked here.
local function IsNearSellBooth(player: Player): boolean
	local character = player.Character
	if not character then
		return false
	end

	local position = character:GetPivot().Position
	for _, hitbox in CollectionService:GetTagged(Tags.SellAnimalsHitbox) do
		if not hitbox:IsA("BasePart") then
			continue
		end
		if (hitbox.Position - position).Magnitude <= SellConfig.MAX_SELL_DISTANCE then
			return true
		end
	end

	return false
end

local function OnSellHoldingTool(player: Player)
	if not IsNearSellBooth(player) then
		Notify.Send(player, "error", "Get closer to the sell booth!")
		return
	end

	local tool = EquipService.GetEquippedTool(player)
	local eggId = tool and tool:GetAttribute("EggId")
	local animalId = tool and tool:GetAttribute("AnimalId")

	-- Neither id means it isn't inventory stock - an equipped bat, or nothing.
	if not eggId and not animalId then
		Notify.Send(player, "error", "You're not holding anything to sell!")
		return
	end

	local value: number
	local itemName: string
	if eggId then
		-- RemoveEgg drops the profile entry, destroys the Tool, and hands back
		-- what it took. A nil return is a stale Tool - bail without paying.
		local removed = InventoryService.RemoveEgg(player, eggId)
		if not removed then
			return
		end
		value = SellService.GetEggValue(removed.EggName, removed.EggScale)
		itemName = removed.EggName
	else
		local removed = InventoryService.RemoveAnimal(player, animalId)
		if not removed then
			return
		end
		value = SellService.GetAnimalValue(removed.AnimalName, removed.Scale)
		itemName = removed.AnimalName
	end

	CurrencyService.Add(player, value)
	Notify.Send(player, "success", `Sold your {itemName} for ${NumberFormat.Format(value)}!`)
end

local function OnSellAll(player: Player)
	if not IsNearSellBooth(player) then
		Notify.Send(player, "error", "Get closer to the sell booth!")
		return
	end

	local inventoryEggs = DataManager.Get(player, "InventoryEggs")
	local inventoryAnimals = DataManager.Get(player, "InventoryAnimals")

	-- Snapshot the ids first: RemoveEgg/RemoveAnimal mutate these very tables.
	local eggIds = {}
	if inventoryEggs then
		for eggId in inventoryEggs do
			table.insert(eggIds, eggId)
		end
	end

	local animalIds = {}
	if inventoryAnimals then
		for animalId in inventoryAnimals do
			table.insert(animalIds, animalId)
		end
	end

	local total = 0
	local sold = 0

	for _, eggId in eggIds do
		local removed = InventoryService.RemoveEgg(player, eggId)
		if removed then
			total += SellService.GetEggValue(removed.EggName, removed.EggScale)
			sold += 1
		end
	end

	for _, animalId in animalIds do
		local removed = InventoryService.RemoveAnimal(player, animalId)
		if removed then
			total += SellService.GetAnimalValue(removed.AnimalName, removed.Scale)
			sold += 1
		end
	end

	if sold == 0 then
		Notify.Send(player, "error", "Your inventory is empty!")
		return
	end

	CurrencyService.Add(player, total)
	Notify.Send(player, "success", `Sold {sold} item{sold == 1 and "" or "s"} for ${NumberFormat.Format(total)}!`)
end

function SellService.Start(Services)
	Net:Connect(RemoteConfig.Inventory.SellHoldingTool.Name, OnSellHoldingTool)
	Net:Connect(RemoteConfig.Inventory.SellAll.Name, OnSellAll)
end

return SellService
