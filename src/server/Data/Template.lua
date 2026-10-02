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

	-- [weaponId] = true for every weapon bought on the ladder
	-- (WeaponsConfig.Order); the first one is everyone's without being listed.
	-- EquippedWeapon is the one in hand ("" = the first).
	OwnedWeapons = {},
	EquippedWeapon = "",

	-- The cages from the player's last clear, until they open one: { Id, Area,
	-- Cages = { { Animal, Size } } }, or {} when there are none (CageService).
	PendingCages = {},

	-- There is no tutorial yet; the gates that wait for it (offers, auto-opened
	-- rewards) read this, so it stays true until one is built.
	TutorialCompleted = true,

	-- Days claimed in the current 7-day cycle (0..7) and os.time() of the last
	-- claim (0 = never). Both scalar so they replicate to Player.PlayerData.
	DailyRewardStreak = 0,
	DailyRewardLastClaimAt = 0,
}

return Template
