local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EnemiesConfig = require(ReplicatedStorage.Shared.Configs.EnemiesConfig)
local WeaponsConfig = require(ReplicatedStorage.Shared.Configs.WeaponsConfig)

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
	-- Shown on the HUD ("Green Fields II").
	DisplayName: string,
	-- The Biomes entry it's a stage of.
	Biome: string,
	-- 1 to STAGE_COUNT.
	Stage: number,
	-- Played in order; the area is cleared when the last one ends.
	Waves: { Wave },
	-- RareOdds of the cages its clear drops (nil = none).
	CageRareOdds: number?,
	-- The WeaponsConfig id this stage is balanced for (Biome.Weapons).
	RecommendedWeapon: string,
}

-- One map area ("biome") is played as STAGE_COUNT stages in a row, each its
-- own box in Workspace.Functional.Areas named "<Biome>_<n>" (StageKey). The
-- biome is what animals, the Index and the progress-scaled rewards go by;
-- the stage is what has a fight, a wall and an unlock.
AreasConfig.STAGE_COUNT = 3
-- Shown after the biome's name on the HUD, the banners and the unlock toast.
AreasConfig.STAGE_NUMERALS = { "I", "II", "III" }
-- RareOdds (AnimalsConfig.RollAnimal) of the cages the last stage drops: how
-- many times likelier the biome's rarest animals are. 1 = no extra luck.
AreasConfig.LAST_STAGE_RARE_ODDS = 3

export type Stage = {
	-- One wave per stage: its enemies, then its boss, if any.
	Enemies: { EnemyGroup },
	Boss: string?,
}

export type Biome = {
	-- The Workspace.Map.Areas folder prefix, AnimalsConfig.Pets' Area and the
	-- Index biome.
	Name: string,
	DisplayName: string,
	-- Played in order, STAGE_COUNT of them.
	Stages: { Stage },
	-- WeaponsConfig ids made for this biome, weakest first (one or two). The
	-- first is recommended for its first stage, the last for the rest
	-- (Area.RecommendedWeapon, the popup as a fight starts).
	Weapons: { string },
	-- Studs past each stage's far edge to its Go Home pad, when something
	-- stands at GO_HOME.EDGE_OFFSET in this biome. Default EDGE_OFFSET.
	GoHomeEdgeOffset: number?,
}

local function group(enemyType: string, count: number): EnemyGroup
	return { Type = enemyType, Count = count }
end

-- A stage II wave: each zombie swapped for its tougher version, which has one
-- more special attack (EnemiesConfig.StageTwo; exploders stay as they are).
local function stageTwo(enemies: { EnemyGroup }): { EnemyGroup }
	local out = {}
	for _, entry in enemies do
		table.insert(out, group(EnemiesConfig.StageTwo(entry.Type), entry.Count))
	end
	return out
end

-- The usual biome: a wave of its zombie with an exploder, a bigger one with
-- `exploders` of them (default 1), then its boss alone.
local function bossStages(zombie: string, exploder: string, boss: string, exploders: number?): { Stage }
	return {
		{ Enemies = { group(zombie, 6), group(exploder, 1) } },
		{ Enemies = stageTwo({ group(zombie, 10), group(exploder, exploders or 1) }) },
		{ Enemies = {}, Boss = boss },
	}
end

-- In the order they're played along the path.
AreasConfig.Biomes = {
	{
		Name = "GreenFields",
		DisplayName = "Green Fields",
		Stages = {
			{ Enemies = { group("SmallFieldZombie", 1), group("FieldZombie", 3) } },
			{ Enemies = stageTwo({ group("SmallFieldZombie", 2), group("FieldZombie", 5), group("FieldExploder", 1) }) },
			{ Enemies = {}, Boss = "UndeadScarecrow" },
		},
		Weapons = { "Sword", "Katana" },
	},
	{
		Name = "WetLands",
		DisplayName = "Wet Lands",
		Stages = {
			{ Enemies = { group("SmallMarshZombie", 2), group("MarshZombie", 3) } },
			{ Enemies = stageTwo({ group("SmallMarshZombie", 3), group("MarshZombie", 6), group("MarshExploder", 1) }) },
			{ Enemies = {}, Boss = "Swampjaw" },
		},
		Weapons = { "Greatsword", "Pistol" },
	},
	{ Name = "SandLands", DisplayName = "Sand Lands", Stages = bossStages("Mummy", "MummyExploder", "PharaohMummy"), Weapons = { "SubmachineGun", "Rifle" } },
	{ Name = "WildWoods", DisplayName = "Wild Woods", Stages = bossStages("FeralVineZombie", "FeralVineExploder", "Thornstalker"), Weapons = { "Shotgun" } },
	{ Name = "FrozenLands", DisplayName = "Frozen Lands", Stages = bossStages("FrozenWalker", "FrozenExploder", "UndeadYeti"), Weapons = { "Minigun", "FreezeGun" } },
	{ Name = "LavaLands", DisplayName = "Lava Lands", Stages = bossStages("MagmaGhoul", "MagmaExploder", "MoltenColossus", 2), Weapons = { "GrenadeLauncher" } },
	{ Name = "OceanDepths", DisplayName = "Ocean Depths", Stages = bossStages("DrownedSailor", "DrownedExploder", "SunkenCaptain", 2), Weapons = { "Flamethrower", "HarpoonGun" } },
	{ Name = "AncientLands", DisplayName = "Ancient Lands", Stages = bossStages("Skeleton", "SkeletonExploder", "FossilWarden", 2), Weapons = { "RocketLauncher" } },
	{ Name = "CosmicLands", DisplayName = "Cosmic Lands", Stages = bossStages("CosmicZombie", "CosmicExploder", "CosmicBehemoth", 2), Weapons = { "LaserRifle" } },
	{ Name = "CherryBlossom", DisplayName = "Cherry Blossom", Stages = bossStages("BlossomZombie", "BlossomExploder", "BlossomColossus", 2), Weapons = { "TeslaGun" } },
	{ Name = "Enchanted Mushroom Forest", DisplayName = "Enchanted Mushroom Forest", Stages = bossStages("MushroomZombie", "MushroomExploder", "Moldmaw", 2), Weapons = { "PlasmaCannon" } },
	{
		Name = "Stormpeak Highlands",
		DisplayName = "Stormpeak Highlands",
		Stages = bossStages("StormZombie", "StormExploder", "ThunderColossus", 2),
		Weapons = { "ApocalypseMinigun" },
	},
} :: { Biome }

function AreasConfig.StageKey(biome: string, stage: number): string
	return `{biome}_{stage}`
end

-- Keyed by the name of the stage's box part under Workspace.Functional.Areas.
-- Walking into the box starts a fight there; a box without an entry here is
-- ignored. Built from Biomes.
AreasConfig.Items = {} :: { [string]: Area }

-- Stages open in this order: the first is always open, and clearing one
-- opens the next for the whole party until their run resets (RUN below). A
-- stage missing from this list is always open. Built from Biomes.
AreasConfig.Order = {} :: { string }

for _, biome in AreasConfig.Biomes do
	assert(#biome.Stages == AreasConfig.STAGE_COUNT, `AreasConfig: {biome.Name} needs {AreasConfig.STAGE_COUNT} stages`)
	assert(#biome.Weapons > 0, `AreasConfig: {biome.Name} needs its Weapons`)
	for _, weaponId in biome.Weapons do
		assert(WeaponsConfig.Items[weaponId], `AreasConfig: {biome.Name} names an unknown weapon {weaponId}`)
	end
	for index, stage in biome.Stages do
		local key = AreasConfig.StageKey(biome.Name, index)
		local isLast = index == AreasConfig.STAGE_COUNT
		AreasConfig.Items[key] = {
			DisplayName = `{biome.DisplayName} {AreasConfig.STAGE_NUMERALS[index]}`,
			Biome = biome.Name,
			Stage = index,
			Waves = { { Enemies = stage.Enemies, Boss = stage.Boss } },
			CageRareOdds = if isLast then AreasConfig.LAST_STAGE_RARE_ODDS else nil,
			RecommendedWeapon = if index == 1 then biome.Weapons[1] else biome.Weapons[#biome.Weapons],
		}
		table.insert(AreasConfig.Order, key)
	end
end

-- The biome a stage belongs to (a biome name passes through unchanged).
function AreasConfig.BiomeOf(areaName: string): string
	local item = AreasConfig.Items[areaName]
	return if item then item.Biome else areaName
end

-- The biome's display name, without a stage numeral.
function AreasConfig.BiomeDisplayName(biomeName: string): string
	for _, biome in AreasConfig.Biomes do
		if biome.Name == biomeName then
			return biome.DisplayName
		end
	end
	return biomeName
end

-- The biome's place in Biomes (1 = Green Fields), or nil for an unknown name.
function AreasConfig.BiomeIndex(biomeName: string): number?
	for index, biome in AreasConfig.Biomes do
		if biome.Name == biomeName then
			return index
		end
	end
	return nil
end

-- Biome checkpoints: a run can start at the first stage of any biome up to
-- and including the player's best biome (the biome of the furthest stage
-- they've ever opened, which they opened by beating the boss before it).
-- The server (BattleService) and the Battle panel both ask this.
function AreasConfig.IsCheckpointOpen(bestBiome: string, biomeName: string): boolean
	local target = AreasConfig.BiomeIndex(biomeName)
	local best = AreasConfig.BiomeIndex(bestBiome) or 1
	return target ~= nil and target <= best
end

-- Whether a stage is open on a run that has cleared `cleared` ([stage] =
-- true): the first always is, and each other one once the stage before it is
-- cleared. A stage missing from Order is always open. The server
-- (AreaUnlockService) and each client's walls both ask this.
function AreasConfig.IsOpen(cleared: { [string]: any }, areaName: string): boolean
	local index = table.find(AreasConfig.Order, areaName)
	if not index or index == 1 then
		return true
	end
	return cleared[AreasConfig.Order[index - 1]] ~= nil
end

-- A run is one trip out from the safe zone (AreaRunService). Its cleared
-- stages and open walls last until every party member is back in the safe
-- zone together; then everything locks again.
-- Where a player lands when moved into a stage (the Battle button, the
-- stage warp, the admin panel's Teleport): STAGE_ENTRY.INSET studs in from
-- its box's front (+Z, entrance) face on its middle line, HEIGHT studs over
-- its bottom, facing into it. Far enough in that a boss's knockback doesn't
-- throw them back over the entrance onto the stage before's Go Home pad.
AreasConfig.STAGE_ENTRY = {
	INSET = 35,
	HEIGHT = 4,
	-- Seconds the root stays anchored after landing, so the client has the
	-- floor before it can fall.
	ANCHOR_TIME = 1.5,
	-- Studs between party members landing side by side.
	SPACING = 5,
}

AreasConfig.RUN = {
	-- Under Workspace.Functional: a part, or a folder or model of parts, whose
	-- boxes are the safe zone.
	SAFE_ZONE_NAME = "SafeZone",
	-- Player attribute the server keeps true while the player is home in the
	-- safe zone (AreaRunService), so clients can show hub-only UI (the
	-- Battle button) without reading far parts.
	HOME_ATTRIBUTE = "AtHome",
	-- Toast for every member when a run that cleared something ends. KIND is a
	-- Notify kind.
	RESET_TEXT = "Back home! The areas have reset",
	RESET_KIND = "info",
}

-- The Go Home platform (Assets.GoHomePad) that rises at the far end of every
-- stage the party has cleared on this run. Stepping on it takes that player
-- back to the safe zone (GoHomeService, GoHomePadsController).
AreasConfig.GO_HOME = {
	-- Where the pad's middle stands. Past every stage box's far (-Z) edge is a
	-- 30-stud exit corridor (Map.Areas.<stage>.Walls.ExitWalls, 44 studs wide
	-- inside, centred on the box) leading to the next stage's sign.
	-- EDGE_OFFSET: studs past the box's far edge, into that corridor (20 puts
	-- it near the corridor's far end, by the next stage's sign).
	-- SIDE_OFFSET: studs sideways from the box's centre line, negative to the
	-- left of a player walking on (-13 sits 9 studs in from the corridor's
	-- left wall, off the path, so walking on never steps on it by mistake).
	EDGE_OFFSET = 20,
	SIDE_OFFSET = -13,
	-- Seconds after the clear before the pad rises (the cages drop first), and
	-- how long it takes to pop up to full size.
	APPEAR_DELAY = 2.5,
	APPEAR_TIME = 0.45,
	APPEAR_SOUND = "GoHome/PadAppear",
	-- The pad bobs this many studs up and down, once every BOB_PERIOD seconds,
	-- and turns SPIN_SPEED degrees a second.
	BOB_HEIGHT = 0.25,
	BOB_PERIOD = 2.4,
	-- Studs between the ground under the pad and the pad's bottom at the low
	-- point of its bob. The ground is found by a ray down onto the map from
	-- GROUND_PROBE_UP studs above the box's floor (just over the floor art:
	-- sand and puddles are under 3 studs, so a canopy or arch above is never
	-- taken for ground) to GROUND_PROBE_DOWN below it.
	HOVER_HEIGHT = 0.6,
	GROUND_PROBE_UP = 3,
	GROUND_PROBE_DOWN = 4,
	SPIN_SPEED = 25,
	-- Pads further than this many studs from the camera stop bobbing and
	-- turning (a long run has up to 36), and pick up where they were when it
	-- comes back.
	DRAW_DISTANCE = 300,
	-- A player triggers it by standing within the pad's own radius plus this
	-- many studs, and within TRIGGER_HEIGHT studs above it.
	TRIGGER_MARGIN = 0.5,
	TRIGGER_HEIGHT = 8,
	-- Stepping on it: movement locks, the screen fades to white
	-- (Main.ClearFlash) over FADE_OUT_TIME, the server moves the player, and it
	-- fades back over FADE_IN_TIME once they're more than ARRIVED_DISTANCE studs
	-- from the pad (or after ARRIVE_TIMEOUT seconds, whatever happened).
	FADE_OUT_TIME = 0.35,
	FADE_IN_TIME = 0.5,
	ARRIVED_DISTANCE = 60,
	ARRIVE_TIMEOUT = 4,
	TELEPORT_SOUND = "GoHome/Teleport",
	-- The server only takes a request from a player within this many studs of
	-- the pad (flat), and no more than one per player per COOLDOWN seconds.
	MAX_DISTANCE = 20,
	COOLDOWN = 2,
	-- Where players arrive: Workspace.Functional.<HOME_SPOT_NAME> (a part,
	-- facing its front), this many studs above its middle. Without one, the
	-- place's first SpawnLocation.
	HOME_SPOT_NAME = "GoHomeSpot",
	ARRIVE_HEIGHT = 4,
}

-- Where a stage's Go Home pad stands: at its box's floor height, EDGE_OFFSET
-- (or its biome's GoHomeEdgeOffset) past the far (-Z) edge, in the exit
-- corridor, and SIDE_OFFSET from the centre line. The same on the server and
-- every client.
function AreasConfig.GoHomePadCFrame(areaName: string, boxCFrame: CFrame, boxSize: Vector3): CFrame
	local goHome = AreasConfig.GO_HOME
	local biomeName = AreasConfig.BiomeOf(areaName)
	local edgeOffset = goHome.EDGE_OFFSET
	for _, biome in AreasConfig.Biomes do
		if biome.Name == biomeName and biome.GoHomeEdgeOffset then
			edgeOffset = biome.GoHomeEdgeOffset
		end
	end
	return boxCFrame * CFrame.new(goHome.SIDE_OFFSET, -boxSize.Y / 2, -boxSize.Z / 2 - edgeOffset)
end

-- The NotUnlockedWall (Assets) each player sees in front of every area they
-- haven't unlocked: centred on the area's box, standing on its floor, FRONT_OFFSET
-- studs out from the box's front (+Z) side. The stage before ends in a 30-stud
-- exit corridor right there, so the wall stands across that corridor's
-- entrance (the area's name sign, Map.Areas.<stage>.StageSign, is at the
-- corridor's far end) and is only as wide as the corridor's opening.
AreasConfig.LOCKED_WALL = {
	-- Studs from the box's front edge to the wall's middle: 28.8 puts the
	-- 2-stud wall's front 0.2 inside the corridor's entrance (flush with the
	-- corridor walls' ends, the faces would flicker where its ends tuck in).
	FRONT_OFFSET = 28.8,
	-- Studs across: the exit corridor is 44 wide inside; the extra tucks the
	-- ends into its walls so no gap shows (some boxes sit up to a stud off the
	-- corridor's centre). Never wider than the box.
	WIDTH = 47,
	-- Studs tall, from the floor: just under the top of the corridor walls'
	-- caps (20-stud walls + their leaf, ~23); level with them, the tops flicker.
	HEIGHT = 22.8,
	-- The wall's big line (its SurfaceGui Frame.Label) and the one under it
	-- (Frame.Subtitle). The wall ahead of the stage the player is fighting in
	-- counts down the enemies still alive there (LEFT_TEXT, {count} filled in,
	-- down to 0 while the fight is still on); every other wall says LOCKED_TEXT.
	LOCKED_TEXT = "LOCKED",
	LEFT_TEXT = "{count} LEFT",
	SUBTITLE_TEXT = "CLEAR THE WAVE TO PASS",
	-- Seconds between count updates.
	COUNT_INTERVAL = 0.2,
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
