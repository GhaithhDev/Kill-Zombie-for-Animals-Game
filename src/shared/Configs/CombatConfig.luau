local CombatConfig = {}

-- How often the client sends its batched hit records.
CombatConfig.HIT_FLUSH_INTERVAL = 0.1

-- The server's fire-rate budget, in seconds. It refills in real time up to
-- FIRE_BUDGET_MAX and each accepted swing spends its step's Cooldown times
-- COOLDOWN_TOLERANCE, so network jitter never rejects a legit swing while a
-- client swinging faster than allowed runs dry. It belongs to the player, not
-- the weapon, so swapping weapons can't refill it. A swing that costs more
-- than FIRE_BUDGET_MAX raises the cap to its own cost, so slow weapons still
-- work.
CombatConfig.FIRE_BUDGET_MAX = 1.5
CombatConfig.COOLDOWN_TOLERANCE = 0.9

-- A chain goes back to its first step when the next swing starts more than
-- this long after the previous swing's cooldown ended.
CombatConfig.CHAIN_RESET_TIME = 0.6

-- Every swing and impact sound is played at a random speed within this much of
-- normal, so repeated sounds don't feel mechanical.
CombatConfig.SOUND_PITCH_VARIATION = 0.05

-- A newly equipped weapon can't hit anything for this long.
CombatConfig.EQUIP_DELAY = 0.2

-- An enemy can't be damaged until this long after it spawns. The client uses
-- the same window for the rise-out-of-the-ground spawn.
CombatConfig.HITTABLE_AFTER = 0.35

-- How quickly the character turns to face what it's swinging at. Higher is
-- snappier; around 25 turns it most of the way within a couple of frames.
CombatConfig.FACE_TURN_RATE = 25

-- How long a swing's juice keeps running after its hit lands (trail, facing).
CombatConfig.SWING_FOLLOW_THROUGH = 0.12

-- How long a killed enemy stays in the world for its death effects.
CombatConfig.CORPSE_TIME = 0.35

-- Taking damage, from anything (HurtController). Every character that loses
-- health flashes FLASH_COLOR, fading over FLASH_TIME. For the local player the
-- screen's corners (Main.HurtCorners) also flash, from CORNERS_TRANSPARENCY to
-- clear over CORNERS_FADE_TIME, the camera shakes and SOUND plays (a sound
-- under SoundService.SFX).
CombatConfig.HURT = {
	FLASH_COLOR = Color3.fromRGB(255, 40, 40),
	FLASH_TIME = 0.3,
	CORNERS_TRANSPARENCY = 0.2,
	CORNERS_FADE_TIME = 0.5,
	SHAKE = 0.3,
	-- A hit the local player's own client judged (Hazards/LocalJudge) sets
	-- this Player attribute to os.clock(): the feedback plays at once, and
	-- the real health drop within PREDICTED_SUPPRESS seconds plays none.
	PREDICTED_ATTRIBUTE = "PredictedHurtAt",
	PREDICTED_SUPPRESS = 0.7,
	-- Candidates to try are in SFX.PlayerHit: Punch, HitSound (shortest),
	-- BlockHitLarge, ImpactPunch (longest, 1.85s).
	SOUND = "PlayerHit/Punch",
}

-- Enemy attacks' hazards (Shared.Combat.Hazards): each player's own client
-- judges whether it was hit and tells the server, which also catches clear
-- hits nobody reported.
CombatConfig.HAZARDS = {
	-- Client: a player counts as having jumped an "Airborne" hazard if they
	-- left the ground up to AIR_BEFORE seconds before it reached them, or
	-- do within AIR_AFTER seconds after (it waits that long to decide).
	AIR_BEFORE = 0.15,
	AIR_AFTER = 0.08,
	-- Server: a report is taken from EARLY seconds before a hazard starts
	-- until LATE seconds after it ends (plus the clients' drawing delay).
	EARLY = 0.3,
	LATE = 1.5,
	-- Server's own check, for hits nobody reported: the shape shrunk by
	-- CLEAR_MARGIN studs, and the player's report given their ping plus
	-- REPORT_WAIT seconds to arrive (AIRBORNE_WAIT for a jump-to-dodge
	-- hazard, which the server sees late) before it applies the hit itself.
	CLEAR_MARGIN = 2,
	REPORT_WAIT = 0.35,
	AIRBORNE_WAIT = 0.5,
	-- Server: studs above where a player's root rests on the ground (from
	-- a box cast under it; R6 legs allowed for) that count as in the air.
	AIRBORNE_HEIGHT = 1,
	-- Seconds a one-moment hazard (a splash, a fence bursting up) stays
	-- dangerous, so a frame or a tick can't miss it.
	INSTANT = 0.12,
	-- Most reports one player can send a second; more are dropped.
	MAX_REPORTS_PER_SECOND = 20,
	-- A pull (a Knockback with Pull, LocalKnockback.Pull): the shortest it
	-- takes in seconds, so one from close by still reads.
	MIN_PULL_TIME = 0.08,
}

-- Guns (FireModes/Projectile). Every shot is a projectile per pellet that
-- flies from the gun's Muzzle attachment at the weapon's ProjectileSpeed.
CombatConfig.PROJECTILE = {
	-- Studs of forgiveness around a projectile when it checks what it touched.
	HIT_RADIUS = 0.6,
	-- A projectile flies the weapon's Range plus this far, so a target whose
	-- edge is just in Range is still reached.
	EXTRA_DISTANCE = 6,
	-- How it looks (a neon streak); a weapon overrides each with
	-- ProjectileColor, ProjectileWidth and ProjectileLength.
	COLOR = Color3.fromRGB(255, 225, 120),
	WIDTH = 0.2,
	LENGTH = 2.5,
	-- The rope a tethered projectile (a weapon's ReturnSpeed) flies on: its
	-- colour, its width in studs, and how far it droops while paying out, as
	-- a share of its length (it's pulled straight while reeled back in).
	ROPE_COLOR = Color3.fromRGB(170, 140, 95),
	ROPE_WIDTH = 0.08,
	ROPE_SAG = 0.06,
}

-- Explosive guns (FireModes/Explosive): a shell lobbed (a weapon's Gravity)
-- or flown straight at where the target will be, bursting on whatever it
-- touches first and hurting every enemy within the weapon's BlastRadius.
CombatConfig.EXPLOSIVE = {
	-- A lob never lands sooner than this, so a close one still arcs.
	MIN_ARC_TIME = 0.3,
	-- Full damage within this share of BlastRadius from the middle, falling
	-- off evenly to EDGE_DAMAGE (a share of full) at its edge.
	FULL_DAMAGE_SHARE = 0.35,
	EDGE_DAMAGE = 0.5,
	-- Studs the server lets an enemy stand beyond the blast's edge: the client
	-- sees enemies a little in the past, and the hit takes time to arrive.
	BLAST_TOLERANCE = 4,
	-- The burst: its colour, how long it takes to swell and fade, and its sound.
	BLAST_COLOR = Color3.fromRGB(255, 150, 50),
	BLAST_TIME = 0.35,
	BLAST_SOUND = "Explosion",
	-- Seconds between two blast sounds at least, so a rapid-fire gun's bursts
	-- don't pile up into one wall of noise.
	BLAST_SOUND_GAP = 0.15,
	-- The ring on the ground where the local player's shell will land.
	RING_COLOR = Color3.fromRGB(255, 80, 60),
	RING_WIDTH = 0.35,
	RING_TRANSPARENCY = 0.35,
}

-- Chain guns (FireModes/Chain, the Tesla Gun): a bolt that strikes its
-- target and jumps on to the nearest others (the weapon's JumpRange,
-- MaxTargets and JumpFalloff), drawn as jagged lightning (Lightning).
CombatConfig.CHAIN = {
	-- Its first target: with a click or tap, the one nearest that point,
	-- within CLICK_RADIUS studs of it; with R2, the
	-- nearest within AIM_CONE degrees of where the character faces.
	CLICK_RADIUS = 6,
	AIM_CONE = 40,
	-- Studs a teammate's relayed bolt point may lie past the gun's reach.
	PATH_TOLERANCE = 6,
	-- The bolt: a glow round a white-hot core, kinking every JAG_LENGTH
	-- studs up to JAG_OFFSET to the side, for TIME seconds (it flickers to a
	-- new shape halfway, then fades), with a flash of light (LIGHT_RANGE
	-- studs) where it strikes.
	COLOR = Color3.fromRGB(160, 90, 255),
	CORE_COLOR = Color3.fromRGB(240, 230, 255),
	WIDTH = 0.4,
	CORE_WIDTH = 0.14,
	TIME = 0.2,
	JAG_LENGTH = 1.1,
	JAG_OFFSET = 1.0,
	LIGHT_RANGE = 10,
}

-- Freezing (a weapon's Freeze, the Freeze Gun). Its hits chill an area enemy;
-- one chilled by the weapon's Freeze.Share of its max health without a gap
-- longer than CHILL_GAP freezes for Freeze.Duration seconds, then thaws and
-- starts from no chill again.
CombatConfig.FREEZE = {
	CHILL_GAP = 0.5,
	-- The ice crystal (Assets.IceCrystal) clients put around a frozen enemy,
	-- sized from its bounding box as in Build Ladder's guard freeze: Size =
	-- box * CRYSTAL_PADDING, never under CRYSTAL_MIN_SIZE. Unlike there, the
	-- footprint is square (X and Z both the wider of the two): the enemies
	-- here are flat front to back (a Zombie is 4 x 5 x 1), which would make a
	-- slab. The crystal tapers to its tip and its sides, so a wider pad keeps
	-- arms held out inside it.
	CRYSTAL_PADDING = Vector3.new(1.3, 1.2, 1.3),
	CRYSTAL_MIN_SIZE = Vector3.new(3.5, 5, 3.5),
	-- It pops out from the enemy's middle, from POP_START_SCALE of its size
	-- with Back easing, and fades over FADE_TIME when it thaws.
	CRYSTAL_POP_TIME = 0.35,
	CRYSTAL_POP_START_SCALE = 0.05,
	CRYSTAL_FADE_TIME = 0.6,
	-- A frozen enemy that dies shatters: its crystal bursts into this many
	-- shards of this colour.
	SHATTER_COLOR = Color3.fromRGB(180, 230, 255),
	SHATTER_PARTICLES = 30,
	-- Studs from the local player's character within which the freezing
	-- weapon's Freeze.Sound and MeltSound play, so a teammate's freeze across
	-- the map stays quiet.
	SOUND_RANGE = 60,
}

-- How long after a gun's projectile could have landed (its flight time) the
-- server still counts that shot's hits: the hit report waits for the next
-- send (HIT_FLUSH_INTERVAL) and then crosses the network.
CombatConfig.SHOT_HIT_GRACE = 1

-- The ray from the camera that finds what a click, tap or the first-person
-- crosshair aims at (WeaponController).
CombatConfig.AIM_RAY = {
	-- Studs it looks into the world; past that it aims at the ray's far end.
	LENGTH = 1000,
	-- It passes through collidable parts at least this transparent, as the
	-- Roblox camera does (its Poppercam ignores them too). So a see-through
	-- wall the camera sits behind, like an area's red locked wall, never
	-- catches a shot meant for the zombie the player sees through it.
	SEE_THROUGH_TRANSPARENCY = 0.25,
	-- At most this many see-through parts are passed before it gives up and
	-- aims at the last one.
	MAX_PASSES = 8,
}

-- The ContextActionService action of the gamepad's attack input (R2). It
-- makes no touch button: touch screens always auto-shoot.
CombatConfig.ATTACK_ACTION = "WeaponAttack"

-- Auto-shoot (AutoShoot, AutoShootButtonController): while on, the weapon
-- fires by itself at the nearest enemy in range; while off, only on a press.
-- Always on for touch and gamepads; keyboard and mouse players flip it with
-- the HUD's ON/OFF button or KEY (on until they turn it off).
CombatConfig.AUTO_SHOOT = {
	KEY = Enum.KeyCode.T, -- flips it on a keyboard
	-- The button's text (only keyboard and mouse players see the button).
	-- {key} is KEY's name, {state} is ON_TEXT or OFF_TEXT.
	LABEL = "[{key}]  Auto Shoot: {state}",
	ON_TEXT = "ON",
	OFF_TEXT = "OFF",
}

-- The spinning reticle on the enemy auto-attack is locked on to, shown while
-- auto-shoot is on (TargetReticleController; Assets.BillBoards.TargetReticle).
CombatConfig.TARGET_RETICLE = {
	-- Its width in studs: this many times the enemy's own width (its model's
	-- bounding box), at least MIN_SIZE, and never wider than it is on a
	-- MAX_SIZE_ENEMY (an area zombie, its model at its fight Scale), so it
	-- doesn't cover a whole boss.
	SIZE_SCALE = 1.3,
	MIN_SIZE = 4,
	MAX_SIZE_ENEMY = "FieldZombie",
	SPIN_SPEED = 120, -- degrees per second
	-- It breathes: up to PULSE_SIZE bigger (a share of its size), PULSE_SPEED
	-- times a second, and pops in from POP_FROM of its size over POP_TIME
	-- seconds when it moves to a new target.
	PULSE_SIZE = 0.08,
	PULSE_SPEED = 1.5,
	POP_FROM = 1.6,
	POP_TIME = 0.18,
}

-- The mouse cursor while aiming a gun by hand: auto-shoot off, a gun (not a
-- melee weapon) in hand, on a keyboard and mouse (AimCursorController).
CombatConfig.AIM_CURSOR = {
	-- "White Crosshair Cursor" from the Creator Store (decal 12275825310):
	-- four white bars with a dark outline. An image id, not a decal id.
	IMAGE = "rbxassetid://9102463858",
}

-- A tap on the screen (touch) aims a gun at that point and holds its trigger
-- for this long, so a tap fires a shot.
CombatConfig.TAP_FIRE_TIME = 0.15

-- A gun with SpinUpTime (the minigun) keeps spinning this long after it stops
-- wanting to fire; firing again within it needs no new spin-up.
CombatConfig.SPIN_DOWN_DELAY = 0

-- Where a weapon sits in the hand, on top of the hand's RightGripAttachment.
-- Identity holds it the way a Tool is held: weapon models are built with the
-- blade along the Handle's +Y, which the grip attachment points forward.
CombatConfig.DEFAULT_GRIP = CFrame.identity

-- First person: zooming all the way in. The arms and the weapon stay visible
-- and tilt with the camera (FirstPersonView); the camera turns the character,
-- and every press of a gun aims at the crosshair (WeaponController).
CombatConfig.FIRST_PERSON = {
	-- The camera counts as first person within this many studs of the head.
	-- Roblox's closest zoom is 0.5.
	MAX_CAMERA_DISTANCE = 1,
	-- Character parts shown again in first person (R15 names, then R6's).
	VISIBLE_PARTS = {
		"RightUpperArm",
		"RightLowerArm",
		"RightHand",
		"LeftUpperArm",
		"LeftLowerArm",
		"LeftHand",
		"Right Arm",
		"Left Arm",
	},
	-- Shoulder joints (Motor6Ds or AnimationConstraints) turned with the
	-- camera's up/down look, so the weapon points where the player looks (R15
	-- names, then R6's).
	PITCH_JOINTS = { "RightShoulder", "LeftShoulder", "Right Shoulder", "Left Shoulder" },
	-- The arms follow the look no further than this many degrees up or down.
	MAX_PITCH = 70,
	-- How quickly the arms catch up with the camera (per second; higher is snappier).
	PITCH_RATE = 18,
	-- Auto-target only picks enemies within this many degrees (either side,
	-- flat) of where the camera looks, so it never swings or shoots backwards.
	AUTO_TARGET_CONE = 60,
}

-- Stuns (Shared.Combat.Stun, the client Combat/Stun controllers): a thrown
-- or pulled player can't move, jump or attack until the stun ends, and a bar
-- under the middle of the screen (Main.StunBar, Studio) fills up to that
-- moment. A thrown one also slides away sitting on their backside, dazed,
-- with stars circling their head.
CombatConfig.STUN = {
	-- Seconds every stun lasts at least, whatever an attack's Stun (or a
	-- world boss attack's StunDuration) says; a Stun of 0 still stuns
	-- nobody. Applied in Shared.Combat.Stun, so it covers every source.
	MIN_SECONDS = 1,
	-- A throw's slide (LocalKnockback): seconds it takes to slow evenly from
	-- the hit's Force to a stop, and the most force (in Roblox force units)
	-- pushing the character meanwhile; it only has to beat the Humanoid's
	-- own braking.
	PUSH_TIME = 0.45,
	PUSH_MAX_FORCE = 100000,
	-- The dazed sit (StunPoseController): the AnimationsConfig key of the
	-- looping animation (tools/StunPoses.luau), and the seconds it blends in
	-- as the player goes down and out as they get up.
	ANIMATION = "PlayerStunned",
	ANIMATION_FADE_IN = 0.12,
	ANIMATION_FADE_OUT = 0.2,
	-- The stars round a dazed player's head (StunStarsController, from
	-- Shared.Assets.Effects.StunStars, Studio: one neon star part each). Seen
	-- on every client, on anyone playing ANIMATION.
	STARS = {
		-- Studs above the head's centre the ring circles, and its radius.
		HEIGHT = 1.3,
		RADIUS = 1.1,
		-- Degrees a second the ring turns.
		ORBIT_SPEED = 300,
		-- Studs each star bobs up and down, and bobs a second.
		BOB_HEIGHT = 0.15,
		BOB_RATE = 2.5,
		-- Degrees a second each star spins about the vertical.
		SPIN_SPEED = 240,
		-- Seconds the stars take to pop in and out.
		POP_IN_TIME = 0.18,
		POP_OUT_TIME = 0.12,
		-- Studs from the camera beyond which stars aren't drawn.
		DRAW_DISTANCE = 150,
	},
	-- The bar's words: TITLE over it, TIME_TEXT on it ({seconds} left, one
	-- decimal).
	TITLE = "STUNNED!",
	TIME_TEXT = "{seconds}s",
	-- Seconds the bar takes to pop in and out, and the scale it pops from.
	POP_IN_TIME = 0.15,
	POP_OUT_TIME = 0.12,
	POP_FROM_SCALE = 0.6,
	-- Played once as the stun ends and the player can move again.
	FREE_SOUND = "SpeedBoost",
}

-- Studio test key (CombatDevController): throws the local player as if an
-- enemy DISTANCE studs in front hit them, with this Force and Up (studs a
-- second) and a Stun of STUN seconds (raised to STUN.MIN_SECONDS). Each
-- press while stunned adds that much to what's left.
CombatConfig.DEV_STUN = {
	KEY = Enum.KeyCode.J,
	DISTANCE = 3,
	FORCE = 40,
	UP = 30,
	STUN = 0.5,
}

-- The prompt while a zombie holds the local player (a Grab attack:
-- GrabHold, GrabEscapeController): Main.GrabEscape pops in, and every press
-- fills its bar; a full bar breaks free.
CombatConfig.GRAB_ESCAPE = {
	-- Over the bar, and under it by device ({key} where one is named).
	TITLE = "GRABBED!",
	HINTS = {
		Keyboard = "Mash [SPACE] or click!",
		Gamepad = "Mash (A)!",
		Touch = "Tap fast!",
	},
	-- On the bar: seconds until it lets go on its own, one decimal.
	TIME_TEXT = "{seconds}s",
	-- Presses that count: these keys and buttons, and any click or tap.
	KEYS = { Enum.KeyCode.Space, Enum.KeyCode.ButtonA },
	-- The bar drains this share of itself a second, so slow presses don't
	-- add up.
	DRAIN_PER_SECOND = 0.15,
	-- Each press punches the prompt to this scale and back over PUNCH_TIME.
	PUNCH_SCALE = 1.12,
	PUNCH_TIME = 0.08,
	-- Seconds it pops in and out, and the scale it pops from.
	POP_IN_TIME = 0.15,
	POP_OUT_TIME = 0.12,
	POP_FROM_SCALE = 0.6,
	-- Sounds (SoundService.SFX): each press, and breaking free.
	PRESS_SOUND = "Click",
	FREE_SOUND = "SpeedBoost",
}

return CombatConfig
