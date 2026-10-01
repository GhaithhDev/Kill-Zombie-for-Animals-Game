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
			{ Enemies = { { Type = "TestZombie", Count = 4 } } },
			{ Enemies = { { Type = "TestZombie", Count = 6 } }, Boss = "TestZombieBoss" },
		},
	},
	WetLands = {
		DisplayName = "Wet Lands",
		Waves = {
			{ Enemies = { { Type = "TestZombie", Count = 6 } } },
			{ Enemies = { { Type = "TestZombie", Count = 8 } } },
			{ Enemies = { { Type = "TestZombie", Count = 8 } }, Boss = "TestZombieBoss" },
		},
	},
} :: { [string]: Area }

return AreasConfig
