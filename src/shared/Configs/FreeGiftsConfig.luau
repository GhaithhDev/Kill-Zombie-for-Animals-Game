--[[
	FreeGiftsConfig

	The three free gift spins (Main.Frames.FreeGifts, from HUD.Spin). Each tier
	can be spun once every IntervalMinutes of session time, counted from the
	join and then from its last spin, and every session starts fresh; a spin
	that isn't used just waits, it never stacks. Pool entries use
	DailyRewardsConfig's reward shape so RewardsService pays them, and Weight is
	relative - the panel shows each entry's share of its pool's total as the
	chance.

	AreaPet entries are rolled up front by FreeGiftsService (the same
	RewardsService.RollReward the playtime tiers use), so the panel and the spin
	strip show the exact animal a spin would pay; its size is rolled at the spin.
	(Ported from Throw Food for Animals.)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RewardImages = require(ReplicatedStorage.Shared.Configs.RewardImages)
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local CagesConfig = require(ReplicatedStorage.Shared.Configs.CagesConfig)
local DailyRewardsConfig = require(ReplicatedStorage.Shared.Configs.DailyRewardsConfig)

export type PoolEntry = { Weight: number, Reward: DailyRewardsConfig.DailyReward }
export type Tier = { IntervalMinutes: number, Pool: { PoolEntry } }
export type SlotDisplay = {
	Image: string,
	Amount: string, -- top-right badge ("x2"), "" for none
	Duration: string, -- bottom-right badge ("5m"), "" for none
	Name: string, -- big coloured word on the spin strip
	Sub: string, -- white line under it
	Color: Color3,
}

-- The pictures the daily rewards already use for a cash pile and the x2 boost.
local CASH_IMAGE = "rbxassetid://108701568917800"
local CASH_BOOST_IMAGE = RewardImages.MONEY_BOOST

local FreeGiftsConfig = {}

-- Seconds the spin strip scrolls. FreeGiftsService pays the prize this long
-- after the spin, as the strip lands, so the inventory doesn't spoil it.
FreeGiftsConfig.SpinSeconds = 5

-- Every money boost is MoneyBoostService's x2 (its only multiplier), so tiers
-- differ in how long it runs. CashMinutes pays that many minutes of the
-- player's base income (never less than Amount).
FreeGiftsConfig.Tiers = {
	{
		IntervalMinutes = 5,
		Pool = {
			{ Weight = 32, Reward = { Type = "MoneyBoost", Multiplier = 2, DurationMinutes = 5, Image = CASH_BOOST_IMAGE } },
			{ Weight = 32, Reward = { Type = "CashMinutes", Minutes = 3, Amount = 1_000, Image = CASH_IMAGE } },
			{ Weight = 36, Reward = { Type = "AreaPet" } },
		},
	},
	{
		IntervalMinutes = 15,
		Pool = {
			{ Weight = 22, Reward = { Type = "MoneyBoost", Multiplier = 2, DurationMinutes = 10, Image = CASH_BOOST_IMAGE } },
			{ Weight = 22, Reward = { Type = "CashMinutes", Minutes = 8, Amount = 3_000, Image = CASH_IMAGE } },
			{ Weight = 20, Reward = { Type = "MoneyBoost", Multiplier = 2, DurationMinutes = 20, Image = CASH_BOOST_IMAGE } },
			{ Weight = 36, Reward = { Type = "AreaPet", RareOdds = 3 } },
		},
	},
	{
		IntervalMinutes = 60,
		Pool = {
			{ Weight = 15, Reward = { Type = "MoneyBoost", Multiplier = 2, DurationMinutes = 30, Image = CASH_BOOST_IMAGE } },
			{ Weight = 15, Reward = { Type = "CashMinutes", Minutes = 25, Amount = 10_000, Image = CASH_IMAGE } },
			{ Weight = 13, Reward = { Type = "MoneyBoost", Multiplier = 2, DurationMinutes = 60, Image = CASH_BOOST_IMAGE } },
			{ Weight = 13, Reward = { Type = "CashMinutes", Minutes = 60, Amount = 25_000, Image = CASH_IMAGE } },
			{ Weight = 44, Reward = { Type = "AreaPet", RareOdds = 5 } },
		},
	},
} :: { Tier }

-- Colours of the words on slots and the strip: cash, boosts, and an animal's
-- rarity (the cage reveal's colours, CagesConfig.REVEAL.Rarities).
FreeGiftsConfig.CASH_COLOR = Color3.fromRGB(60, 220, 60)
FreeGiftsConfig.BOOST_COLOR = Color3.fromRGB(255, 214, 40)
FreeGiftsConfig.FALLBACK_COLOR = Color3.new(1, 1, 1)

-- How the client plays the panel and the spin strip (FreeGiftsController).
FreeGiftsConfig.CLIENT = {
	-- The HUD tile that opens the panel, shows the countdown in Main.TextLabel
	-- and how many spins are ready in Main.Notice (a LeftIcons tile).
	HUD_TILE_PATH = { "HUD", "LeftIcons", "Spin" },
	-- Seconds between countdown updates, and between status retries at join.
	TICK_INTERVAL = 1,
	STATUS_RETRY_SECONDS = 2,
	-- The strip: STRIP_LENGTH entries, landing on WIN_POSITION so there are
	-- always a few more past the marker when it stops.
	STRIP_LENGTH = 40,
	WIN_POSITION = 34,
	-- The strip's scroll easing (its length is SpinSeconds).
	SPIN_EASING_STYLE = Enum.EasingStyle.Quint,
	-- The winner's pulse once it lands, and how long the result stays up (seconds).
	WIN_PULSE_INFO = TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out, 0, true),
	WIN_PULSE_SCALE = 1.2,
	RESULT_HOLD_SECONDS = 1.8,
	-- How far off-centre (as a fraction of an entry's width) the strip may stop,
	-- so it doesn't land dead-centre every time.
	LANDING_JITTER = 0.35,
	-- Each tick plays at a slightly different pitch so a fast run of them
	-- doesn't sound like one sample on repeat.
	TICK_PITCH_MIN = 0.92,
	TICK_PITCH_MAX = 1.08,
	-- SoundService.SFX names: a tick per entry passing the marker, the start,
	-- the landing, and the extra sting for a rare win (an animal or a long boost).
	SOUNDS = {
		Tick = "UI_Tick",
		Start = "SpinStart",
		Land = "SpinWheelLand",
		Rare = "RareSpin",
	},
	-- A boost at least this many minutes long counts as rare.
	RARE_BOOST_MINUTES = 30,
	TEXT = {
		SPIN = "SPIN!",
		READY = "Ready!",
		NEXT = "Next gift in",
		ROLLING = "REWARD ???",
		WON = "YOU GOT!",
		NOW_READY = "Your {minutes} min free gift is ready!",
		RESULT_TOAST = "Free gift: {label}!",
	},
}

-- Seconds of slack on the server's "is it ready" check: the client unlocks the
-- button off its own countdown, which can run a hair ahead of the server's.
FreeGiftsConfig.SPIN_GRACE_SECONDS = 1

-- The server's toasts (FreeGiftsService).
FreeGiftsConfig.TEXT = {
	NOT_READY = "That gift isn't ready yet!",
	UNAVAILABLE = "That gift isn't available yet!",
}

function FreeGiftsConfig.GetChance(tier: Tier, entryIndex: number): number
	local total = 0
	for _, entry in tier.Pool do
		total += entry.Weight
	end
	return if total > 0 then tier.Pool[entryIndex].Weight / total else 0
end

-- "38.6%", "2%", "0.5%" - rounded to one decimal, which Luau drops when it's 0.
function FreeGiftsConfig.FormatChance(chance: number): string
	return `{math.floor(chance * 1000 + 0.5) / 10}%`
end

local function rarityColor(animalName: string): Color3
	local rarity = AnimalsConfig.GetRarity(animalName)
	local entry = rarity and CagesConfig.REVEAL.Rarities[rarity]
	return if entry then entry.Color else FreeGiftsConfig.FALLBACK_COLOR
end

-- How one reward reads on a panel slot and on the spin strip. Pass the rolled
-- Pet for area entries; an unrolled one still gets a generic slot.
function FreeGiftsConfig.GetSlotDisplay(reward: DailyRewardsConfig.DailyReward): SlotDisplay
	local image, label = DailyRewardsConfig.GetDisplay(reward)
	if reward.Type == "MoneyBoost" then
		local multiplier = `x{reward.Multiplier or 2}`
		local minutes = reward.DurationMinutes or 0
		return {
			Image = image,
			Amount = multiplier,
			Duration = `{minutes}m`,
			Name = multiplier,
			Sub = `CASH {minutes}min`,
			Color = FreeGiftsConfig.BOOST_COLOR,
		}
	elseif reward.Type == "CashMinutes" then
		return {
			Image = image,
			Amount = "",
			Duration = `{reward.Minutes or 0}m`,
			Name = "CASH",
			Sub = `{reward.Minutes or 0} MIN`,
			Color = FreeGiftsConfig.CASH_COLOR,
		}
	elseif reward.Type == "Cash" then
		return { Image = image, Amount = "", Duration = "", Name = label, Sub = "CASH", Color = FreeGiftsConfig.CASH_COLOR }
	elseif reward.Type == "Pet" then
		local name = reward.Name or ""
		return {
			Image = image,
			Amount = "",
			Duration = "",
			Name = label,
			Sub = "PET",
			Color = rarityColor(name),
		}
	end
	return { Image = image, Amount = "", Duration = "", Name = label, Sub = "", Color = FreeGiftsConfig.FALLBACK_COLOR }
end

return FreeGiftsConfig
