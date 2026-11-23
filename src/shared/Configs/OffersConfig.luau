--[[
	OffersConfig

	The two Robux offers, each a developer product
	(MonetizationConfig.DevProducts) whose rewards pay through
	RewardsService.Grant, in the daily rewards' vocabulary
	(DailyRewardsConfig.DailyReward).

	Starter pack (StarterPackService, StarterPackController): sold once per
	account. It's offered the moment the guided first run ends, as a popup,
	then stays on the HUD's StarterPack tile with a countdown for
	STARTER_PACK.OFFER_HOURS; after that it's gone.

	Daily deal (DailyDealService, DailyDealController): one product, a
	different animal every day, sold in the Shop's Daily Deal section. Today's
	deal is picked from DAILY_DEAL.Pool by the UTC date, so it's the same for
	everyone in every server, and the section counts down to midnight UTC.
	One purchase per player per day. The pool is every animal of MIN_RARITY or
	rarer; the product never changes, and its Roblox prompt only shows its
	fixed name, icon and price, so it's named "Daily Deal" with a mystery icon.

	The starter pack's popup is Main.Frames.StarterPack (Studio, the leave
	reward's shell): Header.Main.Title, Message, Rewards.RowTemplate
	(Icon.Image, Label), Timer, BuyButton. Products left at 0 are free in
	Studio and hidden in a live game.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local RewardImages = require(ReplicatedStorage.Shared.Configs.RewardImages)

local OffersConfig = {}

OffersConfig.STARTER_PACK = {
	-- Hours the offer stays up after the tutorial ends.
	OFFER_HOURS = 48,
	-- Seconds after the tutorial's confetti before the popup opens (after the
	-- notifications opt-in, NotificationsConfig.OPT_IN_DELAY).
	POPUP_DELAY = 9,
	TITLE = "Starter Pack",
	MESSAGE = "A one-time deal: 5x the value!",
	-- What it pays, in order: a Big animal from the best area with boosted
	-- rare odds, a 30-minute x2 boost and 30 minutes of income.
	REWARDS = {
		{ Type = "AreaPet", RareOdds = 3, Size = "Big" },
		{ Type = "MoneyBoost", DurationMinutes = 30, Multiplier = 2, Image = RewardImages.MONEY_BOOST },
		{ Type = "CashMinutes", Minutes = 30, Amount = 25_000, Image = "rbxassetid://79110240248425" },
	},
}

OffersConfig.DAILY_DEAL = {
	TITLE = "Daily Deal",
	-- Shifts which pool entry falls on which day (0 = the epoch's day 0 gets
	-- the first entry).
	DAY_OFFSET = 0,
	-- The deal is one animal of this rarity or rarer (AnimalsConfig.
	-- RARITY_ORDER), at SIZE. Every such animal is in the pool, so a new
	-- Cosmic, Secret or Eternal animal joins the deals by itself.
	-- Changing these, or adding, renaming or re-rarity-ing such an animal,
	-- reshuffles which deal falls on which day (DealOn indexes the pool), so
	-- ship it with every server updating at once.
	MIN_RARITY = "Cosmic",
	SIZE = "Huge",
	-- Filled below: { Name = "Huge Kraken", Animal = "Kraken", Size,
	-- Rewards = { the Pet reward } }, one a day in turn.
	Pool = {} :: { { Name: string, Animal: string, Size: string, Rewards: { any } } },
}

-- The pool, in name order: every animal at MIN_RARITY or rarer. Name order
-- mixes the biomes, so the days don't climb from weakest to strongest.
do
	local deal = OffersConfig.DAILY_DEAL
	local minRank = AnimalsConfig.RarityRank(deal.MIN_RARITY)
	assert(minRank > 0, `OffersConfig: DAILY_DEAL.MIN_RARITY "{deal.MIN_RARITY}" isn't a rarity`)
	assert(AnimalsConfig.IsSize(deal.SIZE), `OffersConfig: DAILY_DEAL.SIZE "{deal.SIZE}" isn't a size`)
	local names = {}
	for name, pet in AnimalsConfig.Pets do
		if AnimalsConfig.RarityRank(pet.Rarity) >= minRank then
			table.insert(names, name)
		end
	end
	table.sort(names)
	for _, name in names do
		table.insert(deal.Pool, {
			Name = AnimalsConfig.GetDisplayName(name, deal.SIZE),
			Animal = name,
			Size = deal.SIZE,
			Rewards = { { Type = "Pet", Name = name, Size = deal.SIZE } },
		})
	end
	assert(#deal.Pool > 0, "OffersConfig: no animal is rare enough for the daily deal")
end

-- Shared text. {time} is a countdown ("23:59:59").
OffersConfig.TEXT = {
	TIMER = "Ends in {time}",
	BUY_FALLBACK = "BUY",
	BOUGHT = "BOUGHT",
	ALREADY_BOUGHT = "You already bought this.",
	-- A second press while the first purchase is still going through.
	PURCHASE_PENDING = "Your purchase is on its way!",
	OFFER_OVER = "This offer has ended.",
	UNAVAILABLE = "This offer isn't available yet.",
	THANKS = "Thanks! Enjoy your {offer}!",
	-- The Shop's Daily Deal section: the countdown to the next deal, and the
	-- animal's income line ({income} like the Cash counter).
	NEXT_DEAL = "New deal in {time}",
	DEAL_INCOME = "${income}/s",
}

-- Today's deal number (UTC day count since the epoch) for a server time.
function OffersConfig.DayOf(serverTime: number): number
	return math.floor(serverTime / 86400)
end

-- The deal sold on day `day`.
function OffersConfig.DealOn(day: number)
	local pool = OffersConfig.DAILY_DEAL.Pool
	return pool[(day + OffersConfig.DAILY_DEAL.DAY_OFFSET) % #pool + 1]
end

-- Seconds from `serverTime` to the next UTC midnight (the next deal).
function OffersConfig.SecondsToNextDeal(serverTime: number): number
	return (OffersConfig.DayOf(serverTime) + 1) * 86400 - serverTime
end

return OffersConfig
