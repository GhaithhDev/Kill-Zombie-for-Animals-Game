-- GamePasses: permanent one-time unlocks (ownership-tracked, idempotent).
-- Names must be globally unique across all GamePasses categories - they all
-- write into the same flat DataManager "OwnedPasses" store.

-- DevProducts: repeatable/consumable purchases, fulfilled dynamically via
-- MonetizationService.RegisterConsumable by whichever feature owns them.

-- Every id is a developer product of this game (created through Open Cloud
-- on 2026-11-19). MonetizationService.Start() warns loudly for any entry left
-- at 0.
return {
	GamePasses = {
		-- Permanent multiplier unlocks sold in the Shop's Gamepasses section.
		-- Keys must stay in sync with BoostPassesConfig.
		Boosts = {
			Money2x = 3733507260,
		},

		Trails = {
			Green = 3733507345,
			Blue = 3733507352,
			Purple = 3733507364,
			Red = 3733507385,
			Yellow = 3733507392,
		},
		Auras = {
			Purple = 3733507400,
			Red = 3733507421,
			Yellow = 3733507427,
			Green = 3733507434,
			Blue = 3733507447,
		},
	},

	DevProducts = {
		-- Bought from the death popup (RespawnService, ReviveConfig): back to
		-- where you fell, or back with every zombie in that fight dead.
		Revive = 3733507906,
		Revenge = 3733507913,
		-- Server Boost tiers x2, x4, x6, x8, x10 (ServerBoostService,
		-- ServerBoostConfig). A 0 tier is granted free in Studio.
		ServerBoost = { 3733507920, 3733508085, 3733507977, 3733507986, 3733508045 },
		-- Claims the offline earnings popup's cash times
		-- OfflineEarningsConfig.BOOST.MULTIPLIER (OfflineEarningsService).
		OfflineEarningsBoost = 3733506963,
		-- Gifting a shop item to another player (ShopGiftService), one product
		-- per ShopGiftConfig.Items entry, priced like the item (a 0 is free in
		-- Studio and hidden live).
		Gifts = {
			Money2x = 3733506993,
			MoneyPack1 = 3733507008,
			MoneyPack2 = 3733507018,
			MoneyPack3 = 3733507065,
			MoneyPack4 = 3733507071,
			MoneyPack5 = 3733507079,
		},
		MoneyPack = {
			3733507267,
			3733507272,
			3733507296,
			3733507301,
			3733507306,
		},
	},
}
