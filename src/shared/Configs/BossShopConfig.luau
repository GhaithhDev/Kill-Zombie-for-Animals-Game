--[[
	BossShopConfig

	Boss Tokens, the currency players earn from world boss fights
	(WorldBossConfig.REWARDS), and the Boss Shop that spends them
	(BossShopService, BossShopController, Main.Frames.BossShop, opened by the
	hub stand Workspace.Functional.OpenFrames.BossShop).

	Each item's Reward is the reward shape the daily, playtime and leave
	rewards share (DailyRewardsConfig.DailyReward), paid by RewardsService:
	  Pet          a set animal at a set Size
	  AreaPet      an animal rolled from the player's best area (RareOdds
	               favours its rarest), its size rolled too
	  MoneyBoost   the timed x2 income (MoneyBoostService), DurationMinutes
	  PowerBoost   the timed x2 damage (PowerBoostService), DurationMinutes
	  CashMinutes  Minutes of the player's income, paid at once (never less
	               than Amount)
	Price is in Boss Tokens.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RewardImages = require(ReplicatedStorage.Shared.Configs.RewardImages)

local BossShopConfig = {}

-- The currency's name (toasts, the results screen) and its icon (HUD.Stats,
-- the shop's header and price buttons, the results screen).
BossShopConfig.CURRENCY_NAME = "Boss Tokens"
BossShopConfig.CURRENCY_ICON = "rbxthumb://type=Asset&id=125847352605653&w=420&h=420"
-- The profile key it's saved under (and the PlayerData value clients read).
BossShopConfig.DATA_KEY = "BossTokens"

export type Item = {
	-- Unique; what the client sends to buy it.
	Id: string,
	Name: string,
	Price: number,
	-- The line under the picture.
	Info: string,
	Reward: any,
	-- A picture for a non-animal (an animal shows its AnimalsConfig Image).
	Image: string?,
	-- Outlined in gold.
	Featured: boolean?,
}

export type Section = { Title: string, Items: { Item } }

local CASH_IMAGE = "rbxassetid://79110240248425"
local BOOST_IMAGE = RewardImages.MONEY_BOOST
local POWER_IMAGE = RewardImages.POWER_BOOST

-- In order, top to bottom; prices are first picks for the balance pass.
BossShopConfig.Sections = {
	{
		Title = "Boss Animals",
		Items = {
			{ Id = "MysteryAnimal", Name = "Mystery Animal", Price = 150, Info = "From your best area!", Reward = { Type = "AreaPet", RareOdds = 3 } },
			{ Id = "BigCapyBara", Name = "Big CapyBara", Price = 200, Info = "Big size", Reward = { Type = "Pet", Name = "CapyBara", Size = "Big" } },
			{ Id = "HugeRaccoon", Name = "Huge Raccoon", Price = 450, Info = "Huge size", Reward = { Type = "Pet", Name = "Raccoon", Size = "Huge" } },
			{ Id = "HugeWolf", Name = "Huge Wolf", Price = 800, Info = "Huge size", Reward = { Type = "Pet", Name = "Wolf", Size = "Huge" }, Featured = true },
		},
	},
	{
		Title = "x2 Boosts",
		Items = {
			{ Id = "Boost10", Name = "x2 Money", Price = 60, Info = "10 minutes", Image = BOOST_IMAGE, Reward = { Type = "MoneyBoost", DurationMinutes = 10, Multiplier = 2 } },
			{ Id = "Boost30", Name = "x2 Money", Price = 150, Info = "30 minutes", Image = BOOST_IMAGE, Reward = { Type = "MoneyBoost", DurationMinutes = 30, Multiplier = 2 } },
			{ Id = "Power10", Name = "x2 Power", Price = 60, Info = "10 minutes", Image = POWER_IMAGE, Reward = { Type = "PowerBoost", DurationMinutes = 10, Multiplier = 2, Image = POWER_IMAGE } },
			{ Id = "Power30", Name = "x2 Power", Price = 150, Info = "30 minutes", Image = POWER_IMAGE, Reward = { Type = "PowerBoost", DurationMinutes = 30, Multiplier = 2, Image = POWER_IMAGE }, Featured = true },
		},
	},
	{
		Title = "Cash",
		Items = {
			{ Id = "Cash30m", Name = "30 Min of Cash", Price = 50, Info = "30 min of income", Image = CASH_IMAGE, Reward = { Type = "CashMinutes", Minutes = 30, Amount = 10_000 } },
			{ Id = "Cash2h", Name = "2 Hours of Cash", Price = 170, Info = "2 hours of income", Image = CASH_IMAGE, Reward = { Type = "CashMinutes", Minutes = 120, Amount = 40_000 } },
			{ Id = "Cash8h", Name = "8 Hours of Cash", Price = 550, Info = "8 hours of income", Image = CASH_IMAGE, Reward = { Type = "CashMinutes", Minutes = 480, Amount = 160_000 } },
			{ Id = "Cash24h", Name = "24 Hours of Cash", Price = 1400, Info = "A whole day of income!", Image = CASH_IMAGE, Reward = { Type = "CashMinutes", Minutes = 1440, Amount = 480_000 }, Featured = true },
		},
	},
} :: { Section }

-- Texts.
BossShopConfig.TEXT = {
	-- Toasts.
	BOUGHT = "Bought {name}!",
	TOO_POOR = "Not enough Boss Tokens! Beat world bosses to earn more.",
	FAILED = "That didn't go through. Your tokens are back.",
}
-- Seconds between one player's purchases.
BossShopConfig.BUY_COOLDOWN = 0.4
-- Sounds under SoundService.SFX: a purchase, and a refused one.
BossShopConfig.BUY_SOUND = "Win"
BossShopConfig.DENIED_SOUND = "Error"
-- The HUD's token counter pops from TOKEN_POP over TOKEN_POP_TIME when it goes up.
BossShopConfig.TOKEN_POP = 1.25
BossShopConfig.TOKEN_POP_TIME = 0.3

-- Every item by Id.
BossShopConfig.ById = {} :: { [string]: Item }
for _, section in BossShopConfig.Sections do
	for _, item in section.Items do
		if BossShopConfig.ById[item.Id] then
			error(`BossShopConfig: two items with the Id "{item.Id}"`)
		end
		BossShopConfig.ById[item.Id] = item
	end
end

return BossShopConfig
