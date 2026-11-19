-- Server Boost: anyone can buy a timed multiplier on every player's base
-- income in this server, in rising tiers (ServerBoostService, the Shop's
-- ServerBoost tile, HUD.ActiveEvents). Products: MonetizationConfig.DevProducts.ServerBoost.
local ServerBoostConfig = {}

-- How many tiers there are; tier N multiplies income by N * MULTIPLIER_PER_LEVEL.
ServerBoostConfig.MAX_LEVEL = 5
ServerBoostConfig.MULTIPLIER_PER_LEVEL = 2

-- Seconds a purchase lasts. Every purchase restarts a fresh window, whatever
-- tier was bought, and the level never drops while one runs.
ServerBoostConfig.DURATION = 15 * 60

-- Seconds between syncs of the remaining time to the Workspace attributes below.
ServerBoostConfig.SYNC_INTERVAL = 1

-- Workspace attributes every client reads (the Shop tile and the boost icon in
-- HUD.ActiveEvents, ActiveBoostsConfig's "Server" scope).
ServerBoostConfig.REMAINING_ATTRIBUTE = "ServerBoostRemainingSeconds"
ServerBoostConfig.MULTIPLIER_ATTRIBUTE = "ServerBoostMultiplier"
ServerBoostConfig.NEXT_TIER_ATTRIBUTE = "ServerBoostNextTierMultiplier"

-- Toasts. {multiplier} and {name} are filled in.
ServerBoostConfig.TEXT = {
	MAXED = "Max server boost already active!",
	UNAVAILABLE = "That boost isn't available yet!",
	BOUGHT = "Server boost now x{multiplier}!",
	BOUGHT_ALL = "{name} boosted the server's income to x{multiplier}!",
	MAX_LABEL = "Max",
}

function ServerBoostConfig.MultiplierFor(level: number): number
	return if level > 0 then level * ServerBoostConfig.MULTIPLIER_PER_LEVEL else 1
end

return ServerBoostConfig
