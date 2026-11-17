-- GamePasses: permanent one-time unlocks (ownership-tracked, idempotent).
-- Names must be globally unique across all GamePasses categories - they all
-- write into the same flat DataManager "OwnedPasses" store.

-- DevProducts: repeatable/consumable purchases, fulfilled dynamically via
-- MonetizationService.RegisterConsumable by whichever feature owns them.

-- PLACEHOLDER ProductIds (0) - replace with real Developer Product IDs from
-- the Creator Dashboard. MonetizationService.Start() warns loudly for any
-- entry still at 0.
return {
	GamePasses = {
		-- Permanent multiplier unlocks sold in the Shop's Gamepasses section.
		-- Keys must stay in sync with BoostPassesConfig.
		Boosts = {
			Money2x = 3711171394,
		},

		Trails = {
			Green = 3712827136,
			Blue = 3712827158,
			Purple = 3712827176,
			Red = 3712827202,
			Yellow = 3712827234,
		},
		Auras = {
			Purple = 3712827272,
			Red = 3712827290,
			Yellow = 3712827336,
			Green = 3712827395,
			Blue = 3712827428,
		},
	},

	DevProducts = {
		-- Bought from the death popup (RespawnService, ReviveConfig): back to
		-- where you fell, or back with every zombie in that fight dead.
		-- 0 until they're created on the Creator Dashboard.
		Revive = 0,
		Revenge = 0,
		MoneyPack = {
			3712826366,
			3712826385,
			3712826405,
			3712826422,
			3712826445,
		},
	},
}
