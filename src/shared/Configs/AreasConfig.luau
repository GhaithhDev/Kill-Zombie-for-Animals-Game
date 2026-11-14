local AreasConfig = {}

export type EnemyGroup = {
	-- EnemiesConfig key.
	Type: string,
	Count: number,
}

export type Wave = {
	-- Spawned together when the wave starts.
	Enemies: { EnemyGroup },
	-- EnemiesConfig key of a boss that appears once every enemy above is dead.
	-- The wave ends when the boss dies.
	Boss: string?,
}

export type Area = {
	-- Shown on the HUD.
	DisplayName: string,
	-- Played in order; the area is cleared when the last one ends.
	Waves: { Wave },
}

-- The areas without a boss yet: three waves of their own zombie, cleared when
-- the last one dies (6, then 8, then 8).
local function zombieWaves(enemyType: string): { Wave }
	return {
		{ Enemies = { { Type = enemyType, Count = 6 } } },
		{ Enemies = { { Type = enemyType, Count = 8 } } },
		{ Enemies = { { Type = enemyType, Count = 8 } } },
	}
end

-- Keyed by the name of the area's box part under Workspace.Functional.Areas.
-- Walking into the box starts a fight there; a box without an entry here is
-- ignored.
AreasConfig.Items = {
	GreenFields = {
		DisplayName = "Green Fields",
		Waves = {
			{ Enemies = { { Type = "SmallFieldZombie", Count = 1 }, { Type = "FieldZombie", Count = 2 } }, Boss = "UndeadScarecrow" },
		},
	},
	WetLands = {
		DisplayName = "Wet Lands",
		Waves = {
			{ Enemies = { { Type = "SmallMarshZombie", Count = 2 }, { Type = "MarshZombie", Count = 3 } } },
			{ Enemies = { { Type = "SmallMarshZombie", Count = 3 }, { Type = "MarshZombie", Count = 4 } }, Boss = "Swampjaw" },
		},
	},
	-- No bosses from here on yet (the Pharaoh Mummy is GDD boss 3).
	SandLands = { DisplayName = "Sand Lands", Waves = zombieWaves("Mummy") },
	WildWoods = { DisplayName = "Wild Woods", Waves = zombieWaves("FeralVineZombie") },
	FrozenLands = { DisplayName = "Frozen Lands", Waves = zombieWaves("FrozenWalker") },
	LavaLands = { DisplayName = "Lava Lands", Waves = zombieWaves("MagmaGhoul") },
	OceanDepths = { DisplayName = "Ocean Depths", Waves = zombieWaves("DrownedSailor") },
	AncientLands = { DisplayName = "Ancient Lands", Waves = zombieWaves("Skeleton") },
	CosmicLands = { DisplayName = "Cosmic Lands", Waves = zombieWaves("CosmicZombie") },
	CherryBlossom = { DisplayName = "Cherry Blossom", Waves = zombieWaves("BlossomZombie") },
	["Enchanted Mushroom Forest"] = { DisplayName = "Enchanted Mushroom Forest", Waves = zombieWaves("MushroomZombie") },
	["Stormpeak Highlands"] = { DisplayName = "Stormpeak Highlands", Waves = zombieWaves("StormZombie") },
} :: { [string]: Area }

-- Areas unlock in this order: the first is always open, and clearing an area
-- unlocks the next one for every party member inside at the clear. An area
-- missing from this list is always open. Areas listed here without a box or
-- an Items entry yet are the ones still to be built.
AreasConfig.Order = {
	"GreenFields",
	"WetLands",
	"SandLands",
	"WildWoods",
	"FrozenLands",
	"LavaLands",
	"OceanDepths",
	"AncientLands",
	"CosmicLands",
	"CherryBlossom",
	"Enchanted Mushroom Forest",
	"Stormpeak Highlands",
}

-- The NotUnlockedWall (Assets) each player sees across the entrance of every
-- area they haven't unlocked: the front (+Z) side of the area's box, as wide
-- as the box, standing on its floor.
AreasConfig.LOCKED_WALL = {
	-- After an unlock, the wall waits this long (so "Area cleared!" lands
	-- first), then sinks into the ground over SINK_TIME.
	SINK_DELAY = 1,
	SINK_TIME = 1.6,
	SINK_SOUND = "GroundSmash",
	-- A toast as the wall starts sinking. {area} is filled in.
	UNLOCKED_TEXT = "{area} unlocked!",
	UNLOCKED_KIND = "success",
}

return AreasConfig
