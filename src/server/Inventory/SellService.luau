--[[
	SellService

	Backend for the sell booth. Owns both sell remotes SellAnimalsController
	fires: SellHoldingTool (the equipped pet) and SellAll (every pet in the
	backpack inventory). Neither takes arguments - what's held comes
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
local CurrencyService = require(ServerScriptService.Server.Currency.CurrencyService)
local DataManager = require(ServerScriptService.Server.Data.Manager)
local EquipService = require(ServerScriptService.Server.Inventory.EquipService)
local InventoryService = require(ServerScriptService.Server.Inventory.InventoryService)

local SellService = {}

-- Uses the raw species rate rather than AnimalsService.GetAnimalMoneyPerSecond:
-- that applies Money2x, which is confined to passive income, and this pays
-- through CurrencyService.Add.
function SellService.GetAnimalValue(animalName: string, size: string): number
	local petConfig = AnimalsConfig.Pets[animalName]
	if not petConfig then
		return 0
	end

	return petConfig.MoneyPerSecond
		* AnimalsConfig.GetIncomeMultiplier(size)
		* SellConfig.PET_SECONDS_OF_INCOME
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
	local animalId = tool and tool:GetAttribute("AnimalId")

	-- No id means it isn't inventory stock - some other Tool, or nothing.
	if not animalId then
		Notify.Send(player, "error", "You're not holding anything to sell!")
		return
	end

	-- RemoveAnimal drops the profile entry, destroys the Tool, and hands back
	-- what it took. A nil return is a stale Tool - bail without paying.
	local removed = InventoryService.RemoveAnimal(player, animalId)
	if not removed then
		return
	end
	local value = SellService.GetAnimalValue(removed.AnimalName, removed.Size)
	local itemName = AnimalsConfig.GetDisplayName(removed.AnimalName, removed.Size)

	CurrencyService.Add(player, value)
	Notify.Send(player, "success", `Sold your {itemName} for ${NumberFormat.Format(value)}!`)
end

local function OnSellAll(player: Player)
	if not IsNearSellBooth(player) then
		Notify.Send(player, "error", "Get closer to the sell booth!")
		return
	end

	local inventoryAnimals = DataManager.Get(player, "InventoryAnimals")

	-- Snapshot the ids first: RemoveAnimal mutates this very table.
	local animalIds = {}
	if inventoryAnimals then
		for animalId in inventoryAnimals do
			table.insert(animalIds, animalId)
		end
	end

	local total = 0
	local sold = 0

	for _, animalId in animalIds do
		local removed = InventoryService.RemoveAnimal(player, animalId)
		if removed then
			total += SellService.GetAnimalValue(removed.AnimalName, removed.Size)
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
