-- Server Boosts: anyone can buy a timed multiplier for every player in this
-- server, in rising tiers. There are two kinds, each with its own tiers, timer,
-- products and Shop tile:
--   Cash   multiplies every player's base income (AnimalsService)
--   Power  multiplies every player's damage (Combat/PowerBoost, DamageMath.Boosted)
-- ServerBoostService runs them; the Shop tiles are ScrollingFrame.<Tile>, and
-- each running boost shows in HUD.ActiveEvents (ActiveBoostsConfig).
local ServerBoostConfig = {}

-- How many tiers each kind has; tier N multiplies by N * MULTIPLIER_PER_LEVEL.
ServerBoostConfig.MAX_LEVEL = 5
ServerBoostConfig.MULTIPLIER_PER_LEVEL = 2

-- Seconds a purchase lasts. Every purchase restarts a fresh window, whatever
-- tier was bought, and the level never drops while one runs.
ServerBoostConfig.DURATION = 15 * 60

-- Seconds between syncs of the remaining time to the Workspace attributes below.
ServerBoostConfig.SYNC_INTERVAL = 1

export type Kind = {
	-- The Shop tile under Shop.ScrollingFrame.
	Tile: string,
	-- MonetizationConfig.DevProducts key: a MAX_LEVEL-long list, index N = tier N.
	-- A 0 tier is granted free in Studio and refused live (its tile hides live
	-- while every tier is 0).
	Products: string,
	-- Workspace attributes every client reads.
	RemainingAttribute: string,
	MultiplierAttribute: string,
	NextTierAttribute: string,
	-- Toasts; {multiplier} and {name} are filled in.
	BoughtText: string,
	BoughtAllText: string,
}

ServerBoostConfig.Kinds = {
	Cash = {
		Tile = "ServerBoost",
		Products = "ServerBoost",
		RemainingAttribute = "ServerBoostRemainingSeconds",
		MultiplierAttribute = "ServerBoostMultiplier",
		NextTierAttribute = "ServerBoostNextTierMultiplier",
		BoughtText = "Server cash boost now x{multiplier}!",
		BoughtAllText = "{name} boosted the server's cash to x{multiplier}!",
	},
	Power = {
		Tile = "ServerPowerBoost",
		Products = "ServerPowerBoost",
		RemainingAttribute = "ServerPowerBoostRemainingSeconds",
		MultiplierAttribute = "ServerPowerBoostMultiplier",
		NextTierAttribute = "ServerPowerBoostNextTierMultiplier",
		BoughtText = "Server power boost now x{multiplier}!",
		BoughtAllText = "{name} boosted the server's power to x{multiplier}!",
	},
} :: { [string]: Kind }

-- Shared toasts and labels.
ServerBoostConfig.TEXT = {
	MAXED = "Max server boost already active!",
	UNAVAILABLE = "That boost isn't available yet!",
	MAX_LABEL = "Max",
}

function ServerBoostConfig.MultiplierFor(level: number): number
	return if level > 0 then level * ServerBoostConfig.MULTIPLIER_PER_LEVEL else 1
end

return ServerBoostConfig
