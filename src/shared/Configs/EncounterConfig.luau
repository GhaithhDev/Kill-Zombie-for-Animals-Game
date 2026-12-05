local EncounterConfig = {}

-- A player counts as inside an area while they stand in it and for this many
-- seconds after they step out, so walking along the border doesn't flicker
-- the enemies' health scaling or cost them the reward. Dying counts as
-- stepping out.
EncounterConfig.PRESENCE_GRACE = 3
-- How often the server checks which area each player is standing in, and
-- whether a party is all back in the safe zone (AreaRunService).
EncounterConfig.PRESENCE_INTERVAL = 0.2
-- Hits only count from players standing in the fight's area, as enemies only
-- attack players standing in it. The server measures where it sees the
-- shooter, which trails their own screen, so it allows this many studs
-- outside the box (someone shooting as they step in isn't refused).
EncounterConfig.ATTACKER_AREA_TOLERANCE = 6
-- With nobody inside, the enemies walk back to the middle of the area. Once
-- none of them moved more than this many studs in a tick, the server stops
-- sending their positions until something changes.
EncounterConfig.REST_SETTLED_DISTANCE = 0.05
-- At most this many regular (non-boss) enemies of a fight are in the middle
-- of a special attack at once (any attack not marked Basic: a pounce, a
-- grab, a howl...), so a crowd takes turns instead of flooding the screen
-- with warnings. SOLO with one player inside, PER_EXTRA_MEMBER more for each
-- further member inside. Basic attacks (the punch) never wait.
-- Seconds after the last enemy's DeathAttack goes off (an exploder's blast)
-- that the wave waits before it's over, so the blast's hits are settled
-- (players' reports and the server's own check) before the fight ends.
EncounterConfig.DEATH_ATTACK_CLEAR_WAIT = 0.6
EncounterConfig.SPECIAL_ATTACK_LIMIT = {
	SOLO = 2,
	PER_EXTRA_MEMBER = 1,
}

-- Every party member inside the area past the first adds this much of an
-- enemy's base health (0.5 = +50% each). Lower it to make parties more
-- rewarding; 1 makes a party exactly as slow per player as playing alone.
EncounterConfig.PARTY_HEALTH_PER_EXTRA_MEMBER = 0.5

-- Studio only: the share of its health a boss drops to when the H test key
-- is pressed (CombatDevController), below its phase 2.
EncounterConfig.DEV_BOSS_HEALTH = 0.45

-- The server moves every enemy this many times a second and sends their
-- positions to the party.
EncounterConfig.TICK_RATE = 10
-- Enemies standing closer than their Separation push apart by this share of
-- the overlap each second. Both of a close pair are pushed, so keep it at or
-- under TICK_RATE / 2, or one step pushes them past the overlap and a group
-- shakes.
EncounterConfig.SEPARATION_RATE = 5
-- Clients draw enemies this many seconds in the past, so there is always a
-- position on either side to blend between. Keep it above 1 / TICK_RATE.
EncounterConfig.INTERPOLATION_DELAY = 0.18
-- A client whose positions arrive later than that (high ping, a slow frame
-- rate) would run past the newest one and see enemies stop and jump, so it
-- draws the whole fight (enemies, attacks, hazards) further back to match.
-- The server takes hazard reports up to HAZARDS.LATE after, and its own
-- clear-hit check waits MAX_EXTRA longer (Hazards/Judge) for them.
EncounterConfig.LATE_SNAPSHOTS = {
	-- How late positions count as arriving is the latest of this many recent
	-- updates (2 seconds at TICK_RATE 10), so one hitch soon passes.
	WINDOW = 20,
	-- Seconds kept spare past the next update being due.
	MARGIN = 0.03,
	-- The most seconds added to INTERPOLATION_DELAY.
	MAX_EXTRA = 0.3,
	-- Seconds of delay added or taken away per second, so enemies only slow
	-- or speed up a little while it changes instead of jumping.
	ADJUST_RATE = 0.25,
}
-- After a hit-stop, enemy movement catches up at this multiple of normal speed.
EncounterConfig.CATCH_UP_SPEED = 1.6

-- Extra studs the server allows between a player and an enemy on top of the
-- swing's reach, for latency and both of them moving.
EncounterConfig.RANGE_TOLERANCE = 6

-- Seconds from walking in to the first wave, between waves, and from a wave's
-- last enemy dying to its boss appearing.
-- 0: the first wave (or a lone boss) spawns the moment a player walks in.
EncounterConfig.START_DELAY = 0

-- Every living party member (wherever they stand) is healed to full health as
-- a fight starts by someone walking in, so a fight never begins half dead from
-- the last one. (A fight restarted by a party change doesn't heal.)
EncounterConfig.FULL_HEAL_ON_START = true
EncounterConfig.WAVE_DELAY = 2.5
EncounterConfig.BOSS_DELAY = 1.5
-- Enemies of one group rise out of the ground this many seconds apart.
EncounterConfig.SPAWN_SPACING = 0.15
-- Enemies spawn at least this far from every party member inside the area,
-- and at least this far in from the area's edge.
EncounterConfig.SPAWN_MIN_DISTANCE = 16
EncounterConfig.SPAWN_EDGE_MARGIN = 6

-- A hit's knockback shows on the attacker's screen at once, before the
-- server's version of it arrives. The predicted shove is held this long, then
-- fades at this rate (per second) as the server's position takes over.
EncounterConfig.KNOCKBACK_PREDICTION_HOLD = 0.35
EncounterConfig.KNOCKBACK_PREDICTION_FADE = 6

-- A hit the server never answers is forgotten after this long.
EncounterConfig.PENDING_HIT_TIMEOUT = 2

-- HUD.TopCenter.Encounter, shown while the local player counts as inside an area their
-- party is fighting in. {wave}, {waves}, {boss} and {left} (the wave's
-- zombies still alive) are filled in.
EncounterConfig.HUD_TEXT = {
	Starting = "Get ready!",
	Wave = "{left} zombies left",
	WaveOneLeft = "1 zombie left",
	-- A wave with no zombies counted yet (they spawn just after it starts).
	WaveStarting = "Wave {wave}/{waves}",
	Between = "Wave {wave}/{waves} cleared!",
	BossIncoming = "{boss} is coming!",
	Boss = "Defeat {boss}!",
	Cleared = "Area cleared!",
}
-- How long "Area cleared!" stays up after the last wave.
EncounterConfig.HUD_CLEARED_TIME = 3
-- Seconds between redraws of the zombies-left count during a wave.
EncounterConfig.HUD_COUNT_INTERVAL = 0.1

-- The fight's juice, all local to each client.
EncounterConfig.JUICE = {
	-- A party member's hit on an enemy flashes it like your own hits do.
	HIT_FLASH_COLOR = Color3.new(1, 1, 1),
	HIT_FLASH_DURATION = 0.14,
	-- An enemy a party member kills bursts like one you kill.
	DEATH_COLOR = Color3.fromRGB(120, 200, 90),
	DEATH_PARTICLES = 24,
	-- Every enemy that dies within DEATH_SOUND_RANGE studs of the local player
	-- squelches: one of these at random (sounds under SoundService.SFX), no
	-- more often than every DEATH_SOUND_GAP seconds, so a blast through a
	-- crowd isn't a wall of noise.
	DEATH_SOUNDS = { "Combat/ZombieDeath1", "Combat/ZombieDeath2" },
	DEATH_SOUND_GAP = 0.08,
	DEATH_SOUND_RANGE = 90,
	-- The HUD's status line pops when it changes.
	STATUS_POP_SCALE = 1.3,
	STATUS_POP_TIME = 0.3,
	HEALTH_FILL_TIME = 0.08,
	-- Sounds under SoundService.SFX.
	WAVE_SOUND = "Info",
	BOSS_SOUND = "Boss Stomp",
	CLEARED_SOUND = "Win",

	-- An enemy plays its WalkAnimation while it moves faster than this (studs
	-- per second) and its IdleAnimation otherwise. Its animations blend in
	-- and out over ANIMATION_FADE_TIME.
	WALK_ANIMATION_MIN_SPEED = 1.5,
	ANIMATION_FADE_TIME = 0.15,

	-- Every hit makes an enemy lean away and squash, then wobble back
	-- (EncounterContext's Enemy:React, from the HitReaction juice and from
	-- teammates' hits). A hit's size is the share of the enemy's max health it
	-- took, times DAMAGE_SCALE, kept between MIN and MAX, times the weapon's
	-- Strength: so every hit shows, and big ones on small enemies show most.
	HIT_REACTION = {
		DAMAGE_SCALE = 4,
		MIN = 0.15,
		MAX = 1,
		-- Degrees per second of lean, and of squash (share of its size per
		-- second), a full-size hit starts.
		LEAN_SPEED = 260,
		SQUASH_SPEED = 1.6,
		-- Never leans or squashes past these (degrees, share of its size).
		MAX_LEAN = 22,
		MAX_SQUASH = 0.12,
		-- The wobble back: how fast it swings (per second) and how quickly it
		-- settles (0 never, 1 without overshooting).
		FREQUENCY = 3.5,
		DAMPING = 0.35,
	},

	-- A kill can fling the corpse instead of popping it (the DeathPop juice's
	-- FlingChance): a copy of it flies off away from the killer, tumbling, then
	-- lands and sinks away. The weapon's DeathPop entry can override SPEED,
	-- LIFT and SPIN (FlingSpeed, FlingLift, FlingSpin).
	FLING = {
		-- Studs per second away from the killer and up, and degrees per second
		-- of tumble.
		SPEED = 32,
		LIFT = 42,
		SPIN = 540,
		-- Studs per second squared pulling it down.
		GRAVITY = 110,
		-- A corpse that hasn't landed by then (off a ledge) sinks anyway.
		MAX_FLIGHT = 2,
		SINK_TIME = 0.6,
		LAUNCH_PARTICLES = 10,
		DUST_COLOR = Color3.fromRGB(196, 178, 140),
		DUST_PARTICLES = 14,
	},

	-- Every kill bursts into glowing orbs that hang for a moment, then fly into
	-- whoever killed it (KillOrbs). Just for show. The ones reaching you chime,
	-- each a little higher than the last while they keep coming.
	ORBS = {
		COUNT = 4,
		BOSS_COUNT = 16,
		COLOR = Color3.fromRGB(110, 255, 160),
		SIZE = 0.55,
		-- The burst: studs per second outward and up, slowed by DRAG (per
		-- second) and pulled down by GRAVITY.
		BURST_SPEED = 18,
		DRAG = 5,
		GRAVITY = 20,
		-- Seconds before they start homing; each orb waits up to HOME_STAGGER
		-- more, so they arrive one after another.
		HANG_TIME = 0.35,
		HOME_STAGGER = 0.25,
		-- Homing speed: starts at HOME_SPEED and gains HOME_ACCELERATION per
		-- second; TURN is how quickly it bends toward the target (per second).
		HOME_SPEED = 20,
		HOME_ACCELERATION = 120,
		TURN = 10,
		-- Collected this close to the player's root, raised by TARGET_HEIGHT.
		PICKUP_RADIUS = 1.5,
		TARGET_HEIGHT = 1,
		-- Gone without being collected after this long.
		MAX_LIFETIME = 3,
		TRAIL_LIFETIME = 0.18,
		-- The chime (a sound under SoundService.SFX) and its pitch: it starts at
		-- PITCH_START, rises PITCH_STEP per orb, tops out at PITCH_MAX, and starts
		-- over after CHAIN_RESET seconds without one.
		SOUND = "Combat/OrbChime",
		PITCH_START = 1,
		PITCH_STEP = 0.06,
		PITCH_MAX = 2,
		CHAIN_RESET = 0.6,
		PICKUP_PARTICLES = 4,
	},

	-- The kill that clears an area (its last wave's boss, or its last enemy):
	-- time slows, the camera pushes in, the screen flashes white
	-- (Main.ClearFlash). When the server confirms the clear, Main.ClearedBanner
	-- slams in with confetti (ClearCelebrationController). Only for players
	-- standing in that area.
	CLEAR = {
		-- JuiceDirector.SlowMo: time runs at SLOW_SCALE for SLOW_HOLD seconds,
		-- then eases back over SLOW_EASE.
		SLOW_SCALE = 0.25,
		SLOW_HOLD = 0.55,
		SLOW_EASE = 0.45,
		-- JuiceDirector.Push: studs the camera moves in, over PUSH_IN, held
		-- PUSH_HOLD, back over PUSH_OUT.
		PUSH = 5,
		PUSH_IN = 0.12,
		PUSH_HOLD = 0.5,
		PUSH_OUT = 0.6,
		SHAKE = 0.5,
		KILL_SOUND = "Boss Stomp",
		FLASH_TRANSPARENCY = 0.35,
		FLASH_FADE = 0.5,
		-- Seconds from the kill before the banner may slam in.
		BANNER_DELAY = 0.6,
		BANNER_TITLE = "AREA CLEARED!",
		-- {area} is filled in.
		BANNER_SUBTITLE = "{area}",
		BANNER_SLAM_SCALE = 2.6,
		BANNER_SLAM_TIME = 0.28,
		BANNER_HOLD = 1.6,
		BANNER_FADE = 0.45,
		BANNER_SHAKE = 0.35,
		BANNER_SOUND = "GroundSmash",
		CONFETTI = true,
	},

	-- The health bar over each area enemy (EnemyHealthBarController). Its look,
	-- size (in studs) and how far away it still shows (MaxDistance) are set on
	-- the template, Assets.BillBoards.<TEMPLATE>.
	HEALTH_BAR = {
		TEMPLATE = "EnemyHealthGui",
		-- Studs between the top of the enemy's model and the middle of the bar.
		HEIGHT_GAP = 0.9,
		-- Bosses show their health on the HUD's boss bar, so they get none here
		-- unless this is true.
		SHOW_ON_BOSSES = false,
		-- The number on the bar. {health} and {max} are filled in, shortened
		-- like 1.2K (NumberFormat.Format).
		TEXT = "{health}",
		-- The fill's colour by the share of health left: red near death,
		-- yellow at half, green at full, blending between them.
		FILL_COLORS = {
			{ Share = 0, Color = Color3.fromRGB(245, 70, 70) },
			{ Share = 0.5, Color = Color3.fromRGB(255, 215, 60) },
			{ Share = 1, Color = Color3.fromRGB(112, 255, 3) },
		},
		-- Seconds it takes to pop in (overshooting) once the enemy has risen and
		-- can be hit, and to pop away when it dies.
		APPEAR_TIME = 0.3,
		DISAPPEAR_TIME = 0.2,
		-- Each hit pops the bar up to POP_SCALE times its size, settling back
		-- over POP_TIME seconds. A hit taking POP_FULL_SHARE of max health (or
		-- more) pops it fully; smaller hits pop less, down to POP_MIN of the
		-- full pop. Hits closer together than POP_MIN_GAP seconds (rapid-fire
		-- guns) don't pop again.
		POP_SCALE = 1.18,
		POP_TIME = 0.2,
		POP_FULL_SHARE = 0.25,
		POP_MIN = 0.35,
		POP_MIN_GAP = 0.12,
		-- The pale trail behind the fill shows what a hit took: it waits
		-- TRAIL_DELAY seconds after the last hit, then slides down to the fill
		-- at TRAIL_SPEED (share of the bar per second).
		TRAIL_DELAY = 0.35,
		TRAIL_SPEED = 1.2,
	},
}

return EncounterConfig
