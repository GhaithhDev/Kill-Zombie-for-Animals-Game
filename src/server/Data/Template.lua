local BigNumber = require(game.ReplicatedStorage.Shared.Modules.BigNumber)

local Template = {
	Cash = BigNumber.New( 0),

	InventoryEggs = {},
	GrowingEggs = {},
	InventoryAnimals = {},
	BaseAnimals = {},

	TreadmillLevel = 1,
	BaseLevel = 1,

	Speed = 1,

	OwnedPasses = {},

	-- "" means nothing equipped - the sentinel TrailsConfig/AurasConfig's
	-- GetMultiplierForEquipped already treats as a 1x multiplier.
	EquippedTrail = "",
	EquippedAura = "",

	-- Same "" sentinel: BatsConfig.Resolve turns it into BatsConfig.DEFAULT_BAT,
	-- so a player with nothing equipped is holding the Normal Bat.
	EquippedBat = "",

	DiscoveredAnimals = {},
	ClaimedIndexRewards = {}, -- keyed by animal name, one Cash/Speed claim each

	-- [areaName] = true for every combat area unlocked by clearing the one
	-- before it (AreasConfig.Order). The first area is always open.
	UnlockedAreas = {},

	TutorialCompleted = true,

	-- Days claimed in the current 7-day cycle (0..7) and os.time() of the last
	-- claim (0 = never). Both scalar so they replicate to Player.PlayerData.
	DailyRewardStreak = 0,
	DailyRewardLastClaimAt = 0,
}

return Template
