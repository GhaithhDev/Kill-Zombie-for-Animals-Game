local BigNumber = require(game.ReplicatedStorage.Shared.Modules.BigNumber)

local Template = {
	Cash = BigNumber.New( 0),

	-- [animalId] = { AnimalName, Size } (AnimalsConfig.SIZES), in the
	-- backpack and placed in the base respectively.
	InventoryAnimals = {},
	BaseAnimals = {},

	BaseLevel = 1,

	OwnedPasses = {},

	-- "" means nothing equipped.
	EquippedTrail = "",
	EquippedAura = "",

	DiscoveredAnimals = {},
	ClaimedIndexRewards = {}, -- keyed by animal name, one Cash claim each

	-- [areaName] = true for every combat area unlocked by clearing the one
	-- before it (AreasConfig.Order). The first area is always open.
	UnlockedAreas = {},

	-- [key] = value for every setting the player has changed
	-- (SettingsConfig.Items); the rest are their defaults.
	Settings = {},

	-- [weaponId] = true for every weapon bought on the ladder
	-- (WeaponsConfig.Order); the first one is everyone's without being listed.
	-- EquippedWeapon is the one in hand ("" = the first).
	OwnedWeapons = {},
	EquippedWeapon = "",

	-- The cages from the player's last clear, until they open one: { Id, Area,
	-- Cages = { { Animal, Size } } }, or {} when there are none (CageService).
	PendingCages = {},

	-- Paid Revives and Revenges that couldn't be used when they arrived (the
	-- player had already respawned, or nothing was left to kill): the next
	-- death popup offers them free (RespawnService).
	ReviveCredits = 0,
	RevengeCredits = 0,

	-- Boss Tokens earned from world boss fights, spent in the Boss Shop
	-- (BossTokenService, BossShopConfig).
	BossTokens = 0,

	-- False only for a brand new player: it makes their session a tutorial session,
	-- which plays the opening cutscene (FirstRescueController) and holds back offers
	-- and auto-opened rewards. Profiles from before this already saved true.
	-- TutorialService sets it.
	TutorialCompleted = false,
	-- The guided first run's finished steps ([TutorialConfig step Id] = true),
	-- plus one-off grants ("Granted:<Id>"), so a rejoin carries on where it left.
	TutorialSteps = {},
	-- The opening cutscene was played through or skipped (TutorialService), so
	-- it plays once even if the first run is left part way.
	CutsceneSeen = false,

	-- os.time() last stamped while the player was in game (0 = never), and the
	-- offline earnings waiting to be claimed. See OfflineEarningsService.
	LastOnlineAt = 0,
	PendingOfflineCash = 0,
	PendingOfflineSeconds = 0,
	-- Boosted offline claims bought with nothing to boost; each makes the next
	-- offline claim pay OfflineEarningsConfig.BOOST.MULTIPLIER times.
	OfflineBoostCredits = 0,
	-- The shop gift being bought ({ UserId, GiftId }, ShopGiftService), so its
	-- receipt knows who it's for; {} when none.
	PendingShopGift = {},

	-- { { Id, Reward } } won but not yet paid - paid as the spin strip lands,
	-- or on the next join if the player left first (FreeGiftsService).
	FreeGiftPending = {},

	-- Days claimed in the current 7-day cycle (0..7) and os.time() of the last
	-- claim (0 = never). Both scalar so they replicate to Player.PlayerData.
	DailyRewardStreak = 0,
	DailyRewardLastClaimAt = 0,

	-- The starter pack (StarterPackService): os.time() its offer ends (0 = not
	-- offered yet) and whether it was bought. Scalar, so they replicate.
	StarterPackEndsAt = 0,
	StarterPackBought = false,
	-- The daily deal (DailyDealService): the UTC day number of the last deal
	-- bought, and of the one being bought (its receipt pays that day's deal,
	-- even if it lands after midnight).
	DailyDealBoughtDay = 0,
	DailyDealPendingDay = 0,

	-- Walk speed upgrades bought (SpeedUpgradeService, 0 to
	-- SpeedUpgradeConfig.MAX_PURCHASES). Scalar, so it replicates.
	SpeedUpgrades = 0,
	-- The cages a player didn't pick, after a pick (CageService): { Id, Cages,
	-- Paid, Until }; Paid once bought (or the pass), cleared as each is granted.
	CageRest = {},
}

return Template
