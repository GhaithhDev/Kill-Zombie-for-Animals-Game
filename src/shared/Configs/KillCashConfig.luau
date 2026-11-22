--[[
	KillCashConfig

	What each kill pays (KillCash on the server, KillCashController on the
	client). Every enemy killed in an area fight pays its stage's KillCash to
	every party member standing in the area; the stage's boss pays
	BOSS_MULTIPLIER times that. The amount depends only on the stage, never
	on the player's income, so farming an old stage pays what that stage is
	worth and a new player earns the full amount from their first kill.

	Each stage's amount is set so a whole clear (its zombies, plus
	BOSS_MULTIPLIER for its boss) pays about CLEAR_SECONDS of the income a
	player typically has when they reach it: REFERENCE_ANIMALS animals of the
	previous biome (its drop-weighted average income), or FIRST_BIOME_ANIMALS
	of its own for the first biome. A stage in Overrides pays exactly that
	instead, for the balance pass.

	The world boss's minions pay what an ordinary zombie pays on each
	receiver's best stage (WorldBossService fights have no stage of their own);
	the world boss itself pays Boss Tokens, not this.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)

local KillCashConfig = {}

-- A boss pays this many times its stage's KillCash.
KillCashConfig.BOSS_MULTIPLIER = 20

-- Seconds of the reference income one whole clear of a stage pays.
KillCashConfig.CLEAR_SECONDS = 60

-- The reference income: this many animals of the previous biome (about a
-- full base when a player gets here)...
KillCashConfig.REFERENCE_ANIMALS = 8
-- ...or, for the first biome, this many of its own (a new player has none).
KillCashConfig.FIRST_BIOME_ANIMALS = 1

-- Each stage of a biome is worth this much more than its first (I, II, III).
KillCashConfig.STAGE_GROWTH = { 1, 1.25, 1.5 }

-- Exact KillCash for a stage, by stage key ("GreenFields_1"), replacing the
-- computed one.
KillCashConfig.Overrides = {} :: { [string]: number }

-- The kill's coins (KillCashController): how many fly to each receiver (a
-- boss's kill sends BOSS_COUNT), their colour, and the longest the Cash
-- counter holds a kill's money back waiting for its "+720" popup to land
-- (keep it above POPUP's POP_TIME + MAX_HANG + FLY_TIME).
KillCashConfig.COINS = {
	COUNT = 3,
	BOSS_COUNT = 10,
	COLOR = Color3.fromRGB(255, 205, 60),
	MAX_HOLD = 2.5,
	-- Studs above where the enemy died (its floor point) the coins burst from.
	BURST_HEIGHT = 3,
}

-- The "+720" that pops up over the kill and flies into the HUD's Cash counter
-- (KillCashPopup). The counter only counts the Cash up when it lands, so the
-- player sees where their money came from without watching the counter.
KillCashConfig.POPUP = {
	-- "+{amount}" with the amount formatted like the counter.
	TEXT = "+{amount}",
	-- Seconds it pops in from nothing (Back Out, overshooting a little); a
	-- kill added to it punches it to POP_SCALE and it settles back as fast.
	POP_TIME = 0.22,
	POP_SCALE = 1.3,
	-- Seconds it hangs over the kill before flying, and how far it floats up
	-- meanwhile, in screen heights.
	HANG_TIME = 0.35,
	RISE = 0.04,
	-- A kill while one is still hanging adds to it instead (it pops again and
	-- hangs on), but it never hangs longer than this many seconds in all, so a
	-- fast gun's stream of kills still lands now and then.
	MAX_HANG = 0.9,
	-- Seconds the flight to the counter takes (Quad In: slow off, fast in), how
	-- high it arcs above the straight line, in screen heights, and the scale it
	-- shrinks to by the time it arrives.
	FLY_TIME = 0.5,
	ARC_HEIGHT = 0.12,
	END_SCALE = 0.45,
	-- Studs above the enemy's floor point it starts from; one that died off
	-- screen starts this far above the player instead.
	START_HEIGHT = 4,
	-- A boss kill's popup is this much bigger.
	BOSS_SCALE = 1.6,
}

-- The drop-weighted average income of a biome's animals (Eternals left out:
-- they're too rare to count on).
local function averageIncome(biomeName: string): number
	local total, weight = 0, 0
	for _, pet in AnimalsConfig.Pets do
		if pet.Area == biomeName and pet.Rarity ~= "Eternal" then
			total += pet.MoneyPerSecond * pet.DropChance
			weight += pet.DropChance
		end
	end
	return if weight > 0 then total / weight else 0
end

-- Two significant figures, so the amounts read cleanly.
local function round(amount: number): number
	if amount < 10 then
		return math.max(1, math.floor(amount + 0.5))
	end
	local scale = 10 ^ (math.floor(math.log10(amount)) - 1)
	return math.floor(amount / scale + 0.5) * scale
end

local function killsIn(stage): number
	local kills = 0
	for _, wave in stage.Waves do
		for _, group in wave.Enemies do
			kills += group.Count
		end
		if wave.Boss then
			kills += KillCashConfig.BOSS_MULTIPLIER
		end
	end
	return kills
end

-- [stage key] = what one ordinary kill there pays.
local amounts: { [string]: number } = {}
for biomeIndex, biome in AreasConfig.Biomes do
	local previous = AreasConfig.Biomes[biomeIndex - 1]
	local income = if previous
		then averageIncome(previous.Name) * KillCashConfig.REFERENCE_ANIMALS
		else averageIncome(biome.Name) * KillCashConfig.FIRST_BIOME_ANIMALS
	for stageIndex = 1, AreasConfig.STAGE_COUNT do
		local key = AreasConfig.StageKey(biome.Name, stageIndex)
		local growth = KillCashConfig.STAGE_GROWTH[stageIndex] or 1
		local kills = math.max(1, killsIn(AreasConfig.Items[key]))
		amounts[key] = KillCashConfig.Overrides[key] or round(income * KillCashConfig.CLEAR_SECONDS * growth / kills)
	end
end

-- What killing an enemy in `stage` pays each receiver (0 for an unknown stage).
function KillCashConfig.For(stage: string, isBoss: boolean): number
	local amount = amounts[stage] or 0
	return if isBoss then amount * KillCashConfig.BOSS_MULTIPLIER else amount
end

return KillCashConfig
