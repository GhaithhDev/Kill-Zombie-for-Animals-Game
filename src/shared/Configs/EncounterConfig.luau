local EncounterConfig = {}

-- A player counts as inside an area while they stand in it and for this many
-- seconds after they step out, so walking along the border doesn't end the
-- fight. Dying counts as stepping out.
EncounterConfig.PRESENCE_GRACE = 3
-- How often the server checks which area each player is standing in.
EncounterConfig.PRESENCE_INTERVAL = 0.2

-- Every party member inside the area past the first adds this much of an
-- enemy's base health (0.5 = +50% each). Lower it to make parties more
-- rewarding; 1 makes a party exactly as slow per player as playing alone.
EncounterConfig.PARTY_HEALTH_PER_EXTRA_MEMBER = 0.5

-- The server moves every enemy this many times a second and sends their
-- positions to the party.
EncounterConfig.TICK_RATE = 10
-- Clients draw enemies this many seconds in the past, so there is always a
-- position on either side to blend between. Keep it above 1 / TICK_RATE.
EncounterConfig.INTERPOLATION_DELAY = 0.18
-- After a hit-stop, enemy movement catches up at this multiple of normal speed.
EncounterConfig.CATCH_UP_SPEED = 1.6

-- Extra studs the server allows between a player and an enemy on top of the
-- swing's reach, for latency and both of them moving.
EncounterConfig.RANGE_TOLERANCE = 6

-- Seconds from walking in to the first wave, between waves, and from a wave's
-- last enemy dying to its boss appearing.
EncounterConfig.START_DELAY = 1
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

-- HUD.Encounter, shown while the local player counts as inside an area their
-- party is fighting in. {wave}, {waves} and {boss} are filled in.
EncounterConfig.HUD_TEXT = {
	Starting = "Get ready!",
	Wave = "Wave {wave}/{waves}",
	Between = "Wave {wave}/{waves} cleared!",
	BossIncoming = "{boss} is coming!",
	Boss = "Defeat {boss}!",
	Cleared = "Area cleared!",
}
-- How long "Area cleared!" stays up after the last wave.
EncounterConfig.HUD_CLEARED_TIME = 3

-- Toasts for the party member who last stepped out of a fight while nobody
-- else is left in its area: one as they step out and one every second after
-- (COUNTDOWN), then one when the fight resets (RESET). Walking back in stops
-- them. {area} and {seconds} are filled in; KIND is a Notify kind.
EncounterConfig.LEAVE_WARNING = {
	COUNTDOWN_TEXT = "Fight resets in {seconds}s! Go back to {area}",
	COUNTDOWN_KIND = "count",
	RESET_TEXT = "The {area} fight was reset",
	RESET_KIND = "error",
}

-- The fight's juice, all local to each client.
EncounterConfig.JUICE = {
	-- A party member's hit on an enemy flashes it like your own hits do.
	HIT_FLASH_COLOR = Color3.new(1, 1, 1),
	HIT_FLASH_DURATION = 0.14,
	-- An enemy a party member kills bursts like one you kill.
	DEATH_COLOR = Color3.fromRGB(120, 200, 90),
	DEATH_PARTICLES = 24,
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
}

return EncounterConfig
