--[[
	SpecialAttacksConfig

	Every weapon's special attack: what E, gamepad Y or a tap on
	HUD.SpecialAttack sets off, and how long until it can go again.

	A special is a Kind (a module in Shared.Combat.SpecialAttacks that plays
	it out on the client) plus the Strikes it may land. A strike is one attack
	the server checks like any other: a fire mode and the weapon's own config
	with the strike's fields laid over it (Combat/AttackConfig). Fields of a
	strike:
	  FireMode      the fire mode it strikes through (default: the weapon's).
	                Burst is a circle at a point, Area a Line or a Cone
	  DamageScale   its Damage is this many seconds of the weapon's damage per
	                second on one target (WeaponStats.DamagePerSecond), so it
	                stays in step as the ladder climbs. Leave it out to keep
	                the weapon's Damage
	  CooldownScale multiplies the weapon's Cooldown (Overdrive's faster fire)
	  Count         how many times it may strike per use (nil: as often as
	                Interval allows, for the special's Duration)
	  Interval      seconds that must pass, on average, between its strikes.
	                With neither Count nor Interval (Overdrive), each strike
	                spends the ordinary fire budget at the strike's Cooldown
	  SamePoint     a name: every Burst strike sharing it must burst at the
	                same point (the server pins it)
	  KnockbackForce studs per second each hit shoves an enemy away (0: none)
	  Pull          instead of a shove: the share of the way to the strike's
	                centre (or the attacker) each hit drags an enemy
	  Freeze        { Share, Duration, BossDuration } like the Freeze Gun's;
	                Share 0 freezes at once, a boss for BossDuration
	  ...and any weapon field it overrides (Range, MaxTargets, BlastRadius,
	  ProjectileSpeed, Projectile...).

	Animation names the player's animation (an AnimationsConfig key) that
	plays from the moment it's used. They're built by tools/SpecialPoses,
	timed to these numbers, so change both together. Every other field of a
	special is read by its Kind (each Kind's header lists them). Times are
	seconds, distances studs, angles degrees.
]]

local SpecialAttacksConfig = {}

-- Keys that set the special off. A touch screen taps HUD.SpecialAttack.
SpecialAttacksConfig.KEY = Enum.KeyCode.E
SpecialAttacksConfig.GAMEPAD_KEY = Enum.KeyCode.ButtonY

-- The HUD button's text: ready on a keyboard ({key} is "E"), ready on a
-- gamepad ("Y"), ready on touch, and counting down ({seconds}, whole).
-- {name} is the special's own name (Whirlwind...); the button says what it
-- is instead, so a new player knows it's their special attack.
SpecialAttacksConfig.LABEL = {
	KEYBOARD = "[{key}] Special Attack",
	GAMEPAD = "[Y] Special Attack",
	TOUCH = "Special Attack",
	COOLDOWN = "Special Attack  {seconds}s",
}

-- Seconds a special's player animation (its Animation, an AnimationsConfig
-- key built by tools/SpecialPoses) fades in over, and fades out over when
-- it's held to the end or cut short.
SpecialAttacksConfig.ANIMATION_FADE = 0.08
SpecialAttacksConfig.ANIMATION_STOP_FADE = 0.2

-- After a use, the button shows the cooldown at once and refuses another
-- press until the server's answer arrives, or this many seconds pass.
SpecialAttacksConfig.AWAIT_SERVER_TIME = 1
-- With nothing targeted or aimed at by hand, a special aims at the nearest
-- enemy within this many studs (a special's own AimRange overrides it).
SpecialAttacksConfig.AIM_RANGE = 45
-- Dashes and leaps stop this many studs short of a wall.
SpecialAttacksConfig.WALL_MARGIN = 2.5

-- The HUD button pops to this scale (its UIScale) when the special is ready
-- again, settling back over READY_POP_TIME, with READY_SOUND.
SpecialAttacksConfig.READY_POP_SCALE = 1.18
SpecialAttacksConfig.READY_POP_TIME = 0.35
SpecialAttacksConfig.READY_SOUND = "Sparkle"
-- Pressing it while it isn't ready shakes it this many pixels side to side
-- for this many seconds.
SpecialAttacksConfig.DENY_SHAKE = 6
SpecialAttacksConfig.DENY_TIME = 0.25

-- Server: a special's strikes are accepted until its Duration plus this many
-- seconds after it was used (late hit records, lag).
SpecialAttacksConfig.WINDOW_GRACE = 1
-- Server: strikes paced by Interval may run this many seconds ahead of the
-- pace (network jitter bunching them up).
SpecialAttacksConfig.STRIKE_SLACK = 0.3
-- Server: a use counts this many seconds before the cooldown is over, so a
-- press the client saw as ready isn't refused by a lagging clock.
SpecialAttacksConfig.COOLDOWN_TOLERANCE = 0.25
-- Server: a player's special requests closer together than this many
-- seconds are dropped unanswered.
SpecialAttacksConfig.REQUEST_GAP = 0.2
-- Server: the most points (Points) a special may send for teammates to draw.
SpecialAttacksConfig.MAX_SHOW_POINTS = 24
-- Server: a point sent for teammates must be within this many studs of the
-- player using the special, or it's dropped.
SpecialAttacksConfig.SHOW_REACH = 120

-- Player attributes the server keeps for the special of the weapon in hand:
-- the server time it's ready again, and its full cooldown in seconds.
SpecialAttacksConfig.READY_AT_ATTRIBUTE = "SpecialReadyAt"
SpecialAttacksConfig.COOLDOWN_ATTRIBUTE = "SpecialCooldown"

-- Look values every Kind shares (Common/Fx).
SpecialAttacksConfig.LOOK = {
	-- Flat neon rings on the ground: studs off the ground, how see-through
	-- they start, and how thick they are.
	RING_LIFT = 0.25,
	RING_TRANSPARENCY = 0.15,
	RING_THICKNESS = 0.3,
	-- A ring starts at this share of its radius and swells to all of it.
	RING_START_SHARE = 0.2,
	-- A sound or shake from someone else's special plays only within this
	-- many studs of the camera, fading to nothing there.
	HEAR_RANGE = 120,
	-- A teammate's shake is at most this share of what the user would feel.
	TEAMMATE_SHAKE = 0.5,
	-- Seconds a looped sound (a flame, a beam) fades out over when it stops.
	LOOP_FADE = 0.2,
	-- A camera push's seconds in, held and out (its studs are the Kind's Push).
	PUSH_IN = 0.04,
	PUSH_HOLD = 0.06,
	PUSH_OUT = 0.3,

	-- The strokes drawn over specials (Common/Flourish).
	FLOURISH = {
		-- Colour a stroke pales toward, at its far end and on paler shards.
		HIGHLIGHT = Color3.fromRGB(255, 251, 222),
		-- An arc is this many curved pieces, each drawn in ARC_SEGMENTS
		-- segments; its ends are ARC_TIP_WIDTH of its width (its middle 1 + that).
		ARC_SECTIONS = 4,
		ARC_SEGMENTS = 6,
		ARC_TIP_WIDTH = 0.035,
		-- How far an arc's far end pales toward HIGHLIGHT (0 to 1), and how much
		-- it glows (LightEmission).
		ARC_HIGHLIGHT_SHARE = 0.42,
		ARC_LIGHT_EMISSION = 0.7,
		-- Seconds past its life a stroke is kept before it's removed.
		CLEANUP_GRACE = 0.03,
		-- Splinters start this share of the radius out, reach a random share
		-- in SHARD_REACH, rise a random share of their Height in SHARD_RISE
		-- and pale toward HIGHLIGHT by a share in SHARD_PALE.
		SHARD_START_SHARE = 0.22,
		SHARD_REACH = NumberRange.new(0.75, 1),
		SHARD_RISE = NumberRange.new(0.65, 1.2),
		SHARD_PALE = NumberRange.new(0.05, 0.45),
		-- A shard's thickness (studs), length (share of the way it travels)
		-- and the size it shrinks to as it fades.
		SHARD_SIZE = Vector2.new(0.24, 0.37),
		SHARD_LENGTH_SHARE = 0.4,
		SHARD_END_SIZE = Vector3.new(0.05, 0.06, 0.4),
	},

	-- The blade set pieces (Common/BladeFlourish).
	BLADE = {
		-- An impact's rays take INK, WHITE and the special's colour in turn;
		-- it lasts IMPACT_LIFE seconds, its white core IMPACT_CORE_TIME.
		INK = Color3.fromRGB(29, 23, 44),
		WHITE = Color3.new(1, 1, 1),
		IMPACT_LIFE = 0.24,
		IMPACT_CORE_TIME = 0.16,
		-- Seconds past its life a piece is kept before it's removed.
		CLEANUP_GRACE = 0.15,
		-- Points along each whirlwind ribbon (more is smoother).
		FUNNEL_STEPS = 12,
	},
}

-- Each Kind's look defaults; a special overrides one by setting the same
-- field (SpecialAttacksConfig.Get). Kinds document their fields.
SpecialAttacksConfig.Kinds = {
	Nova = {
		RingTime = 0.35, -- seconds the ring swells and fades over
		Particles = 30, -- sparks at the hit
		Push = 1.5, -- studs the user's camera pushes in
		-- At the hit, each one false to leave it out (Common/Flourish,
		-- Common/BladeFlourish): shards out to the BlastRadius, a flat arc on
		-- the ground (RadiusShare of it, Lift studs up), arcs rising round the
		-- player (Count of them, from Lift studs up, LiftStep higher and
		-- RadiusStep wider each, each turned Spin degrees from the last and
		-- tipped Tilt degrees) and the tornado.
		Splinters = { Count = 16, Height = 5, Life = 0.48 },
		GroundArc = { RadiusShare = 0.88, Lift = 0.4, Width = 0.36, Life = 0.52, Turn = -26, Sweep = 355 },
		RisingArcs = false,
		Whirlwind = false,
	},
	Dash = {
		TrailWidth = 1.2, -- studs; the streak behind the dash
		TrailTime = 0.3, -- seconds it fades over
		SlashColor = Color3.new(1, 1, 1), -- the cut down the path
		SlashWidth = 1.6, -- studs
		SlashTime = 0.3, -- seconds it fades over
		Particles = 10, -- sparks at each of three points along the cut
		-- Arcs across the path as it's cut (Count, evenly along it, each
		-- rolled Roll degrees from the last), and the crossing slashes
		-- (Common/BladeFlourish); false leaves one out.
		CutArcs = { Count = 3, Radius = 3.3, Width = 0.65, Life = 0.28, Turn = 97, Sweep = 189, Roll = 52 },
		PhantomCuts = {
			Spacing = 3,
			MinCuts = 2,
			MaxCuts = 9,
			Stagger = 0.012,
			Reach = 2.3,
			Width = 0.34,
			Time = 0.24,
			CoreWidth = 0.1,
			CoreTime = 0.16,
			ImpactSize = 8,
			ImpactRays = 13,
		},
	},
	Leap = {
		TelegraphTransparency = 0.6, -- the landing disc while in the air
		RingTime = 0.45, -- seconds the landing ring swells over
		DustColor = Color3.fromRGB(150, 120, 90),
		Particles = 40, -- dust on landing
		Push = 3, -- studs the user's camera pushes in
		-- On landing, each one false to leave it out: shards out to the
		-- BlastRadius; Count bent cracks of light (InnerShare of the radius,
		-- then OuterShare more bending Kink studs aside; Width/TipWidth studs,
		-- fading over Time/TipTime); and the ground fissures (BladeFlourish).
		Splinters = { Count = 14, Height = 3.8, Life = 0.46 },
		Cracks = { Count = 7, Lift = 0.15, InnerShare = 0.48, OuterShare = 0.33, Kink = 2, Width = 0.24, TipWidth = 0.13, Time = 0.48, TipTime = 0.42 },
		Earthsplitter = {
			ImpactShare = 0.9,
			ImpactRays = 23,
			Cracks = 8,
			Segments = 3,
			Width = 0.84,
			Life = 1.4,
			FadeShare = 0.47,
			CrackColor = Color3.fromRGB(43, 29, 33),
		},
	},
	Volley = {
		-- On each shot, ShotInterval apart: an arc off the muzzle (spinning
		-- the other way every other shot; Color, else the special's Color,
		-- else white), and optionally a second one and shards off the muzzle.
		MuzzleArc = { Radius = 0.72, Width = 0.2, Life = 0.19, Turn = 80, Sweep = 332 },
		ExtraMuzzleArc = false,
		MuzzleSplinters = false,
	},
	Overdrive = {
		GlowTransparency = 0.55, -- the character's glow while it lasts
		-- An arc off the muzzle every Interval seconds while it lasts.
		MuzzleArc = { Interval = 0.27, Radius = 0.9, Width = 0.2, Life = 0.19, Turn = 97, Sweep = 332 },
	},
	Railshot = {
		ChargeGlowTransparency = 0.3, -- the gun's glow through the charge
		ChargeParticles = 6, -- per puff at the muzzle
		ChargeBursts = 4, -- puffs through the charge
		SparkParticles = 20, -- at the muzzle as it fires
		-- Count rings round the rail, evenly along it, each RadiusStep wider.
		RailArcs = { Count = 4, Radius = 1.9, RadiusStep = 0.2, Width = 0.32, Life = 0.32, Turn = 69, Sweep = 335 },
	},
	ConeBurst = {
		FaceTime = 0.15, -- seconds the player stays turned along the cone
		Fireballs = 5, -- racing out along the cone
		FireballStagger = 0.03, -- seconds between one fireball and the next
		FireballWidthShare = 0.8, -- each fireball's radius: this share of the cone's half-width there
		FireballMinRadius = 2, -- studs
		FireballParticles = 8, -- sparks per fireball
		FireballTime = 0.4, -- seconds each fades over
		EmberParticles = 12, -- per burn tick
		-- A ring round each fireball (RadiusShare of its radius), each rolled
		-- Roll degrees from the last.
		FireballArc = { RadiusShare = 0.78, Width = 0.5, Life = 0.32, Turn = 109, Sweep = 246, Roll = 57 },
	},
	Zone = {
		RingTransparency = 0.55, -- the field's disc
		Embers = 3, -- Fire style: puffs off the edge each tick
		EmberParticles = 6, -- sparks per puff
		Bolts = 1, -- Storm style: cosmetic bolts per tick for teammates
		BoltHeight = 18, -- studs above the ground a bolt starts
		-- Every Every-th tick, each turned PhaseStep degrees on: Fire style,
		-- two arcs facing each other round the field (one per Widths entry,
		-- RadiusShare of it, Lift studs up); Storm style, Count kinked sparks
		-- on its edge (from Lift studs up, through Kink then Tip, offsets in
		-- studs).
		TickArcs = { Every = 2, PhaseStep = 39, Lift = 0.65, RadiusShare = 0.92, Widths = { 0.9, 0.65 }, Life = 0.44, Turn = 77, Sweep = 201 },
		StormSparks = {
			Every = 2,
			PhaseStep = 39,
			Count = 3,
			Lift = 1,
			Kink = Vector3.new(1.2, 2.8, -0.6),
			Tip = Vector3.new(-1, 2.1, 1),
			Width = 0.22,
			TipWidth = 0.14,
			Time = 0.22,
		},
	},
	Haul = {
		HeadSize = Vector3.new(0.8, 0.8, 2.4), -- studs
		RopeWidth = 0.25, -- studs
		ReelSpeed = 120, -- studs per second back to the gun
		Particles = 12, -- at the far end
		-- Where the head lands: an arc across the rope, then Count smaller
		-- ripples Spacing studs on along it, each RadiusStep smaller.
		TipArc = { Radius = 3.2, Width = 0.55, Life = 0.32, Turn = -115, Sweep = 327, Color = Color3.fromRGB(96, 229, 221) },
		TipRipples = {
			Count = 3,
			Spacing = 3,
			Radius = 2.1,
			RadiusStep = 0.28,
			Width = 0.22,
			Life = 0.27,
			Turn = -57,
			Sweep = 252,
			Color = Color3.fromRGB(185, 245, 228),
		},
	},
	Sweep = {
		SparkParticles = 4, -- where the beam ends, each tick
		FlickerTransparency = 0.25, -- the beam flickers between solid and this
		-- An arc across the beam's end with each spark burst.
		TipArc = { Radius = 1.85, Width = 0.3, Life = 0.19, Turn = 74, Sweep = 275 },
	},
	Singularity = {
		OrbSize = 2.5, -- studs across
		HoleSize = 7, -- studs across
		HoleLift = 3, -- studs off the ground
		HoleColor = Color3.fromRGB(15, 0, 30),
		SwirlTransparency = 0.4,
		SwirlTurnsPerSecond = 1.5,
		FireballTime = 0.6, -- seconds the burst fades over
		Particles = 50, -- sparks in the burst
		-- Through the pull, an arc orbiting the hole every Every share of it,
		-- from StartShare of HoleSize across shrinking to EndShare, spun Spin
		-- degrees over the pull and tipped TiltX / TiltZ degrees.
		OrbitArcs = { Every = 0.14, StartShare = 1.45, EndShare = 0.75, Spin = 516, TiltX = 20, TiltZ = 22, Width = 0.78, Life = 0.35, Turn = -138, Sweep = 309 },
	},
	Barrage = {
		DropHeight = 45, -- studs above its landing a shell appears
		ShellSize = 1.6, -- studs across
		WarnTransparency = 0.5, -- the landing disc
		FireballTime = 0.45, -- seconds each burst fades over
		Particles = 18, -- sparks per burst
		LocalShake = 0.25, -- shake per burst (less for teammates)
		-- At each burst: shards, and an arc on the ground (RadiusShare of
		-- the burst, Lift studs up).
		BurstSplinters = { Count = 7, Height = 3.8, Life = 0.38 },
		BurstArc = { RadiusShare = 0.74, Lift = 0.5, Width = 0.55, Life = 0.36, Turn = 49, Sweep = 341 },
	},
}

-- A special's value for `field`: its own, else its Kind's default.
function SpecialAttacksConfig.Get(special, field: string): any
	local value = special[field]
	if value ~= nil then
		return value
	end
	local defaults = SpecialAttacksConfig.Kinds[special.Kind]
	return defaults and defaults[field]
end

local FIRE = Color3.fromRGB(255, 140, 40)
local ICE = Color3.fromRGB(150, 225, 255)
local STEEL = Color3.fromRGB(235, 240, 255)
local LIGHTNING = Color3.fromRGB(140, 200, 255)
local PLASMA = Color3.fromRGB(190, 90, 255)
local LASER = Color3.fromRGB(255, 50, 50)

SpecialAttacksConfig.Items = {
	Sword = {
		Name = "Whirlwind",
		Animation = "SpecialWhirlwind",
		Kind = "Nova",
		Cooldown = 8,
		Duration = 0.6,
		-- Spins SpinTurns full turns over SpinTime; the blade hits at HitAt.
		SpinTime = 0.4,
		SpinTurns = 1,
		HitAt = 0.2,
		Color = STEEL,
		Sound = "Whoosh",
		HitSound = "SlashHit2",
		Shake = 0.35,
		-- A whirlwind instead of the Nova's shards: arcs rising round the
		-- player and the tornado (Common/BladeFlourish).
		Splinters = false,
		GroundArc = false,
		RisingArcs = { Count = 3, Lift = 1, LiftStep = 0.48, RadiusShare = 0.55, RadiusStep = 0.12, Spin = 115, Tilt = 4, Width = 0.85, Life = 0.34, Turn = 160, Sweep = 275 },
		Whirlwind = {
			TornadoLife = 0.95,
			TornadoScale = 1.15,
			GrowShare = 0.22,
			FadeFrom = 0.6,
			Lift = 1.8,
			Turns = 1.9,
			Transparency = 0.32,
			FunnelLife = 0.8,
			Strands = 3,
			FunnelHeight = 9,
			HighlightShare = 0.19,
		},
		Strikes = {
			Nova = {
				FireMode = "Burst",
				BlastRadius = 14,
				Falloff = false,
				DamageScale = 2.5,
				MaxTargets = 20,
				KnockbackForce = 45,
				Count = 1,
			},
		},
	},

	Katana = {
		Name = "Phantom Dash",
		Animation = "SpecialPhantomDash",
		Kind = "Dash",
		Cooldown = 10,
		Duration = 1,
		-- Dashes DashDistance ahead (toward the target) in DashTime, stopping
		-- short of walls; everything it passed is cut CutDelay after it stops.
		DashDistance = 24,
		DashTime = 0.16,
		CutDelay = 0.35,
		Color = Color3.fromRGB(200, 120, 255),
		Sound = "KatanaSlash1",
		CutSound = "dark slash3",
		Shake = 0.45,
		Strikes = {
			Cut = {
				FireMode = "Area",
				Shape = "Line",
				Length = 26,
				Width = 9,
				DamageScale = 4,
				MaxTargets = 25,
				KnockbackForce = 12,
				Count = 1,
			},
		},
	},

	Greatsword = {
		Name = "Earthsplitter",
		Animation = "SpecialEarthsplitter",
		Kind = "Leap",
		Cooldown = 12,
		Duration = 1.2,
		-- Leaps toward the target (at most LeapDistance), LeapHeight high,
		-- landing after AirTime, and slams.
		LeapDistance = 20,
		LeapHeight = 14,
		AirTime = 0.55,
		Color = Color3.fromRGB(255, 190, 90),
		Sound = "Whoosh",
		SlamSound = "GroundSmash",
		Shake = 1.1,
		Strikes = {
			Slam = {
				FireMode = "Burst",
				BlastRadius = 18,
				-- How far from the player the centre may be (they stand on it).
				Offset = 4,
				DamageScale = 5,
				MaxTargets = 30,
				KnockbackForce = 70,
				Count = 1,
			},
		},
	},

	Pistol = {
		Name = "Fan the Hammer",
		Animation = "SpecialFanTheHammer",
		Kind = "Volley",
		Cooldown = 8,
		Duration = 1,
		-- Shots shots ShotInterval apart, each at a different enemy (nearest
		-- first) within the gun's Range, round again when there are fewer.
		Shots = 6,
		ShotInterval = 0.08,
		Pattern = "EachTarget",
		Sound = "Weapons/PistolShot2",
		MuzzleArc = { Radius = 0.72, Width = 0.2, Life = 0.19, Turn = 80, Sweep = 332, Color = Color3.fromRGB(255, 226, 126) },
		Strikes = {
			Shot = { DamageScale = 0.6, Count = 6, Interval = 0.05 },
		},
	},

	SubmachineGun = {
		Name = "Bullet Hose",
		Animation = "SpecialBulletHose",
		Kind = "Overdrive",
		Cooldown = 12,
		-- For Duration seconds every shot is the Rapid strike.
		Duration = 3,
		Color = Color3.fromRGB(255, 220, 90),
		Sound = "SpeedBoost",
		Strikes = {
			Rapid = { CooldownScale = 0.5, MaxTargets = 2 },
		},
	},

	Rifle = {
		Name = "Railshot",
		Animation = "SpecialRailshot",
		Kind = "Railshot",
		Cooldown = 10,
		Duration = 1.5,
		-- Holds still and charges for ChargeTime, then one shot through
		-- everything in a line; SlowMo slows time on the hit.
		ChargeTime = 0.6,
		Color = Color3.fromRGB(120, 230, 255),
		BeamWidth = 1.2,
		BeamTime = 0.35,
		ChargeSound = "Weapons/PlasmaCharge",
		Sound = "Weapons/RifleShot2",
		Shake = 0.8,
		SlowMo = { Scale = 0.3, Hold = 0.12, Ease = 0.3 },
		Strikes = {
			Rail = {
				FireMode = "Area",
				Shape = "Line",
				Length = 90,
				Width = 5,
				DamageScale = 6,
				MaxTargets = 30,
				KnockbackForce = 30,
				Count = 1,
			},
		},
	},

	Shotgun = {
		Name = "Dragon's Breath",
		Animation = "SpecialDragonsBreath",
		Kind = "ConeBurst",
		Cooldown = 9,
		Duration = 2.2,
		Color = FIRE,
		Sound = "Explosion",
		Shake = 0.7,
		-- The Burn strike ticks BurnTicks times BurnInterval apart over the
		-- same cone, after the blast.
		BurnTicks = 3,
		BurnInterval = 0.45,
		Strikes = {
			Breath = {
				FireMode = "Area",
				Shape = "Cone",
				Range = 22,
				ConeAngle = 70,
				DamageScale = 3.5,
				MaxTargets = 25,
				KnockbackForce = 85,
				Count = 1,
			},
			Burn = {
				FireMode = "Area",
				Shape = "Cone",
				Range = 22,
				ConeAngle = 70,
				DamageScale = 0.5,
				MaxTargets = 25,
				KnockbackForce = 0,
				Count = 3,
				Interval = 0.35,
			},
		},
	},

	Minigun = {
		Name = "Lead Wall",
		Kind = "Overdrive",
		Cooldown = 15,
		-- The player keeps walking through it, so it has no planted brace
		-- animation: the minigun's own hold and shoot play.
		Duration = 4,
		Color = Color3.fromRGB(255, 160, 60),
		Sound = "MinigunSpinUp2",
		-- Bigger and quicker than the Bullet Hose's.
		MuzzleArc = { Interval = 0.2, Radius = 1.5, Width = 0.2, Life = 0.19, Turn = 97, Sweep = 332 },
		Strikes = {
			Rapid = { CooldownScale = 1 / 3, SpinUpTime = 0 },
		},
	},

	FreezeGun = {
		Name = "Flash Freeze",
		Animation = "SpecialFlashFreeze",
		Kind = "Nova",
		Cooldown = 18,
		Duration = 0.6,
		SpinTime = 0,
		SpinTurns = 0,
		HitAt = 0.15,
		Color = ICE,
		Sound = "Weapons/IceFreeze",
		HitSound = "Weapons/IceShatter",
		Shake = 0.5,
		Strikes = {
			Nova = {
				FireMode = "Burst",
				BlastRadius = 20,
				Falloff = false,
				DamageScale = 1.5,
				MaxTargets = 30,
				KnockbackForce = 0,
				Freeze = { Share = 0, Duration = 4, BossDuration = 1.5 },
				Count = 1,
			},
		},
	},

	GrenadeLauncher = {
		Name = "Cluster Barrage",
		Animation = "SpecialClusterBarrage",
		Kind = "Volley",
		Cooldown = 12,
		Duration = 2,
		-- Shots grenades ShotInterval apart, landing round the aim point in a
		-- ring SpreadRadius wide (the first in the middle).
		Shots = 5,
		ShotInterval = 0.09,
		Pattern = "Spread",
		SpreadRadius = 9,
		Sound = "Weapons/GrenadeLaunch",
		MuzzleArc = { Radius = 1.4, Width = 0.2, Life = 0.19, Turn = 80, Sweep = 332, Color = Color3.fromRGB(129, 255, 100) },
		ExtraMuzzleArc = { Radius = 0.72, Width = 0.2, Life = 0.19, Turn = -57, Sweep = 332, Color = Color3.fromRGB(129, 255, 100) },
		Strikes = {
			Shot = { DamageScale = 1, Count = 5, Interval = 0.06, LandingRing = false },
		},
	},

	Flamethrower = {
		Name = "Ring of Fire",
		Animation = "SpecialRingOfFire",
		Kind = "Zone",
		Cooldown = 15,
		-- A ring of fire round the player for Duration, burning everything in
		-- it every TickInterval. The player keeps fighting meanwhile.
		Duration = 5,
		TickInterval = 0.25,
		Target = "Self",
		Style = "Fire",
		Color = FIRE,
		Sound = "Weapons/FlameLoop",
		Strikes = {
			Tick = {
				FireMode = "Burst",
				BlastRadius = 16,
				Offset = 3,
				Falloff = false,
				DamageScale = 0.25,
				MaxTargets = 30,
				KnockbackForce = 0,
				Count = 21,
				Interval = 0.2,
			},
		},
	},

	HarpoonGun = {
		Name = "Grand Haul",
		Animation = "SpecialGrandHaul",
		Kind = "Haul",
		Cooldown = 14,
		Duration = 1.4,
		-- The harpoon flies out at FlySpeed, strikes everything on its line,
		-- and reels them all in.
		FlySpeed = 160,
		Color = Color3.fromRGB(80, 70, 60),
		Sound = "Weapons/HarpoonShot",
		HitSound = "Weapons/HarpoonHit1",
		Shake = 0.6,
		Strikes = {
			Haul = {
				FireMode = "Area",
				Shape = "Line",
				Length = 55,
				Width = 7,
				DamageScale = 3,
				MaxTargets = 15,
				Pull = 0.8,
				Count = 1,
			},
		},
	},

	RocketLauncher = {
		Name = "Missile Swarm",
		Animation = "SpecialMissileSwarm",
		Kind = "Volley",
		Cooldown = 14,
		Duration = 2.5,
		Shots = 6,
		ShotInterval = 0.1,
		Pattern = "EachTarget",
		Sound = "Weapons/RocketLaunch",
		MuzzleArc = { Radius = 1.4, Width = 0.2, Life = 0.19, Turn = 80, Sweep = 332, Color = Color3.fromRGB(255, 116, 52) },
		-- Exhaust shards flicking back off the launcher.
		MuzzleSplinters = { Radius = 2.8, Count = 4, Height = -0.7, Life = 0.21 },
		Strikes = {
			Shot = {
				DamageScale = 0.8,
				Count = 6,
				Interval = 0.07,
				BlastRadius = 9,
				ProjectileSpeed = 95,
				LandingRing = false,
				-- Mini rockets: an orange streak instead of the big rocket.
				Projectile = { Color = Color3.fromRGB(255, 150, 60), Width = 0.7, Length = 4 },
			},
		},
	},

	LaserRifle = {
		Name = "Sweeping Beam",
		Animation = "SpecialSweepingBeam",
		Kind = "Sweep",
		Cooldown = 16,
		Duration = 2,
		-- Holds still; a thick beam sweeps ArcAngle across the aim over
		-- SweepTime, striking every TickInterval.
		ArcAngle = 120,
		SweepTime = 1.5,
		TickInterval = 0.1,
		Color = LASER,
		BeamWidth = 2.4,
		Sound = "Weapons/LaserLoop",
		Shake = 0.15,
		Strikes = {
			Sweep = {
				FireMode = "Area",
				Shape = "Line",
				Length = 60,
				Width = 5,
				DamageScale = 0.4,
				MaxTargets = 10,
				KnockbackForce = 0,
				Count = 16,
				Interval = 0.08,
			},
		},
	},

	TeslaGun = {
		Name = "Storm Field",
		Animation = "SpecialStormField",
		Kind = "Zone",
		Cooldown = 18,
		Duration = 5,
		TickInterval = 0.25,
		-- Each tick zaps a random enemy within Radius of the player.
		Target = "RandomEnemy",
		Radius = 18,
		Style = "Storm",
		Color = LIGHTNING,
		Sound = "Weapons/EnergySpinUp",
		ZapSound = "Weapons/TeslaZap1",
		Strikes = {
			Tick = {
				FireMode = "Burst",
				BlastRadius = 3,
				-- The field's Radius plus room for a big enemy's middle.
				Offset = 30,
				Falloff = false,
				DamageScale = 0.35,
				MaxTargets = 1,
				KnockbackForce = 5,
				Count = 21,
				Interval = 0.2,
			},
		},
	},

	PlasmaCannon = {
		Name = "Singularity",
		Animation = "SpecialSingularity",
		Kind = "Singularity",
		Cooldown = 20,
		Duration = 4.5,
		-- An orb flies to the aim (at most Range away) at OrbSpeed, becomes a
		-- black hole pulling enemies in for PullTime (a Pull strike every
		-- PullInterval), then bursts.
		Range = 60,
		OrbSpeed = 70,
		PullTime = 2,
		PullInterval = 0.25,
		Color = PLASMA,
		Sound = "Weapons/PlasmaFire",
		PullSound = "Weapons/PlasmaCharge",
		BurstSound = "Explosion",
		Shake = 1.2,
		Strikes = {
			Pull = {
				FireMode = "Burst",
				BlastRadius = 22,
				Offset = 62,
				SamePoint = "Hole",
				Falloff = false,
				DamageScale = 0.3,
				MaxTargets = 30,
				Pull = 0.3,
				Count = 9,
				Interval = 0.2,
			},
			Detonate = {
				FireMode = "Burst",
				BlastRadius = 16,
				Offset = 62,
				SamePoint = "Hole",
				DamageScale = 6,
				MaxTargets = 30,
				KnockbackForce = 90,
				Count = 1,
			},
		},
	},

	ApocalypseMinigun = {
		Name = "Armageddon",
		Animation = "SpecialArmageddon",
		Kind = "Barrage",
		Cooldown = 25,
		-- Shells shells fall from the sky over Duration, each FallTime from
		-- appearing to landing, within Radius of the player: TargetShare of
		-- them on enemies, the rest anywhere.
		Duration = 4,
		Shells = 14,
		FallTime = 0.6,
		Radius = 30,
		TargetShare = 0.6,
		Color = Color3.fromRGB(255, 90, 40),
		Sound = "FallWhistle",
		BurstSound = "Explosion",
		Strikes = {
			Shell = {
				FireMode = "Burst",
				BlastRadius = 10,
				-- Radius plus room for the player walking while they fall.
				Offset = 45,
				DamageScale = 1.2,
				MaxTargets = 20,
				KnockbackForce = 40,
				Count = 14,
				Interval = 0.2,
			},
		},
	},
}

return SpecialAttacksConfig
