--[[
	AnimalsConfig

	Every animal: where it drops, how rare it is, what it earns and how big
	it is. Animals come out of the cages a cleared area drops (CageService):
	each cage rolls one of its area's animals, weighted by DropChance, and a
	size (SIZES).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AnimalsConfig = {}

export type Pet = {
	-- The area whose cages drop it (AreasConfig.Order), also its Index biome.
	Area: string,
	Rarity: string,
	-- Weight against the other animals of its area, not a percentage: Chicken
	-- at 1 next to Wolf at 0.2 drops five times as often.
	DropChance: number,
	-- Cash/s of a Normal one; SIZES[size].Income multiplies it.
	MoneyPerSecond: number,
	Image: string,
	-- Model scale of a Normal one, relative to the model in Assets.Animals
	-- (1 = as authored). Small, Big and Huge are SIZES[size].Scale times this.
	NormalScale: number?,
}

-- Eternal animals drop like the rest, rarer than anything else in their area.
local ETERNAL_DROP_CHANCE = 0.01

-- Listed per area, most common first.
AnimalsConfig.Pets = {
	--GreenFields
	Chicken = { Area = "GreenFields", Rarity = "Common", DropChance = 1, MoneyPerSecond = 10, Image = "rbxassetid://87325198896135" },
	["Pipi Avocado"] = { Area = "GreenFields", Rarity = "Common", DropChance = 0.8, MoneyPerSecond = 25, Image = "rbxassetid://102577179201630" },
	["Pipi Kiwi"] = { Area = "GreenFields", Rarity = "Common", DropChance = 0.6, MoneyPerSecond = 50, NormalScale = 0.7, Image = "rbxassetid://103228762850539" },
	CapyBara = { Area = "GreenFields", Rarity = "UnCommon", DropChance = 0.5, MoneyPerSecond = 75, Image = "rbxassetid://88006449559002" },
	Raccoon = { Area = "GreenFields", Rarity = "UnCommon", DropChance = 0.4, MoneyPerSecond = 100, NormalScale = 0.97, Image = "rbxassetid://119216709665047" },
	Wolf = { Area = "GreenFields", Rarity = "Rare", DropChance = 0.2, MoneyPerSecond = 150, Image = "rbxassetid://84573741346069" },

	--WetLands
	Goose = { Area = "WetLands", Rarity = "Rare", DropChance = 1, MoneyPerSecond = 75, NormalScale = 0.69, Image = "rbxassetid://81538692660376" },
	["Bombardino Crocodilo"] = { Area = "WetLands", Rarity = "Rare", DropChance = 0.8, MoneyPerSecond = 100, NormalScale = 0.56, Image = "rbxassetid://115836725179101" },
	["Bombombini Gusini"] = { Area = "WetLands", Rarity = "Rare", DropChance = 0.6, MoneyPerSecond = 130, NormalScale = 0.49, Image = "rbxassetid://105070264203710" },
	["Ruota Rana"] = { Area = "WetLands", Rarity = "Epic", DropChance = 0.5, MoneyPerSecond = 160, NormalScale = 0.67, Image = "rbxassetid://112804643962007" },
	Turtle = { Area = "WetLands", Rarity = "Epic", DropChance = 0.4, MoneyPerSecond = 200, NormalScale = 0.77, Image = "rbxassetid://77896801689258" },
	Frog = { Area = "WetLands", Rarity = "Legendary", DropChance = 0.2, MoneyPerSecond = 300, Image = "rbxassetid://102958959746423" },

	--SandLands
	Camel = { Area = "SandLands", Rarity = "Epic", DropChance = 1, MoneyPerSecond = 200, NormalScale = 0.44, Image = "rbxassetid://127213290198795" },
	Elephant = { Area = "SandLands", Rarity = "Legendary", DropChance = 0.8, MoneyPerSecond = 300, NormalScale = 0.36, Image = "rbxassetid://91926676744621" },
	["Fragilo Camilo"] = { Area = "SandLands", Rarity = "Legendary", DropChance = 0.6, MoneyPerSecond = 400, NormalScale = 0.63, Image = "rbxassetid://128948529659427" },
	Spider = { Area = "SandLands", Rarity = "Mythic", DropChance = 0.5, MoneyPerSecond = 500, NormalScale = 0.49, Image = "rbxassetid://111495451652785" },
	["Lirili Larila"] = { Area = "SandLands", Rarity = "Mythic", DropChance = 0.4, MoneyPerSecond = 600, NormalScale = 0.49, Image = "rbxassetid://94784182967894" },
	Scorpion = { Area = "SandLands", Rarity = "Cosmic", DropChance = 0.2, MoneyPerSecond = 1_000, NormalScale = 0.41, Image = "rbxassetid://117538563028814" },

	--WildWoods
	Tiger = { Area = "WildWoods", Rarity = "Secret", DropChance = 0.05, MoneyPerSecond = 20_000, NormalScale = 0.35, Image = "rbxassetid://111085165570615" },
	["Orangutini Ananasini"] = { Area = "WildWoods", Rarity = "Mythic", DropChance = 1, MoneyPerSecond = 1250, NormalScale = 0.54, Image = "rbxassetid://109207281389294" },
	["Udin Din Din Dun"] = { Area = "WildWoods", Rarity = "Mythic", DropChance = 0.8, MoneyPerSecond = 1500, NormalScale = 0.47, Image = "rbxassetid://93280175698088" },
	["Pandaccini Bananini"] = { Area = "WildWoods", Rarity = "Mythic", DropChance = 0.6, MoneyPerSecond = 2000, NormalScale = 0.72, Image = "rbxassetid://85092789495495" },
	["Chimpanzini Bananini"] = { Area = "WildWoods", Rarity = "Cosmic", DropChance = 0.4, MoneyPerSecond = 2500, NormalScale = 0.5, Image = "rbxassetid://76826047905691" },
	["Big Foot"] = { Area = "WildWoods", Rarity = "Cosmic", DropChance = 0.3, MoneyPerSecond = 3000, NormalScale = 0.23, Image = "rbxassetid://129733658519141" },

	--FrozenLands
	Yeti = { Area = "FrozenLands", Rarity = "Secret", DropChance = 0.05, MoneyPerSecond = 35_000, NormalScale = 0.23, Image = "rbxassetid://75449331235760" },
	["Frozen Tiger"] = { Area = "FrozenLands", Rarity = "Mythic", DropChance = 1, MoneyPerSecond = 5000, NormalScale = 0.35, Image = "rbxassetid://70894284061600" },
	["Polar Bear"] = { Area = "FrozenLands", Rarity = "Mythic", DropChance = 0.8, MoneyPerSecond = 6000, NormalScale = 0.42, Image = "rbxassetid://124354704471847" },
	Penguin = { Area = "FrozenLands", Rarity = "Mythic", DropChance = 0.6, MoneyPerSecond = 7000, NormalScale = 0.81, Image = "rbxassetid://86774216290309" },
	["Frozen Scorpion"] = { Area = "FrozenLands", Rarity = "Cosmic", DropChance = 0.4, MoneyPerSecond = 7500, NormalScale = 0.41, Image = "rbxassetid://124159064004322" },
	Mammoth = { Area = "FrozenLands", Rarity = "Cosmic", DropChance = 0.3, MoneyPerSecond = 8000, NormalScale = 0.25, Image = "rbxassetid://100738251651463" },

	--LavaLands
	["Lava Frog"] = { Area = "LavaLands", Rarity = "Mythic", DropChance = 1, MoneyPerSecond = 12_000, Image = "rbxassetid://106082372447894" },
	["Lava Tiger"] = { Area = "LavaLands", Rarity = "Cosmic", DropChance = 0.8, MoneyPerSecond = 14_000, NormalScale = 0.35, Image = "rbxassetid://121834196012808" },
	["Lava Spider"] = { Area = "LavaLands", Rarity = "Cosmic", DropChance = 0.6, MoneyPerSecond = 17_000, NormalScale = 0.49, Image = "rbxassetid://73327777476447" },
	["Lava Scorpion"] = { Area = "LavaLands", Rarity = "Cosmic", DropChance = 0.4, MoneyPerSecond = 21_000, NormalScale = 0.41, Image = "rbxassetid://98685978669592" },
	["Lava Mammoth"] = { Area = "LavaLands", Rarity = "Cosmic", DropChance = 0.3, MoneyPerSecond = 25_000, NormalScale = 0.25, Image = "rbxassetid://101969369048339" },
	["Lava Turtle"] = { Area = "LavaLands", Rarity = "Secret", DropChance = 0.05, MoneyPerSecond = 50_000, NormalScale = 0.38, Image = "rbxassetid://72397733862272" },

	--OceanDepths
	PufferFish = { Area = "OceanDepths", Rarity = "Mythic", DropChance = 1, MoneyPerSecond = 32_000, Image = "rbxassetid://94909889668550" },
	["Trippi Troppie"] = { Area = "OceanDepths", Rarity = "Mythic", DropChance = 0.8, MoneyPerSecond = 37_000, NormalScale = 0.86, Image = "rbxassetid://124864347129779" },
	["Bananita Dolphinita"] = { Area = "OceanDepths", Rarity = "Cosmic", DropChance = 0.6, MoneyPerSecond = 44_000, NormalScale = 0.69, Image = "rbxassetid://70399528718018" },
	["Tralalero Tralala"] = { Area = "OceanDepths", Rarity = "Cosmic", DropChance = 0.4, MoneyPerSecond = 55_000, NormalScale = 0.56, Image = "rbxassetid://87027622531974" },
	MantaRay = { Area = "OceanDepths", Rarity = "Secret", DropChance = 0.05, MoneyPerSecond = 66_000, NormalScale = 0.3, Image = "rbxassetid://140390660535394" },
	Kraken = { Area = "OceanDepths", Rarity = "Eternal", DropChance = ETERNAL_DROP_CHANCE, MoneyPerSecond = 250_000, NormalScale = 0.16, Image = "rbxassetid://136255739772405" },

	--AncientLands
	Dodo = { Area = "AncientLands", Rarity = "Mythic", DropChance = 1, MoneyPerSecond = 82_000, NormalScale = 0.91, Image = "rbxassetid://105047309248728" },
	["Nuclearo Dinossauro"] = { Area = "AncientLands", Rarity = "Mythic", DropChance = 0.8, MoneyPerSecond = 96_000, NormalScale = 0.46, Image = "rbxassetid://130055527627897" },
	Pterodactyl = { Area = "AncientLands", Rarity = "Mythic", DropChance = 0.6, MoneyPerSecond = 115_000, NormalScale = 0.28, Image = "rbxassetid://73296123570424" },
	Stegosaurus = { Area = "AncientLands", Rarity = "Cosmic", DropChance = 0.4, MoneyPerSecond = 140_000, NormalScale = 0.17, Image = "rbxassetid://87355976277581" },
	Triceratops = { Area = "AncientLands", Rarity = "Secret", DropChance = 0.05, MoneyPerSecond = 170_000, NormalScale = 0.19, Image = "rbxassetid://111380180638501" },
	["T-Rex"] = { Area = "AncientLands", Rarity = "Eternal", DropChance = ETERNAL_DROP_CHANCE, MoneyPerSecond = 340_000, NormalScale = 0.1, Image = "rbxassetid://71112767985698" },

	-- The last four areas, from Climb for Animals Eggs (same incomes and rarities).
	--CosmicLands
	["Meteor Axolotl"] = { Area = "CosmicLands", Rarity = "Legendary", DropChance = 1, MoneyPerSecond = 90_000, NormalScale = 0.91, Image = "rbxassetid://140041638644777" },
	["Nebula Owl"] = { Area = "CosmicLands", Rarity = "Legendary", DropChance = 0.8, MoneyPerSecond = 100_000, NormalScale = 0.74, Image = "rbxassetid://128461489432493" },
	["Moon Rabbit"] = { Area = "CosmicLands", Rarity = "Mythic", DropChance = 0.6, MoneyPerSecond = 125_000, NormalScale = 0.77, Image = "rbxassetid://115368308299747" },
	["Comet Fox"] = { Area = "CosmicLands", Rarity = "Cosmic", DropChance = 0.4, MoneyPerSecond = 140_000, NormalScale = 0.5, Image = "rbxassetid://118400337805841" },
	["Star Whale"] = { Area = "CosmicLands", Rarity = "Secret", DropChance = 0.05, MoneyPerSecond = 200_000, NormalScale = 0.22, Image = "rbxassetid://83086868901510" },
	["Saturn Turtle"] = { Area = "CosmicLands", Rarity = "Eternal", DropChance = ETERNAL_DROP_CHANCE, MoneyPerSecond = 500_000, NormalScale = 0.24, Image = "rbxassetid://84930764486411" },

	--CherryBlossom
	["Spring Hedgehog"] = { Area = "CherryBlossom", Rarity = "Legendary", DropChance = 1, MoneyPerSecond = 100_000, Image = "rbxassetid://123148493207758" },
	["Cherry Crane"] = { Area = "CherryBlossom", Rarity = "Mythic", DropChance = 0.8, MoneyPerSecond = 120_000, NormalScale = 0.63, Image = "rbxassetid://101916969110476" },
	["Petal Moth"] = { Area = "CherryBlossom", Rarity = "Mythic", DropChance = 0.6, MoneyPerSecond = 150_000, NormalScale = 0.63, Image = "rbxassetid://73430533822014" },
	["Sakura Red Panda"] = { Area = "CherryBlossom", Rarity = "Cosmic", DropChance = 0.4, MoneyPerSecond = 180_000, NormalScale = 0.72, Image = "rbxassetid://120648945350756" },
	["Blossom Deer"] = { Area = "CherryBlossom", Rarity = "Secret", DropChance = 0.05, MoneyPerSecond = 250_000, NormalScale = 0.56, Image = "rbxassetid://83337106169312" },
	["Sakura Kitsune"] = { Area = "CherryBlossom", Rarity = "Eternal", DropChance = ETERNAL_DROP_CHANCE, MoneyPerSecond = 500_000, NormalScale = 0.27, Image = "rbxassetid://113080701977815" },

	--Enchanted Mushroom Forest
	["Mushroom Snail"] = { Area = "Enchanted Mushroom Forest", Rarity = "Legendary", DropChance = 1, MoneyPerSecond = 120_000, NormalScale = 0.72, Image = "rbxassetid://123740458433481" },
	["GlowCap Frog"] = { Area = "Enchanted Mushroom Forest", Rarity = "Mythic", DropChance = 0.8, MoneyPerSecond = 150_000, Image = "rbxassetid://112866431497000" },
	["Spore Beetle"] = { Area = "Enchanted Mushroom Forest", Rarity = "Mythic", DropChance = 0.6, MoneyPerSecond = 180_000, NormalScale = 0.56, Image = "rbxassetid://102295379222779" },
	["Bluecap Salamander"] = { Area = "Enchanted Mushroom Forest", Rarity = "Cosmic", DropChance = 0.4, MoneyPerSecond = 220_000, NormalScale = 0.51, Image = "rbxassetid://92661329626114" },
	["Mushroom Bat"] = { Area = "Enchanted Mushroom Forest", Rarity = "Secret", DropChance = 0.05, MoneyPerSecond = 300_000, NormalScale = 0.89, Image = "rbxassetid://106927704766690" },
	["Mushroom Golem"] = { Area = "Enchanted Mushroom Forest", Rarity = "Eternal", DropChance = ETERNAL_DROP_CHANCE, MoneyPerSecond = 600_000, NormalScale = 0.18, Image = "rbxassetid://115834256925878" },

	--Stormpeak Highlands
	["Storm Eagle"] = { Area = "Stormpeak Highlands", Rarity = "Legendary", DropChance = 1, MoneyPerSecond = 150_000, NormalScale = 0.41, Image = "rbxassetid://78946495152929" },
	["Thunder Deer"] = { Area = "Stormpeak Highlands", Rarity = "Mythic", DropChance = 0.8, MoneyPerSecond = 185_000, NormalScale = 0.6, Image = "rbxassetid://134314426695534" },
	["Lightning Lizard"] = { Area = "Stormpeak Highlands", Rarity = "Mythic", DropChance = 0.6, MoneyPerSecond = 220_000, NormalScale = 0.51, Image = "rbxassetid://84594785891966" },
	["Thunder Bear"] = { Area = "Stormpeak Highlands", Rarity = "Cosmic", DropChance = 0.4, MoneyPerSecond = 270_000, NormalScale = 0.46, Image = "rbxassetid://118803615806822" },
	["Cloud Lynx"] = { Area = "Stormpeak Highlands", Rarity = "Secret", DropChance = 0.05, MoneyPerSecond = 380_000, NormalScale = 0.66, Image = "rbxassetid://91138023737514" },
	["Storm Griffin"] = { Area = "Stormpeak Highlands", Rarity = "Eternal", DropChance = ETERNAL_DROP_CHANCE, MoneyPerSecond = 750_000, NormalScale = 0.21, Image = "rbxassetid://136588677789766" },
} :: { [string]: Pet }

-- Every animal is one of these sizes. Scale multiplies the animal's Normal
-- model scale; Chance is a weight between sizes (these add up to 100, so they
-- read as percentages); Income multiplies its MoneyPerSecond and sell value;
-- Prefix goes in front of its name ("Huge Chicken").
AnimalsConfig.SIZES = {
	Small = { Scale = 0.5, Chance = 30, Income = 0.5, Prefix = "Small" },
	Normal = { Scale = 1, Chance = 45, Income = 1, Prefix = "" },
	Big = { Scale = 1.5, Chance = 18, Income = 2, Prefix = "Big" },
	Huge = { Scale = 2, Chance = 7, Income = 4, Prefix = "Huge" },
}
AnimalsConfig.SIZE_ORDER = { "Small", "Normal", "Big", "Huge" }
-- What an animal granted without a size (an admin grant, a fixed reward) is.
AnimalsConfig.DEFAULT_SIZE = "Normal"

-- How many of an area's rarest animals a reward's RareOdds boosts.
AnimalsConfig.RARE_ODDS_COUNT = 2

-- Keep every animal picture loaded all session (ImagePreloadController), so a
-- card never shows blank the first time an animal appears. Off (2026-11-24):
-- 66 of the 72 pictures are 1024x1024 (about 359 MB uncompressed held all
-- session), and tested on a phone the Index's pictures were already in when it
-- opened without it, so the loading screen's download is enough.
AnimalsConfig.KEEP_PICTURES_LOADED = false

-- Every rarity, commonest first, for "this rarity or rarer" checks.
AnimalsConfig.RARITY_ORDER = { "Common", "UnCommon", "Rare", "Epic", "Legendary", "Mythic", "Cosmic", "Secret", "Eternal" }

-- A rarity's place in RARITY_ORDER (1 = Common), or 0 for an unknown one.
function AnimalsConfig.RarityRank(rarity: string): number
	return table.find(AnimalsConfig.RARITY_ORDER, rarity) or 0
end

for name, pet in AnimalsConfig.Pets do
	if AnimalsConfig.RarityRank(pet.Rarity) == 0 then
		warn(`AnimalsConfig: {name}'s rarity "{pet.Rarity}" isn't in RARITY_ORDER`)
	end
end

function AnimalsConfig.GetRarity(animalName: string): string?
	local pet = AnimalsConfig.Pets[animalName]
	return pet and pet.Rarity
end

-- Cash/s of a Normal one, before its size or any boost.
function AnimalsConfig.GetMoneyPerSecond(animalName: string): number?
	local pet = AnimalsConfig.Pets[animalName]
	return pet and pet.MoneyPerSecond
end

function AnimalsConfig.IsSize(size: any): boolean
	return typeof(size) == "string" and AnimalsConfig.SIZES[size] ~= nil
end

function AnimalsConfig.GetIncomeMultiplier(size: string): number
	local entry = AnimalsConfig.SIZES[size]
	return if entry then entry.Income else 1
end

-- The Model:ScaleTo value for this animal at this size.
function AnimalsConfig.GetModelScale(animalName: string, size: string): number
	local template = ReplicatedStorage.Shared.Assets.Animals:FindFirstChild(animalName)
	local authored = if template and template:IsA("Model") then template:GetScale() else 1
	local pet = AnimalsConfig.Pets[animalName]
	local entry = AnimalsConfig.SIZES[size] or AnimalsConfig.SIZES[AnimalsConfig.DEFAULT_SIZE]
	return authored * (pet and pet.NormalScale or 1) * entry.Scale
end

-- "Huge Chicken", or just "Chicken" for a size without a prefix.
function AnimalsConfig.GetDisplayName(animalName: string, size: string?): string
	local entry = size and AnimalsConfig.SIZES[size]
	return if entry and entry.Prefix ~= "" then `{entry.Prefix} {animalName}` else animalName
end

-- The size after `size` in SIZE_ORDER (what fusing three of it makes), or
-- nil for the biggest.
function AnimalsConfig.NextSize(size: string): string?
	local index = table.find(AnimalsConfig.SIZE_ORDER, size)
	return if index then AnimalsConfig.SIZE_ORDER[index + 1] else nil
end

function AnimalsConfig.RollSize(): string
	local total = 0
	for _, size in AnimalsConfig.SIZE_ORDER do
		total += AnimalsConfig.SIZES[size].Chance
	end
	local roll = math.random() * total
	for _, size in AnimalsConfig.SIZE_ORDER do
		roll -= AnimalsConfig.SIZES[size].Chance
		if roll <= 0 then
			return size
		end
	end
	return AnimalsConfig.SIZE_ORDER[#AnimalsConfig.SIZE_ORDER]
end

-- The area's animals, most common first.
function AnimalsConfig.GetAreaAnimals(area: string): { string }
	local list = {}
	for animalName, pet in AnimalsConfig.Pets do
		if pet.Area == area then
			table.insert(list, animalName)
		end
	end
	table.sort(list, function(a, b)
		local petA, petB = AnimalsConfig.Pets[a], AnimalsConfig.Pets[b]
		if petA.DropChance ~= petB.DropChance then
			return petA.DropChance > petB.DropChance
		end
		return petA.MoneyPerSecond < petB.MoneyPerSecond
	end)
	return list
end

-- The area's `count` rarest animals, rarest first.
function AnimalsConfig.GetRarest(area: string, count: number): { string }
	local list = AnimalsConfig.GetAreaAnimals(area)
	local rarest = {}
	for i = #list, math.max(1, #list - count + 1), -1 do
		table.insert(rarest, list[i])
	end
	return rarest
end

-- One of the area's animals, weighted by DropChance; nil for an area with
-- none. rareOdds (optional, 1 = none) multiplies the weight of its
-- RARE_ODDS_COUNT rarest animals, for the lucky rewards.
-- skipRarities: rarities that never roll (the tutorial's first cage), unless
-- the area has nothing else.
function AnimalsConfig.RollAnimal(area: string, rareOdds: number?, skipRarities: { string }?): string?
	local list = AnimalsConfig.GetAreaAnimals(area)
	if skipRarities then
		local kept = {}
		for _, animalName in list do
			if not table.find(skipRarities, AnimalsConfig.Pets[animalName].Rarity) then
				table.insert(kept, animalName)
			end
		end
		if #kept > 0 then
			list = kept
		end
	end
	local boosted = if rareOdds and rareOdds ~= 1 then AnimalsConfig.GetRarest(area, AnimalsConfig.RARE_ODDS_COUNT) else {}
	local function weightOf(animalName: string): number
		local weight = AnimalsConfig.Pets[animalName].DropChance
		return if table.find(boosted, animalName) then weight * (rareOdds :: number) else weight
	end
	local total = 0
	for _, animalName in list do
		total += weightOf(animalName)
	end
	local roll = math.random() * total
	for _, animalName in list do
		roll -= weightOf(animalName)
		if roll <= 0 then
			return animalName
		end
	end
	return list[#list]
end

-- Wandering: how often (and how quickly) an idle base animal picks a new
-- spot inside its base and walks there. Wander bounds themselves are derived
-- from the base's own bounding box at pick time (see AnimalsService.PickWanderTarget),
-- not a fixed radius here - a bigger/upgraded base naturally gives more room
-- to roam.
AnimalsConfig.WANDER_MAX_ATTEMPTS = 10 -- ground-snap retries per wander target pick
AnimalsConfig.WANDER_INTERVAL_MIN = 2
AnimalsConfig.WANDER_INTERVAL_MAX = 5
AnimalsConfig.WALK_SPEED = 8
AnimalsConfig.THINK_INTERVAL = 0.5
AnimalsConfig.LOCOMOTION_STEP = 0.2
AnimalsConfig.REPATH_DISTANCE = 4
AnimalsConfig.ARRIVE_EPSILON = 1.5
-- Studs kept clear of the base's edge when placing an animal or picking where
-- it wanders.
AnimalsConfig.BASE_EDGE_PADDING = 3

AnimalsConfig.MONEY_POPUP_LIFETIME = 1 -- seconds the "+$X" popup stays visible before it's destroyed
AnimalsConfig.MONEY_POPUP_RISE_HEIGHT = 9 -- studs it drifts upward (added to the template's own StudsOffset) while fading

return AnimalsConfig
