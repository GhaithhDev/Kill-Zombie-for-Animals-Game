local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)

local IndexConfig = {}

-- Cash granted once per animal, claimable after it's been discovered. Derived
-- from the animal's MoneyPerSecond so a new animal needs no entry here:
-- Chicken (10/s) pays 1,500, Kraken (250,000/s) pays 37.5M - 2.5 min of that
-- animal's base income, a nice bump rather than a skip.
IndexConfig.CASH_PER_MPS = 150

function IndexConfig.GetAnimalReward(animalName: string): { Cash: number }?
	local moneyPerSecond = AnimalsConfig.GetMoneyPerSecond(animalName)
	if not moneyPerSecond then
		return nil
	end
	return {
		Cash = moneyPerSecond * IndexConfig.CASH_PER_MPS,
	}
end

-- AnimalIndex.Biomes.BiomesList's button names don't all match
-- AreasConfig.Order's keys casing-for-casing ("Wetlands" button vs
-- "WetLands" key) - this is the one translation point, so nothing else in
-- the codebase has to special-case it.
IndexConfig.BiomeButtonToArea = {
	GreenFields = "GreenFields",
	Wetlands = "WetLands",
	SandLands = "SandLands",
	WildWoods = "WildWoods",
	FrozenLands = "FrozenLands",
	LavaLands = "LavaLands",
	OceanDepths = "OceanDepths",
	AncientLands = "AncientLands",
	CosmicLands = "CosmicLands",
	CherryBlossom = "CherryBlossom",
	["Enchanted Mushroom Forest"] = "Enchanted Mushroom Forest",
	["Stormpeak Highlands"] = "Stormpeak Highlands",
}

-- A biome's animals, most common first - the single place both server
-- (completion/reward checks) and client (populating Content) resolve "what
-- animals live here".
function IndexConfig.GetAnimalsForArea(area: string): { string }
	return AnimalsConfig.GetAreaAnimals(area)
end

return IndexConfig
