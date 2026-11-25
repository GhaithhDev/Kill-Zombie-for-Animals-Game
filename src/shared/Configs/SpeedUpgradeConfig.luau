--[[
	SpeedUpgradeConfig

	The walk speed upgrade sold in the Shop (SpeedUpgradeService,
	SpeedUpgradeController, the Shop's SpeedUpgrade tile): a developer product
	(MonetizationConfig.DevProducts.SpeedUpgrade) bought up to MAX_PURCHASES
	times, each one adding PER_PURCHASE to the player's walk speed for good.
	The count is saved in the profile (DATA_KEY) and mirrored on the Player
	attribute ATTRIBUTE, which PlayerWalkSpeed.Base reads on both sides.
]]

local SpeedUpgradeConfig = {}

-- Walk speed (studs a second) each purchase adds over
-- StarterPlayer.CharacterWalkSpeed.
SpeedUpgradeConfig.PER_PURCHASE = 2
-- How many times it can be bought (30 x 2 = +60 at most).
SpeedUpgradeConfig.MAX_PURCHASES = 30

-- Profile key (a scalar, so it also replicates to Player.PlayerData) and the
-- Player attribute holding the same count.
SpeedUpgradeConfig.DATA_KEY = "SpeedUpgrades"
SpeedUpgradeConfig.ATTRIBUTE = "SpeedUpgrades"

-- The Shop tile (Shop.ScrollingFrame.<TILE>, Studio, a clone of the Server
-- Power Boost tile: Background{left, ImageLabel, NextTierLabel, Buy}).
SpeedUpgradeConfig.TILE = "SpeedUpgrade"

-- {bonus}: walk speed over the default; {count}/{max}: purchases;
-- {per}: PER_PURCHASE; {speed}: the walk speed now.
SpeedUpgradeConfig.TEXT = {
	CURRENT = "+{bonus}",
	NEXT = "+{bonus}",
	MAX_LABEL = "MAX",
	BOUGHT = "+{per} Walk Speed! You now walk at {speed}",
	MAXED = "Your walk speed is already maxed out!",
	PENDING = "Your last speed upgrade is still on its way.",
	UNAVAILABLE = "Speed upgrades aren't for sale right now.",
}
SpeedUpgradeConfig.BOUGHT_KIND = "success"

return SpeedUpgradeConfig
