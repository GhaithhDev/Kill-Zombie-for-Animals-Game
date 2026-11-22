--[[
	BadgesConfig

	Roblox badges (BadgesService): one for beating each biome's boss (its last
	stage cleared while standing in it; Green Fields' Undead Scarecrow is the
	guided first run's last step) and one for defeating a world boss.

	Each id is a badge created in Creator Hub (the game > Engagement >
	Badges; Roblox gives a few free badge creations a day). A 0 is skipped, so
	the code can ship before every badge exists.
]]

local BadgesConfig = {}

-- By biome name (AreasConfig.Biomes).
BadgesConfig.Bosses = {
	GreenFields = 0,
	WetLands = 0,
	SandLands = 0,
	WildWoods = 0,
	FrozenLands = 0,
	LavaLands = 0,
	OceanDepths = 0,
	AncientLands = 0,
	CosmicLands = 0,
	CherryBlossom = 0,
	["Enchanted Mushroom Forest"] = 0,
	["Stormpeak Highlands"] = 0,
} :: { [string]: number }

BadgesConfig.WorldBoss = 0

return BadgesConfig
