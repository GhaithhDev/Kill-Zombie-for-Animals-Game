--[[
	WorldBossConfig

	The server-wide boss fight (WorldBossService). On a timer a join window
	opens; when it closes, one boss is picked from Pool, its arena is loaded
	from ServerStorage.ServerAssets.BossArenas, and everyone who joined watches it make
	its entrance. It starts shielded behind its Objective (the Cagebreaker's:
	rescue the animals caged round the arena); once that's done the shield
	drops and it can be hurt. It's fought on the same enemy engine as the
	area bosses (EncounterService), so its attacks are ordinary
	EnemiesConfig attacks.

	A boss here names its enemy (EnemiesConfig), its arena, its intro, its
	objective and its look. To add a boss: an EnemiesConfig entry, an arena
	Model in ServerStorage.ServerAssets.BossArenas, a Bosses entry here and its key in
	Pool.
]]

local WorldBossConfig = {}

-- Seconds between one fight ending and the next join window, picked at
-- random between the two.
WorldBossConfig.MIN_INTERVAL = 300
WorldBossConfig.MAX_INTERVAL = 600
-- Replaces the interval above in Studio when set, to test the schedule
-- without waiting minutes.
WorldBossConfig.STUDIO_INTERVAL = nil :: number?

-- Seconds the join window stays open (the Warning phase). Joining is only
-- possible inside it; the intro starts when it closes, or the fight is
-- skipped if nobody joined.
WorldBossConfig.WARNING_TIME = 10
-- How long the defeat or escape moment lasts before everyone is sent back.
WorldBossConfig.END_TIME = 6

-- The bosses a fight picks from, at random, by their key in Bosses.
WorldBossConfig.Pool = { "Cagebreaker" }

-- Boss Tokens (BossShopConfig) each player earns as a fight ends
-- (WorldBossRewards): PARTICIPATION for taking part, DAMAGE_SHARE split by
-- each player's share of all the damage players dealt the boss, PER_RESCUE
-- per animal freed and PER_KILL per enemy killed (minions and the boss),
-- all times ESCAPED_SHARE if the boss got away. Rounded.
WorldBossConfig.REWARDS = {
	PARTICIPATION = 10,
	DAMAGE_SHARE = 60,
	PER_RESCUE = 8,
	PER_KILL = 2,
	-- The most tokens kills can add (before ESCAPED_SHARE), so farming the
	-- minions while stalling the boss doesn't beat killing it quickly.
	MAX_KILL_TOKENS = 30,
	ESCAPED_SHARE = 0.4,
}
-- Seconds after the fight ends that the results screen opens (the
-- Defeated/Escaped banner shows first).
WorldBossConfig.RESULTS_DELAY = 1.5
-- Seconds between checks while the results wait for the death popup to close.
WorldBossConfig.RESULTS_WAIT_STEP = 0.25
-- The results screen (Main.Frames.BossResults, WorldBossResultsController).
WorldBossConfig.RESULTS = {
	TITLES = { Defeated = "BOSS DEFEATED!", Escaped = "THE BOSS ESCAPED" },
	-- {amount} counts up from 0 over COUNT_TIME seconds; {currency} is
	-- BossShopConfig.CURRENCY_NAME.
	EARNED_TEXT = "You earned +{amount} {currency}!",
	COUNT_TIME = 0.8,
	-- The local player's row's background.
	MY_ROW_COLOR = Color3.fromRGB(120, 80, 20),
	-- Rows go by damage to the boss; each reads its place (RANK_TEXT, {rank})
	-- or NO_RANK_TEXT for a player who did none.
	RANK_TEXT = "#{rank}",
	NO_RANK_TEXT = "–",
	-- The TopDamage card over the list: the player who did the most damage
	-- (their headshot) or, tied or with none done, its Emblem instead.
	-- {name}, {count} and {damage} are filled in.
	TOP_DAMAGE = {
		CAPTION = "TOP DAMAGE",
		CAPTION_NONE = "BOSS DAMAGE",
		WINNER = "{name}",
		TIED = "{count} players tied for first",
		NONE = "No boss damage dealt",
		TOTAL = "{damage} DMG",
		-- Square headshot size in pixels (Roblox offers 48, 60, 150, 420).
		HEADSHOT_SIZE = 150,
	},
	-- Under SoundService.SFX, as it opens.
	SOUND = "Win",
}
-- How often (seconds) the boss's health is copied to WorldBossState for the HUD.
WorldBossConfig.HEALTH_INTERVAL = 0.1

export type Shot = {
	-- Seconds from the intro's start this shot begins; it runs until the next
	-- one (the last until Intro.CameraTime).
	At: number,
	-- Where the camera is and what it looks at, in studs from the arena's
	-- BossSpawn: X to its right, Y up, Z toward the players' side (the way it
	-- faces). It moves from From to To over the shot.
	FromEye: Vector3,
	FromLook: Vector3,
	ToEye: Vector3,
	ToLook: Vector3,
}

export type Boss = {
	-- Shown on the HUD and the intro's title.
	Name: string,
	-- Its EnemiesConfig entry.
	Enemy: string,
	-- The Model under ServerStorage.ServerAssets.BossArenas it fights in. It holds a
	-- Bounds part (the fight's box: an invisible part whose bottom is the
	-- floor), a BossSpawn part (facing the players), a PlayerSpawn part
	-- (joiners land on it) and whatever its objective needs (CageSpots).
	Arena: string,
	-- Its health goes up by this share of its EnemiesConfig MaxHealth for
	-- every player in the fight past the first.
	HealthPerExtraMember: number,
	-- Seconds after the intro it escapes if it's still alive.
	FightTime: number,
	-- Its EnemiesConfig attack that plays as it arrives (an Entrance).
	EntranceAttack: string,
	Intro: {
		-- Seconds the intro lasts (the Intro phase); the boss fights after it.
		Time: number,
		-- Seconds the cutscene's camera runs before easing back to the player
		-- over ReturnTime.
		CameraTime: number,
		ReturnTime: number,
		Shots: { Shot },
		-- Main.BossIntroTitle's texts, shown at TitleAt for TitleTime.
		Title: string,
		Subtitle: string,
		TitleAt: number,
		TitleTime: number,
	},
	-- What has to happen before it can be hurt (a module under
	-- server/Combat/WorldBossObjectives), and its settings.
	Objective: string?,
	Rescue: any?,
	-- Particle colour of its death burst, and its death sound under
	-- SoundService.SFX.
	DeathColor: Color3,
	DeathSound: string,
}

WorldBossConfig.Bosses = {
	Cagebreaker = {
		Name = "Cagebreaker",
		Enemy = "Cagebreaker",
		Arena = "Cagebreaker arena",
		HealthPerExtraMember = 0.6,
		FightTime = 300,
		EntranceAttack = "Entrance",
		-- Its Entrance lands 1.6s in and slams at 2.2s; the cutscene watches.
		Intro = {
			Time = 6,
			CameraTime = 5.2,
			ReturnTime = 0.6,
			Shots = {
				-- Low by the players, looking up as it falls out of the sky.
				{ At = 0, FromEye = Vector3.new(14, 5, 48), FromLook = Vector3.new(0, 70, 0), ToEye = Vector3.new(12, 6, 44), ToLook = Vector3.new(0, 8, 0) },
				-- Close on it as it lands and slams its cage down.
				{ At = 1.7, FromEye = Vector3.new(0, 9, 34), FromLook = Vector3.new(0, 11, 0), ToEye = Vector3.new(0, 11, 26), ToLook = Vector3.new(0, 13, 0) },
				-- Sliding round it for the title.
				{ At = 3.3, FromEye = Vector3.new(-18, 8, 28), FromLook = Vector3.new(0, 12, 0), ToEye = Vector3.new(16, 9, 28), ToLook = Vector3.new(0, 12, 0) },
			},
			Title = "THE CAGEBREAKER",
			Subtitle = "Free the caged animals to break his shield!",
			TitleAt = 2.3,
			TitleTime = 2.6,
		},
		Objective = "Rescue",
		-- Rescue the animals (WorldBoss/Objectives/Rescue): a cage at every
		-- part in the arena's CageSpots folder, each holding one of Animals
		-- (picked at random) at Size, drawing a beam into the boss. Picking a
		-- cage's lock (LockpickConfig kind Lock) frees its animal into the
		-- picker's inventory. With every cage open the shield drops.
		Rescue = {
			-- Shared.Assets.BossAttacks.<AssetFolder>.<CageAsset>: a Model
			-- pivoted at its floor, tagged LockedCage, with Body, Door, Lock,
			-- LockBroken, a PromptPoint with the ProximityPrompt, an AnimalSpot
			-- Attachment (where the animal stands) and a DrainBeam Beam from its
			-- BeamStart Attachment (to the boss, set by each client).
			AssetFolder = "Cagebreaker",
			CageAsset = "RescueCage",
			Animals = { "Chicken", "Pipi Avocado", "Pipi Kiwi", "CapyBara", "Raccoon" },
			Size = "Small",
			Lock = "RescueCage",
			-- The animal is shrunk, if it must be, to fit this many studs across
			-- (its widest side) inside the cage.
			FitSize = 4.5,
			-- Seconds an opened cage stays (its door swinging open, the animal
			-- leaving, then fading: TrapConfig.OPEN.FADE_DELAY + FADE_TIME)
			-- before it's removed. It counts as freed at once.
			CleanupTime = 1.8,
		},
		DeathColor = Color3.fromRGB(150, 120, 90),
		DeathSound = "Explosion",
	},
} :: { [string]: Boss }

-- The boss's attachment the drain beams end on (a client sets each cage's
-- DrainBeam.Attachment1 to it). Searched for in the boss model; without one
-- they end on its root.
WorldBossConfig.BEAM_TARGET = "PowerIn"

-- The objective's texts (HUD.WorldBoss.Objective).
WorldBossConfig.OBJECTIVE = {
	-- While cages are left; {done} and {total} count them.
	RESCUE_TEXT = "Free the animals to break the shield!  {done}/{total}",
	-- Once the shield is down.
	ATTACK_TEXT = "The shield is down! ATTACK!",
	-- Toast to everyone in the fight when a cage opens.
	RESCUED_TOAST = "{name} freed a {animal}!",
	-- Toast to the rescuer.
	RESCUED_YOU = "You freed a {animal}! It's in your backpack.",
}

-- While the boss is shielded, an arrow (ObjectiveIndicator) and a beam from
-- the character (Shared.Assets.Tutorial.TutorialBeam) point each fighter at
-- the nearest cage still locked (RescuePointerController). Hidden while
-- picking a lock or trapped.
WorldBossConfig.RESCUE_POINTER = {
	-- Seconds between re-picking the nearest cage.
	REFRESH_INTERVAL = 0.2,
	-- A cage this much nearer than the one pointed at takes over (studs), so
	-- the arrow doesn't flick between two cages at the same distance.
	SWITCH_MARGIN = 4,
	-- Text by the arrow ("" for none), and the colour of the arrow and its box.
	LABEL = "Free me!",
	COLOR = Color3.fromRGB(90, 220, 255),
	-- Hide the beam within this many studs of the cage (the arrow stays).
	BEAM_HIDE_DISTANCE = 10,
}

-- HUD.TopCenter.WorldBossTimer.Countdown, the label at the top middle, per
-- phase. {time} becomes the time until the join window opens, e.g. "4:35";
-- {bossFight} becomes BOSS_FIGHT_WORDS in BOSS_FIGHT_COLOR. A phase with no
-- text (Warning, when the Join button shows instead) hides the whole row. It's
-- also hidden while the player is in an area fight or in the world boss fight.
WorldBossConfig.COUNTDOWN_TEXT = {
	Idle = "Next {bossFight} in: {time}",
	Intro = "{bossFight} in progress!",
	Fighting = "{bossFight} in progress!",
	Defeated = "Boss defeated!",
	Escaped = "Boss escaped!",
}
-- Seconds between updates of the countdown texts (this row, the Invite's
-- status and the in-fight timer).
WorldBossConfig.COUNTDOWN_REFRESH = 0.2
WorldBossConfig.BOSS_FIGHT_WORDS = "BOSS FIGHT"
WorldBossConfig.BOSS_FIGHT_COLOR = Color3.fromRGB(170, 40, 255)

-- The Skip button beside the countdown (WorldBossTimer.Skip), shown only
-- while it counts down (Idle). It sells MonetizationConfig.DevProducts.
-- SkipBossWait, which opens the join window for the whole server at once.
-- Its Main.Price reads PRICE_TEXT ({price}: the product's Robux price); the
-- price and Robux icon hide until the price is looked up (and in Studio while
-- the product is 0, where skipping is free).
WorldBossConfig.SKIP = {
	PRICE_TEXT = "{price}",
	-- Toasts.
	SKIPPED_ALL = "{name} skipped the wait! The boss fight is starting!",
	-- Bought while a fight was already coming or running (someone else got
	-- there first): the next wait is skipped instead.
	QUEUED = "A boss fight is already on! The next wait will be skipped.",
	NOT_NOW = "The boss fight is already starting!",
	UNAVAILABLE = "Skipping isn't available right now.",
}

-- HUD.TopCenter.Invite.Status during the join window; {time} is the time
-- left to join, e.g. "0:08".
WorldBossConfig.INVITE_STATUS_TEXT = "Join now! Starts in {time}"
-- HUD.WorldBoss.BossBar.Timer for players who joined and are waiting in the
-- arena for the window to close; {time} as above.
WorldBossConfig.WAITING_TIMER_TEXT = "Starts in {time}"
-- Toast for a Join press outside the join window.
WorldBossConfig.JOIN_CLOSED_TEXT = "The boss fight can only be joined just before it starts!"
-- Studs above the hub's Go Home spot a participant who gave up after dying
-- is put down.
WorldBossConfig.HUB_LIFT = 3
-- Joined players land on the arena's PlayerSpawn in a row across it, this
-- many studs apart (the first in the middle, then right, left, ...), all
-- facing the BossSpawn, and the camera swings round behind them.
WorldBossConfig.PLAYER_SPACING = 6
-- Toast for Studio's B key while a fight is already on.
WorldBossConfig.ALREADY_RUNNING_TEXT = "A boss fight is already running"
-- Toast for a Join press while the player's character is dead.
WorldBossConfig.JOIN_DEAD_TEXT = "You can't join the boss fight while you're dead!"
-- Seconds a player must wait between Join and Leave presses (each one
-- teleports them on the server).
WorldBossConfig.REQUEST_COOLDOWN = 0.75

-- The fight's juice, all local to each client.
WorldBossConfig.JUICE = {
	-- The shield round the boss while its objective is on
	-- (Shared.Assets.Effects.BossShield: a sphere part, scaled to SHIELD_SCALE
	-- times the boss's size), and its break: a white flash of the boss over
	-- SHIELD_BREAK_FLASH seconds, SHIELD_BREAK_PARTICLES sparks of
	-- SHIELD_COLOR, a shake, the camera pushed SHIELD_BREAK_PUSH studs, and
	-- SHIELD_BREAK_SOUND under SoundService.SFX.
	SHIELD_SCALE = 1.25,
	SHIELD_COLOR = Color3.fromRGB(255, 170, 60),
	SHIELD_PULSE = 0.04,
	SHIELD_PULSE_SPEED = 3,
	SHIELD_BREAK_FLASH = 0.6,
	SHIELD_BREAK_PARTICLES = 80,
	SHIELD_BREAK_SHAKE = 1,
	SHIELD_BREAK_PUSH = 2,
	-- Seconds the push takes to go in, hold and ease back.
	SHIELD_BREAK_PUSH_TIMES = { In = 0.05, Hold = 0.1, Out = 0.4 },
	SHIELD_BREAK_SOUND = "Cage/Break",
	-- The drain beams flicker their width by BEAM_FLICKER of itself,
	-- BEAM_FLICKER_SPEED times a second.
	BEAM_FLICKER = 0.25,
	BEAM_FLICKER_SPEED = 9,
	-- A freed animal pops out of its cage and homes into its rescuer
	-- (Juice/Homing, settings as CagesConfig.OPEN.FLIGHT).
	RESCUE_SOUND = "Cage/Fly",
	ARRIVE_SOUND = "Cage/Arrive",
	-- The intro title pops from TITLE_POP_FROM over TITLE_POP_TIME, then
	-- fades over TITLE_FADE_TIME.
	TITLE_POP_FROM = 0.4,
	TITLE_POP_TIME = 0.35,
	TITLE_FADE_TIME = 0.4,
	TITLE_SOUND = "Boss Stomp",

	DEATH_SHAKE = 1,
	DEATH_HIT_STOP = 0.2,

	-- The HUD (StarterGui.HUD.WorldBoss). The health bar's fill drops over
	-- HEALTH_FILL_TIME; the pale trail behind it waits HEALTH_TRAIL_DELAY and
	-- then catches up over HEALTH_TRAIL_TIME, so each chunk of damage shows.
	HEALTH_FILL_TIME = 0.08,
	HEALTH_TRAIL_TIME = 0.5,
	HEALTH_TRAIL_DELAY = 0.25,
	-- The bar's fill colour while the boss is shielded (its own colour
	-- otherwise).
	SHIELDED_BAR_COLOR = Color3.fromRGB(255, 170, 60),
	-- How long the result banner takes to pop in.
	RESULT_POP_TIME = 0.35,
	-- The objective line pops by OBJECTIVE_POP (from 1 + it) when it changes.
	OBJECTIVE_POP = 0.25,
	OBJECTIVE_POP_TIME = 0.3,
	-- The join window's Invite and the top-middle timer pop in from this
	-- share of their size over INVITE_POP_TIME seconds (HUD.TopCenter.Encounter slides
	-- down with the Invite as it grows).
	INVITE_POP_FROM = 0.5,
	INVITE_POP_TIME = 0.35,
	-- Sounds under SoundService.SFX.
	BUTTON_SOUND = "Click",
	DEFEATED_SOUND = "Win",
}

-- Picks the next fight's boss key from Pool.
function WorldBossConfig.PickBoss(): string
	return WorldBossConfig.Pool[math.random(#WorldBossConfig.Pool)]
end

-- A missing boss or a pool naming nothing would only break when a fight
-- starts, minutes in; stop the game at load instead.
for _, key in WorldBossConfig.Pool do
	if not WorldBossConfig.Bosses[key] then
		error(`WorldBossConfig.Pool: "{key}" isn't in WorldBossConfig.Bosses`)
	end
end

return WorldBossConfig
