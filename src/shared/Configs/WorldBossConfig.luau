local WorldBossConfig = {}

-- Seconds between one fight ending and the next warning, picked at random
-- between the two.
WorldBossConfig.MIN_INTERVAL = 5 --300
WorldBossConfig.MAX_INTERVAL = 10--600
-- Replaces the interval above in Studio when set, to test the schedule
-- without waiting minutes.
WorldBossConfig.STUDIO_INTERVAL = nil :: number?

-- The countdown shown to everyone before the boss spawns. Joining is open
-- from here until the boss is dead or gone.
WorldBossConfig.WARNING_TIME = 5
-- The boss rises out of the ground and can't be hurt yet.
WorldBossConfig.INTRO_TIME = 3
-- The boss escapes if it's still alive this long after the intro.
WorldBossConfig.FIGHT_TIME = 180
-- How long the defeat or escape moment lasts before everyone is sent back.
WorldBossConfig.END_TIME = 5

WorldBossConfig.LEADERBOARD_SIZE = 5
WorldBossConfig.LEADERBOARD_INTERVAL = 1

-- Extra studs the server allows between a player and the boss on top of the
-- swing's Range, for latency and both of them moving.
WorldBossConfig.RANGE_TOLERANCE = 6

-- The boss's AI and its attacks run this many times a second.
WorldBossConfig.TICK_RATE = 15

export type Attack = {
	-- "Swipe": a box in front of the boss. "Slam": a circle around it.
	Kind: "Swipe" | "Slam",
	-- Seconds the telegraph shows before the attack lands.
	Windup: number,
	Damage: number,
	-- Swipe: a box Width wide that runs from the boss's centre to Length studs
	-- past its front edge, so there's no safe spot underneath the boss.
	Width: number?,
	Length: number?,
	-- Slam: radius of the circle, from the boss's centre.
	Radius: number?,
	KnockbackForce: number,
	KnockbackUp: number,
	StunDuration: number,
	-- Sound name (or "Folder/Name" path) under SoundService.SFX played when the
	-- attack lands, for participants within JUICE.IMPACT_RANGE. A table picks
	-- one at random, never the same twice in a row.
	Sound: (string | { string })?,
	-- Screen shake when it lands, at the impact point; fades to nothing at
	-- JUICE.IMPACT_RANGE.
	ImpactShake: number,
	-- The dust burst where it lands.
	ImpactDust: { Count: number, Speed: number, Size: number },
}

-- HUD.BossAriveTimer, shown to everyone at all times, per phase. {time}
-- becomes the time left, e.g. "4 mins 49 secs": until the boss arrives while
-- it's coming, until it escapes while it's here.
WorldBossConfig.COUNTDOWN_TEXT = {
	Idle = "Boss in {time}",
	Warning = "Boss in {time}",
	Intro = "Escapes in {time}",
	Fighting = "Escapes in {time}",
	Defeated = "Boss defeated!",
	Escaped = "Boss escaped!",
}

-- Colour of the attack telegraphs on the arena floor.
WorldBossConfig.TELEGRAPH_COLOR = Color3.fromRGB(255, 50, 40)

-- An attack hits a player only if the floor under them is on its telegraph,
-- more than this many studs in from the edge. The server sees each player's
-- position a moment late, so without this a player who visibly stepped off
-- just in time could still be hit.
WorldBossConfig.TELEGRAPH_EDGE_GRACE = 1

-- The fight's juice, all local to each client.
WorldBossConfig.JUICE = {
	-- Participants within this many studs of an attack's impact feel it.
	IMPACT_RANGE = 45,
	IMPACT_DUST_COLOR = Color3.fromRGB(150, 130, 110),
	-- The boss flashes white when its health drops, at most this often,
	-- starting at HIT_FLASH_TRANSPARENCY and fading over HIT_FLASH_DURATION.
	HIT_FLASH_INTERVAL = 0.08,
	HIT_FLASH_DURATION = 0.14,
	HIT_FLASH_TRANSPARENCY = 0.2,
	INTRO_SHAKE = 0.5,
	DEATH_SHAKE = 1,
	DEATH_HIT_STOP = 0.2,
	-- Seconds its white flash takes to fade as it dies.
	DEATH_FLASH_TIME = 0.8,

	-- The HUD (StarterGui.HUD.WorldBoss). The health bar's fill drops over
	-- HEALTH_FILL_TIME; the pale trail behind it waits HEALTH_TRAIL_DELAY and
	-- then catches up over HEALTH_TRAIL_TIME, so each chunk of damage shows.
	HEALTH_FILL_TIME = 0.08,
	HEALTH_TRAIL_TIME = 0.5,
	HEALTH_TRAIL_DELAY = 0.25,
	-- How long the result banner takes to pop in.
	RESULT_POP_TIME = 0.35,
	-- Sounds under SoundService.SFX.
	BUTTON_SOUND = "Click",
	DEFEATED_SOUND = "Win",
}

WorldBossConfig.Boss = {
	Name = "Kraken King",
	-- Model name under ReplicatedStorage.Shared.Assets.Bosses. Its PrimaryPart
	-- must be unanchored with the rest of the body welded to it.
	Model = "Kraken",
	MaxHealth = 500,
	WalkAnimation = "KrakenRun",
	WalkSpeed = 10,
	-- Stops walking once its edge is this close to its target.
	StopDistance = 3,
	-- Seconds between the end of one attack and the start of the next.
	AttackInterval = 1.8,
	-- Chance to pick Slam over Swipe when only one player is inside Slam's
	-- radius (with two or more, it always slams).
	SlamChance = 0.35,
	-- Sounds under SoundService.SFX, same rules as an attack's Sound. The intro
	-- sound plays for participants as the boss rises; the death sound as it dies.
	IntroSound = "Boss Stomp",
	DeathSound = "EggExplosion",
	-- The particle bursts the boss breaks into when it dies.
	DeathColor = Color3.fromRGB(120, 200, 90),
	Attacks = {
		Swipe = {
			Kind = "Swipe",
			Windup = 0.7,
			Damage = 20,
			Width = 16,
			Length = 16,
			KnockbackForce = 70,
			KnockbackUp = 15,
			StunDuration = 0.4,
			Sound = "GroundSmash",
			ImpactShake = 0.45,
			ImpactDust = { Count = 25, Speed = 25, Size = 2 },
		},
		Slam = {
			Kind = "Slam",
			Windup = 1.3,
			Damage = 35,
			Radius = 22,
			KnockbackForce = 110,
			KnockbackUp = 40,
			StunDuration = 0.8,
			Sound = "GroundSmash",
			ImpactShake = 0.8,
			ImpactDust = { Count = 60, Speed = 45, Size = 3 },
		},
	} :: { [string]: Attack },
}

return WorldBossConfig
