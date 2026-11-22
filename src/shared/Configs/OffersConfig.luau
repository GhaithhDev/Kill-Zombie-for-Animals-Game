--[[
	OffersConfig

	The two Robux offers on the HUD, each a developer product
	(MonetizationConfig.DevProducts) whose rewards pay through
	RewardsService.Grant, in the daily rewards' vocabulary
	(DailyRewardsConfig.DailyReward).

	Starter pack (StarterPackService, StarterPackController): sold once per
	account. It's offered the moment the guided first run ends, as a popup,
	then stays on the HUD's StarterPack tile with a countdown for
	STARTER_PACK.OFFER_HOURS; after that it's gone.

	Daily deal (DailyDealService, DailyDealController): one product, a
	different deal every day. Today's deal is picked from DAILY_DEAL.Pool by
	the UTC date, so it's the same for everyone in every server, and the tile
	counts down to midnight UTC. One purchase per player per day. Keeping it
	fresh is adding entries to the pool; the product never changes, and its
	Roblox prompt only shows its fixed name, icon and price, so name it
	"Daily Deal" with a mystery icon.

	Both popups are Main.Frames.<StarterPack|DailyDeal> (Studio, the leave
	reward's shell): Header.Main.Title, Message, Rewards.RowTemplate (Icon.Image,
	Label), Timer, BuyButton. Products left at 0 are free in Studio and hidden
	in a live game.
]]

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
		{ Type = "MoneyBoost", DurationMinutes = 30, Multiplier = 2, Image = "rbxassetid://72395019481669" },
		{ Type = "CashMinutes", Minutes = 30, Amount = 25_000, Image = "rbxassetid://79110240248425" },
	},
}

OffersConfig.DAILY_DEAL = {
	TITLE = "Daily Deal",
	-- Shifts which pool entry falls on which day (0 = the epoch's day 0 gets
	-- the first entry).
	DAY_OFFSET = 0,
	-- The deals, one a day in turn. Name is the popup's Message. About half
	-- are animals, always Big or Huge; the rest boost and Cash bundles worth
	-- well over the price. Deal-only animals (sold nowhere else, with their
	-- own Index entry) go here once their models exist; until then the pool
	-- sells each biome's rarest animals at Huge.
	Pool = {
		{ Name = "Huge Wolf", Rewards = { { Type = "Pet", Name = "Wolf", Size = "Huge" } } },
		{ Name = "Boost Bundle", Rewards = {
			{ Type = "MoneyBoost", DurationMinutes = 60, Multiplier = 2, Image = "rbxassetid://72395019481669" },
			{ Type = "CashMinutes", Minutes = 30, Amount = 25_000, Image = "rbxassetid://79110240248425" },
		} },
		{ Name = "Huge Frog", Rewards = { { Type = "Pet", Name = "Frog", Size = "Huge" } } },
		{ Name = "Cash Crate", Rewards = { { Type = "CashMinutes", Minutes = 90, Amount = 50_000, Image = "rbxassetid://79110240248425" } } },
		{ Name = "Huge Scorpion", Rewards = { { Type = "Pet", Name = "Scorpion", Size = "Huge" } } },
		{ Name = "Lucky Animal", Rewards = { { Type = "AreaPet", RareOdds = 10, Size = "Big" } } },
		{ Name = "Huge Tiger", Rewards = { { Type = "Pet", Name = "Tiger", Size = "Huge" } } },
		{ Name = "Mega Boost", Rewards = {
			{ Type = "MoneyBoost", DurationMinutes = 120, Multiplier = 2, Image = "rbxassetid://72395019481669" },
		} },
		{ Name = "Huge Yeti", Rewards = { { Type = "Pet", Name = "Yeti", Size = "Huge" } } },
		{ Name = "Big Bundle", Rewards = {
			{ Type = "AreaPet", RareOdds = 5, Size = "Big" },
			{ Type = "CashMinutes", Minutes = 45, Amount = 40_000, Image = "rbxassetid://79110240248425" },
		} },
		{ Name = "Huge Lava Turtle", Rewards = { { Type = "Pet", Name = "Lava Turtle", Size = "Huge" } } },
		{ Name = "Cash Vault", Rewards = { { Type = "CashMinutes", Minutes = 180, Amount = 100_000, Image = "rbxassetid://79110240248425" } } },
		{ Name = "Huge Kraken", Rewards = { { Type = "Pet", Name = "Kraken", Size = "Huge" } } },
		{ Name = "Lucky Bundle", Rewards = {
			{ Type = "AreaPet", RareOdds = 10, Size = "Huge" },
			{ Type = "MoneyBoost", DurationMinutes = 30, Multiplier = 2, Image = "rbxassetid://72395019481669" },
		} },
	},
}

-- Shared text. {time} is a countdown ("23:59:59").
OffersConfig.TEXT = {
	TIMER = "Ends in {time}",
	BUY_FALLBACK = "BUY",
	BOUGHT = "BOUGHT",
	ALREADY_BOUGHT = "You already bought this.",
	OFFER_OVER = "This offer has ended.",
	UNAVAILABLE = "This offer isn't available yet.",
	THANKS = "Thanks! Enjoy your {offer}!",
	-- The HUD tile while the deal is bought for today.
	TILE_BOUGHT = "Bought!",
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
