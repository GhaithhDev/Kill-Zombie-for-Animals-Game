--[[
	PainPointOffersConfig

	Tuning for PainPointOffersService: the pack offers made at the moment a
	player hits a wall ("Not Enough Money" -> a Cash pack) instead of waiting
	for them to find the Shop on their own. Which pack is offered is worked out
	from PacksConfig; this file paces how often offers can appear.
]]

local PainPointOffersConfig = {}

-- Seconds before the same kind of offer can prompt the same player again.
PainPointOffersConfig.Cooldowns = {
	Cash = 2,
}

-- Minimum seconds between any two pain-point prompts, whatever the kind.
PainPointOffersConfig.GLOBAL_COOLDOWN = 2

-- How far a player has to have got before any offer can prompt them, on top of
-- the tutorial being done: an AreasConfig.Order key they must have unlocked
-- (AreaUnlockService.GetBestArea). A first-timer still learning the loop is
-- never interrupted by a Robux dialog; someone who has cleared an area and
-- opened a cage knows what a pack buys.
--
-- Unlike a per-session timer this follows the player, so hopping servers doesn't
-- hand them another quiet window. "GreenFields_1" (the first stage) turns the gate
-- off, which is also how to test every offer without waiting.
PainPointOffersConfig.MIN_AREA = "WetLands_1"

return PainPointOffersConfig
