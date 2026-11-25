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
			-- Doubles the owner's damage (PowerBoostService).
			Power2x = 3735265149, -- "Permanent 2x Power", 149 Robux, created 2026-11-23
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
		-- The crit chance ladder (CritConfig.LADDER, CritService), bought one
		-- step at a time from HUD.PlusCritical. Keys must match its PassIds.
		-- Created through Open Cloud on 2026-11-19, 8 to 2,500 Robux.
		Crit = {
			Crit25 = 3733618289,
			Crit30 = 3733618442,
			Crit35 = 3733618470,
			Crit40 = 3733618493,
			Crit45 = 3733618516,
			Crit50 = 3733618537,
			Crit55 = 3733618703,
			Crit60 = 3733618733,
			Crit65 = 3733618764,
			Crit70 = 3733618785,
			Crit75 = 3733618806,
			Crit80 = 3733618963,
			Crit85 = 3733618981,
			Crit90 = 3733619007,
			Crit95 = 3733619028,
			Crit100 = 3733619050,
		},
	},

	DevProducts = {
		-- Bought from the death popup (RespawnService, ReviveConfig): back to
		-- where you fell, or back with every zombie in that fight dead.
		Revive = 3733507906,
		Revenge = 3733507913,
		-- Server Cash Boost tiers x2, x4, x6, x8, x10 (ServerBoostService,
		-- ServerBoostConfig.Kinds.Cash). A 0 tier is granted free in Studio.
		ServerBoost = { 3733507920, 3733508085, 3733507977, 3733507986, 3733508045 },
		-- Server Power Boost tiers x2..x10, the same for damage (created 2026-11-23).
		ServerPowerBoost = { 3735265295, 3735265318, 3735265340, 3735265361, 3735265384 },
		-- Skips the wait for the next world boss: the join window opens for the
		-- whole server at once (WorldBossService; the Skip button on
		-- HUD.TopCenter.WorldBossTimer). A 0 is free in Studio.
		SkipBossWait = 3733589113,
		-- The one-time starter pack and the daily deal (OffersConfig). A 0 is
		-- free in Studio and hidden live.
		StarterPack = 3735118666, -- "Starter Pack", 49 Robux, created 2026-11-23
		DailyDeal = 3735125598, -- "Daily Deal", 49 Robux, created 2026-11-23
		-- Claims the offline earnings popup's cash times
		-- OfflineEarningsConfig.BOOST.MULTIPLIER (OfflineEarningsService).
		OfflineEarningsBoost = 3733506963,
		-- +SpeedUpgradeConfig.PER_PURCHASE walk speed for good, up to
		-- MAX_PURCHASES times (SpeedUpgradeService). A 0 is free in Studio and
		-- hides the Shop tile live.
		SpeedUpgrade = 3736239015, -- "+2 Walk Speed", 19 Robux, created 2026-11-26
		-- Opens the cages a player didn't pick, while they're offered
		-- (CageService, CagesConfig.REST). Bought each time.
		OpenRestCages = 3736208372, -- "Open The Rest", 29 Robux, created 2026-11-25
		-- Gifting a shop item to another player (ShopGiftService), one product
		-- per ShopGiftConfig.Items entry, priced like the item (a 0 is free in
		-- Studio and hidden live).
		Gifts = {
			Money2x = 3733506993,
			Power2x = 3735265273,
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
	-- A one-off offer (the daily deal, the starter pack) refuses a second
	-- prompt while one is still on its way (MonetizationService.
	-- IsPurchasePending): while Roblox's prompt is open, at most PROMPT_TIMEOUT
	-- seconds, and after a purchase until its receipt is paid, at most
	-- RECEIPT_WAIT seconds. Without it a quick second press could charge twice.
	PendingPurchase = {
		PROMPT_TIMEOUT = 120,
		RECEIPT_WAIT = 20,
	},
}
