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

-- Keyed by the name of the area's box part under Workspace.Functional.Areas.
-- Walking into the box starts a fight there; a box without an entry here is
-- ignored.
AreasConfig.Items = {
	GreenFields = {
		DisplayName = "Green Fields",
		Waves = {
			{ Enemies = { { Type = "SmallZombie", Count = 1 }, { Type = "Zombie", Count = 2 } }, Boss = "ZombieBoss" },
		},
	},
	WetLands = {
		DisplayName = "Wet Lands",
		-- Green Fields' zombies until Wet Lands gets its own.
		Waves = {
			--[[{ Enemies = { { Type = "SmallZombie", Count = 2 }, { Type = "Zombie", Count = 3 } } },
			{ Enemies = { { Type = "SmallZombie", Count = 3 }, { Type = "Zombie", Count = 4 } }, Boss = "BogBloater" },]]
			 { Enemies = {}, Boss = "BogBloater" },

		},
	},
	SandLands = {
		DisplayName = "Sand Lands",
		Waves = {
			{ Enemies = { { Type = "TestZombie", Count = 6 } } },
			{ Enemies = { { Type = "TestZombie", Count = 8 } } },
			{ Enemies = { { Type = "TestZombie", Count = 8 } }, Boss = "TestZombieBoss" },
		},
	}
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
