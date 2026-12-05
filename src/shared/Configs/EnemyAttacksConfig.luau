--[[
	EnemyAttacksConfig

	How each kind of enemy attack (Shared.Combat.EnemyAttacks) looks. The
	numbers that decide a fight (Damage, Range, Windup, Cooldown, Radius...)
	are on each enemy's attack in EnemiesConfig; these are the defaults for
	the rest, and an enemy's attack overrides any of them by setting the same
	field. Read them through EnemyAttacksConfig.Get.
]]

local EnemyAttacksConfig = {}

EnemyAttacksConfig.Kinds = {
	-- Plays its Animation; nothing else to tune.
	Animation = {},

	-- Through the wind-up it pulls WindupPullback studs back and tips
	-- WindupLean degrees back; as the hit lands it lunges LungeDistance studs
	-- forward, tipping LungeLean degrees, and is back in place LungeTime later.
	Lunge = {
		WindupPullback = 0.8,
		WindupLean = 12,
		LungeDistance = 2.2,
		LungeLean = 25,
		LungeTime = 0.25,
	},

	-- It crouches CrouchDepth studs for CrouchTime (part of its Windup), leaps
	-- JumpHeight studs high and lands when the Windup ends, squashing down
	-- again for LandTime.
	JumpSmash = {
		CrouchTime = 0.35,
		CrouchDepth = 0.8,
		JumpHeight = 14,
		LandTime = 0.3,
		-- A player counts as hit only this many studs inside the circle's edge:
		-- the server sees players a moment late, so one who visibly made it out
		-- shouldn't be hit.
		EdgeGrace = 1,
		-- The circle on the ground where it will land. The inner disc grows to
		-- fill it as the landing gets close.
		TelegraphColor = Color3.fromRGB(255, 50, 40),
		TelegraphTransparency = 0.75,
		TelegraphFillTransparency = 0.5,
		-- On landing, for party members within ImpactRange of it; the shake
		-- fades to nothing at ImpactRange. Sound is under SoundService.SFX.
		LandSound = "GroundSmash",
		LandShake = 0.8,
		ImpactRange = 45,
		DustColor = Color3.fromRGB(150, 130, 110),
		DustParticles = 40,
	},

	-- Through the wind-up it leans WindupLean degrees back, throws at
	-- LaunchTime seconds (snapping ThrowLean degrees forward and back to
	-- standing over ThrowTime), and the projectile flies on an arc ArcHeight
	-- studs high to land when the Windup ends.
	Lob = {
		LaunchTime = 0.6,
		WindupLean = 14,
		ThrowLean = 18,
		ThrowTime = 0.35,
		ArcHeight = 12,
		ProjectileColor = Color3.fromRGB(120, 220, 60),
		ProjectileSize = 2.2,
		-- Sound names are under SoundService.SFX ("Folder/Name" works).
		ThrowSound = "Slide",
		-- The circle where it lands, as in JumpSmash.
		EdgeGrace = 1,
		TelegraphColor = Color3.fromRGB(110, 230, 50),
		TelegraphTransparency = 0.75,
		TelegraphFillTransparency = 0.5,
		-- On landing, for party members within ImpactRange of it; the shake
		-- fades to nothing at ImpactRange.
		LandSound = "Keyboard/Slime",
		LandShake = 0.3,
		ImpactRange = 45,
		DustColor = Color3.fromRGB(120, 220, 60),
		DustParticles = 30,
	},

	-- Through the wind-up it rears RearLean degrees back; HitDelay seconds
	-- before the first hit it lurches LurchLean degrees forward over
	-- LurchTime and sprays until its last tick (the attack's Ticks and
	-- TickInterval), then straightens up over SettleTime. The first hit is
	-- still at the attack's Windup.
	Cone = {
		RearLean = 15,
		LurchLean = 20,
		LurchTime = 0.12,
		-- Seconds from the spray starting to the first damage, so the
		-- particles are on their way when it lands. Under the attack's Windup.
		HitDelay = 0.3,
		SettleTime = 0.3,
		-- A player counts as hit only this many studs inside the cone's far
		-- edge and this many degrees inside its sides: the server sees players
		-- a moment late.
		EdgeGrace = 1,
		AngleGrace = 4,
		TelegraphColor = Color3.fromRGB(255, 50, 40),
		TelegraphTransparency = 0.75,
		TelegraphFillTransparency = 0.5,
		-- The spray: particles that cross the cone in BreathLifetime seconds.
		BreathColor = Color3.fromRGB(140, 200, 60),
		BreathTexture = "rbxasset://textures/particles/smoke_main.dds",
		BreathSize = 4,
		BreathLifetime = 0.5,
		BreathRate = 120,
		-- For party members within ImpactRange of its mouth; the shake fades
		-- to nothing at ImpactRange.
		BreathSound = "Slide",
		BreathShake = 0.25,
		ImpactRange = 45,
	},

	-- Through the wind-up (the pause) it lifts both arms ArmRaise degrees out
	-- to its sides over ArmRaiseTime, held stiff over its idle and walk
	-- animations, and twists WindBack degrees back. From its first hit it
	-- whips round at TurnsPerSecond through its ticks (the attack's Ticks and
	-- TickInterval), then slows to a stop and drops its arms over SettleTime.
	Spin = {
		-- Degrees up from where the arms hang; 60 is straight out on the
		-- Undead Scarecrow.
		ArmRaise = 60,
		-- Seconds; under the attack's Windup.
		ArmRaiseTime = 0.35,
		WindBack = 40,
		-- Turns a second at full speed. The total is rounded to whole turns,
		-- so it ends facing the way it started.
		TurnsPerSecond = 2.5,
		-- Seconds. The attack's Recovery must cover its ticks plus this.
		SettleTime = 0.6,
		-- The circle on the ground around it, as in JumpSmash. It stays up
		-- until the last tick.
		TelegraphColor = Color3.fromRGB(255, 50, 40),
		TelegraphTransparency = 0.75,
		TelegraphFillTransparency = 0.5,
		-- Sound names are under SoundService.SFX ("Folder/Name" works). The
		-- wind-up sound plays as the circle appears; the spin sound on every
		-- tick, SpinPitchStep higher each time (0.06 = 6% faster per tick), up
		-- to SpinPitchMax times its normal speed.
		WindupSound = "ZombieGrowl",
		SpinSound = "Whoosh",
		SpinPitchStep = 0.06,
		SpinPitchMax = 1.4,
		-- Camera shake on every tick for party members within ImpactRange
		-- studs of it; it fades to nothing at ImpactRange.
		SpinShake = 0.3,
		ImpactRange = 45,
		-- Particles thrown off each arm on every tick.
		StrawColor = Color3.fromRGB(235, 200, 90),
		StrawParticles = 14,
	},
}

EnemyAttacksConfig.Kinds.FenceLine = {
	-- The pitchfork, from Shared.Assets.BossAttacks.<the attack's AssetFolder>.
	ForkAsset = "Pitchfork",
	-- Where the pitchfork's middle sits at the stab pose, in studs from the
	-- enemy's root (+X right, +Y up, -Z forward); it's welded to the right
	-- arm there. Its tines meet the ground StabReach (the attack's) ahead.
	-- Set for the Undead Scarecrow; another enemy needs its own.
	ForkOffset = Vector3.new(-0.6, -2.7, -8.6),
	-- Arm poses (Common/Arms), degrees from hanging: overhead through the
	-- wind-up, down in front at the stab. ArmSide turns them in so the hands
	-- meet on the shaft.
	RaisedForward = 150,
	StabForward = 60,
	ArmSide = -40,
	-- Seconds: lifting the pitchfork from the attack's start, and slamming it
	-- down ending at the Windup (both within the Windup); putting it away
	-- after the last fence (the attack's Recovery covers it).
	RaiseTime = 0.45,
	SlamTime = 0.18,
	SettleTime = 0.5,
	-- Degrees the body tips back while it's raised, and forward at the stab.
	RaiseLean = 8,
	StabLean = 10,

	-- The fences, from the same folder, one per SegmentSpacing (the
	-- attack's) along the line, sunk FenceSink studs into the ground and
	-- turned up to FenceYawJitter degrees at random. Each bursts up over
	-- RiseTime seconds; they stand HoldTime seconds after the last, then fade
	-- over FadeTime, sinking FadeSink of their height. FenceCollides makes
	-- them solid to players while they stand: each once it has risen and the
	-- player is out of it. Shots and shells pass through either way.
	FenceAsset = "BrokenFenceTrap",
	FenceSink = 0.3,
	FenceYawJitter = 8,
	RiseTime = 0.22,
	HoldTime = 3,
	FadeTime = 0.8,
	FadeSink = 0.6,
	FenceCollides = true,

	TelegraphColor = Color3.fromRGB(255, 50, 40),
	TelegraphTransparency = 0.75,
	TelegraphFillTransparency = 0.5,

	-- The stab, for party members within ImpactRange studs of it: sound
	-- (under SoundService.SFX), a shake that fades to nothing at ImpactRange,
	-- and DustParticles of dust.
	LandSound = "GroundSmash",
	LandShake = 0.5,
	ImpactRange = 45,
	DustColor = Color3.fromRGB(150, 120, 80),
	DustParticles = 30,
	-- Each fence bursting up: dust, a sound FencePitchStep higher than the
	-- last (up to FencePitchMax times normal speed), and a small shake. A list
	-- of sounds plays one at random per fence.
	FenceDustParticles = 12,
	FenceSound = { "FenceLine/FenceBoard1", "FenceLine/FenceBoard2" },
	FencePitchStep = 0.05,
	FencePitchMax = 1.4,
	FenceShake = 0.12,
}

EnemyAttacksConfig.Kinds.StrawBurst = {
	-- The spin, as Spin's (Common/Whirl): arms ArmRaise degrees out over
	-- ArmRaiseTime and WindBack degrees of twist through the wind-up, then
	-- TurnsPerSecond from the first throw to the last, slowing to a stop over
	-- SettleTime (the attack's Recovery covers it).
	ArmRaise = 60,
	ArmRaiseTime = 0.35,
	WindBack = 40,
	TurnsPerSecond = 2.5,
	SettleTime = 0.6,

	-- The straw, from Shared.Assets.BossAttacks.<the attack's AssetFolder>.
	ClumpAsset = "StrawBurstCluster",
	-- Each clump is thrown FlightTime seconds before it lands (under the
	-- attack's Windup), from ThrowHeight studs above the enemy's root, on an
	-- arc ArcHeight studs high, at ClumpScale of the straw's size.
	FlightTime = 0.9,
	-- Seconds before each throw the server picks where it lands (aimed at
	-- where a player is then), so the spot reaches clients before they draw
	-- the throw, even on a slow connection. The server ticks every 0.1s, so
	-- it's picked up to 0.1s earlier still. At least one tick (0.1).
	AimAhead = 0.3,
	ThrowHeight = 9,
	ArcHeight = 16,
	ClumpScale = 0.4,
	-- Where it lands the straw bursts up full size over BurstRiseTime,
	-- sunk BurstSink studs, stands BurstLinger seconds and sinks away over
	-- BurstFadeTime.
	BurstSink = 0.4,
	BurstRiseTime = 0.18,
	BurstLinger = 1.2,
	BurstFadeTime = 0.5,

	-- The circle where each clump lands, as in JumpSmash.
	TelegraphColor = Color3.fromRGB(255, 50, 40),
	TelegraphTransparency = 0.75,
	TelegraphFillTransparency = 0.5,

	-- Sounds under SoundService.SFX: each throw, and each burst for party
	-- members within ImpactRange studs (with a shake that fades to nothing
	-- at ImpactRange, and DustParticles of straw). A list plays one at
	-- random each time, so a run of landings doesn't repeat.
	ThrowSound = "Slide",
	LandSound = { "StrawBurst/HayLand1", "StrawBurst/HayLand2" },
	LandShake = 0.3,
	ImpactRange = 45,
	DustColor = Color3.fromRGB(235, 200, 90),
	DustParticles = 20,
}

-- The Swampjaw's shoulders (Common/Arms): "Shoulder_R"/"Shoulder_L" swing
-- forward about X, the same way for both arms. 90 forward is straight ahead.
local SWAMPJAW_ARMS = { Joints = { "Shoulder_R", "Shoulder_L" }, Forward = Vector3.xAxis, Side = Vector3.zAxis, Mirror = false }

EnemyAttacksConfig.Kinds.Charge = {
	-- Through the wind-up it sinks CrouchDepth studs, tips CrouchLean degrees
	-- forward and opens its jaws JawOpen degrees (Common/Jaw: JawJoint about
	-- JawAxis); it charges tipped DashLean degrees. At the end it snaps its
	-- jaws shut over SnapTime and straightens up over SettleTime (the
	-- attack's Recovery covers DashTime plus this).
	CrouchDepth = 1.2,
	CrouchLean = 12,
	DashLean = 18,
	JawOpen = 35,
	JawJoint = "Jaw",
	JawAxis = Vector3.xAxis,
	SnapTime = 0.08,
	SettleTime = 0.5,
	-- Seconds one of its animations fades into the next (crouch to charge,
	-- charge to snap), when it has them.
	AnimationBlend = 0.05,
	TelegraphColor = Color3.fromRGB(255, 50, 40),
	TelegraphTransparency = 0.75,
	TelegraphFillTransparency = 0.5,
	-- Sounds under SoundService.SFX: a growl as the strip appears, the snap
	-- at the end (with SnapParticles of mud and a shake for party members
	-- within ImpactRange studs, fading to nothing at ImpactRange).
	WindupSound = "ZombieGrowl",
	SnapSound = "CartoonPunch",
	SnapShake = 0.45,
	SnapParticles = 20,
	ImpactRange = 45,
	-- Mud kicked up behind it while it charges: TrailParticles every
	-- TrailInterval seconds.
	DustColor = Color3.fromRGB(95, 110, 60),
	TrailParticles = 6,
	TrailInterval = 0.05,
	-- With more than one of the attack's Dashes: seconds before a charge ends
	-- that the server picks the next one, so it reaches clients before its
	-- strip shows. At least one server tick (0.1), under DashTime. Each
	-- charge it turns from ends with SkidSound (default its SnapSound).
	AimAhead = 0.3,
	-- With the attack's TrailTime (a burning trail): TrailAsset copies
	-- (Shared.Assets.BossAttacks.<AssetFolder>) at TrailScale of their size,
	-- laid end to end along each charge, sinking away over SinkTime once it
	-- stops burning.
	TrailScale = 1,
	SinkTime = 0.4,
}

EnemyAttacksConfig.Kinds.MudBomb = {
	-- Arms (Common/Arms, ArmRig) heave the mud RaisedForward degrees overhead
	-- through LaunchTime seconds (under the attack's Windup) while it tips
	-- RearLean back; it hurls over ThrowTime to ThrowForward, tipping
	-- ThrowLean forward, then lowers its arms over SettleTime.
	ArmRig = SWAMPJAW_ARMS,
	RaisedForward = 165,
	ThrowForward = 70,
	RearLean = 10,
	ThrowLean = 14,
	LaunchTime = 0.7,
	ThrowTime = 0.15,
	SettleTime = 0.5,
	-- The mud ball, from Shared.Assets.BossAttacks.<the attack's
	-- AssetFolder>, at ProjectileScale of its size, thrown from between its
	-- HandParts on an arc ArcHeight studs high.
	ProjectileAsset = "MudProjectile",
	ProjectileScale = 0.6,
	HandParts = { "Hand_R", "Hand_L" },
	ArcHeight = 18,
	-- The puddle it leaves, from the same folder, sized to the attack's
	-- PuddleRadius, sunk PuddleSink studs, spreading out over
	-- PuddleSpreadTime and fading over its last PuddleFadeTime seconds.
	PuddleAsset = "MudPuddle",
	PuddleSink = 0.2,
	PuddleSpreadTime = 0.25,
	PuddleFadeTime = 0.6,
	-- The circle where each lands, as in JumpSmash.
	TelegraphColor = Color3.fromRGB(255, 50, 40),
	TelegraphTransparency = 0.75,
	TelegraphFillTransparency = 0.5,
	-- Sounds under SoundService.SFX: the throw, and each splash for party
	-- members within ImpactRange studs (with a shake fading to nothing at
	-- ImpactRange, and DustParticles of mud).
	ThrowSound = "Slide",
	LandSound = "Keyboard/Slime",
	LandShake = 0.35,
	ImpactRange = 60,
	DustColor = Color3.fromRGB(95, 80, 50),
	DustParticles = 30,
}

EnemyAttacksConfig.Kinds.Quake = {
	-- Arms (Common/Arms, ArmRig) go RaisedForward degrees overhead over
	-- RaiseTime while it tips RearLean back and roars (jaws JawOpen degrees,
	-- Common/Jaw); over SlamTime, ending at the attack's Windup, they slam to
	-- SlamForward as it tips SlamLean forward and drops SlamDrop studs. It
	-- holds HoldTime, then straightens up over SettleTime.
	ArmRig = SWAMPJAW_ARMS,
	RaisedForward = 165,
	SlamForward = 45,
	RearLean = 12,
	SlamLean = 16,
	SlamDrop = 1.5,
	JawOpen = 30,
	JawJoint = "Jaw",
	JawAxis = Vector3.xAxis,
	RaiseTime = 0.5,
	SlamTime = 0.15,
	HoldTime = 0.35,
	SettleTime = 0.5,
	-- The ring: RingSegments low blocks RingHeight studs tall (low enough to
	-- jump), RingThickness of the attack's RingWidth deep, fading out over
	-- its last RingFadeDistance studs.
	RingSegments = 36,
	RingHeight = 1.4,
	RingThickness = 0.5,
	RingColor = Color3.fromRGB(110, 90, 55),
	RingMaterial = Enum.Material.Slate,
	RingFadeDistance = 8,
	-- Debris from Shared.Assets.BossAttacks.<the attack's AssetFolder>:
	-- DebrisPerBurst chunks off the ring every DebrisInterval seconds and
	-- SlamDebris at its feet on the slam, thrown up at about DebrisSpeed and
	-- out at DebrisSpread studs a second, fading over DebrisLife seconds.
	DebrisAssets = { "SlamDebris_Small", "SlamDebris_Medium", "SlamDebris_Large" },
	-- The chunks' size against the assets'.
	DebrisScale = 1,
	-- A whirlpool (the attack sets PullRadius): SwirlSegments SwirlAssets
	-- (from the attack's folder) turn SwirlSpin radians a second round it,
	-- SwirlLift studs above the ground, tightening to SwirlEndShare of the
	-- radius by the slam, with SwirlSound as it opens. The pull stops
	-- PullStopShort studs from the middle.
	SwirlAsset = "FoamStrip",
	SwirlSegments = 10,
	SwirlSpin = 2.2,
	SwirlLift = 0.4,
	SwirlEndShare = 0.25,
	SwirlSound = "Whoosh",
	PullStopShort = 6,
	DebrisPerBurst = 3,
	DebrisInterval = 0.08,
	SlamDebris = 6,
	DebrisSpeed = 40,
	DebrisSpread = 8,
	DebrisLife = 0.9,
	-- How far it will reach, shown through the wind-up.
	TelegraphColor = Color3.fromRGB(255, 50, 40),
	TelegraphTransparency = 0.85,
	TelegraphFillTransparency = 0.7,
	-- Sounds under SoundService.SFX: the roar as it rears up, and the slam
	-- for party members within ImpactRange studs (a shake fading to nothing
	-- at ImpactRange, DustParticles of mud and the camera pushed SlamPush
	-- studs in).
	RoarSound = "ZombieGrowl",
	LandSound = "GroundSmash",
	LandShake = 0.9,
	SlamPush = 1.5,
	ImpactRange = 70,
	DustColor = Color3.fromRGB(95, 80, 50),
	DustParticles = 45,
}

-- The Pharaoh Mummy's shoulders (Common/Arms): "UpperArm_R"/"UpperArm_L"
-- swing forward about X, the same way for both, like the Swampjaw's. Its
-- Bandage Lash moves only the right one.
local PHARAOH_ARMS = { Joints = { "UpperArm_R", "UpperArm_L" }, Forward = Vector3.xAxis, Side = Vector3.zAxis, Mirror = false }
local PHARAOH_RIGHT_ARM = { Joints = { "UpperArm_R" }, Forward = Vector3.xAxis, Side = Vector3.zAxis, Mirror = false }

EnemyAttacksConfig.Kinds.Eruption = {
	-- Arms (Common/Arms, ArmRig) go RaisedForward degrees overhead over
	-- RaiseTime while it tips RearLean back; over SlamTime, ending at the
	-- attack's Windup, they drive down to SlamForward as it tips SlamLean
	-- forward and drops SlamDrop studs. It holds through its waves plus
	-- HoldTime, then straightens up over SettleTime.
	ArmRig = PHARAOH_ARMS,
	RaisedForward = 160,
	SlamForward = 35,
	RearLean = 10,
	SlamLean = 18,
	SlamDrop = 2,
	RaiseTime = 0.5,
	SlamTime = 0.15,
	HoldTime = 0.3,
	SettleTime = 0.5,
	-- Seconds before its wave each slice lights up and fills (under the
	-- attack's Windup, so the first wave is warned too).
	TelegraphTime = 0.9,
	TelegraphColor = Color3.fromRGB(255, 50, 40),
	TelegraphTransparency = 0.8,
	TelegraphFillTransparency = 0.55,
	-- The spikes, from Shared.Assets.BossAttacks.<the attack's AssetFolder>,
	-- at SpikeScale of the asset's size (give or take SpikeScaleJitter),
	-- sunk SpikeSink studs. They spread from SpikeInnerRadius studs out to the
	-- attack's Radius, kept SliceMargin of a slice's width inside its edges
	-- (0.2 = a fifth), so each slice reads clearly. Each bursts up over
	-- RiseTime, stands SpikeHold seconds and sinks away over SinkTime.
	SpikeAsset = "SandEruptionCluster",
	SpikeScale = 0.55,
	SpikeScaleJitter = 0.15,
	SpikeSink = 0.8,
	SpikeInnerRadius = 6,
	SliceMargin = 0.2,
	RiseTime = 0.2,
	SpikeHold = 0.8,
	SinkTime = 0.45,
	-- Each spike throws SpikeDustParticles of sand; each wave plays its
	-- landing (sound under SoundService.SFX, a shake fading to nothing at
	-- ImpactRange, DustParticles) at the spike nearest the local player.
	DustColor = Color3.fromRGB(214, 180, 120),
	SpikeDustParticles = 8,
	DustParticles = 20,
	LandSound = "PharaohMummy/SandEruption",
	LandShake = 0.6,
	ImpactRange = 60,
}

EnemyAttacksConfig.Kinds.Lash = {
	-- The bandage (a strip with bones, Common/BoneStrip) and the knot on its
	-- tip, from Shared.Assets.BossAttacks.<the attack's AssetFolder>. The
	-- tip is drawn at TipScale of its size, turned by TipTurn from the
	-- bandage's end (-Z along the bandage toward the tip).
	StripAsset = "Bandage",
	TipAsset = "BandageSnareTip",
	TipScale = 0.3,
	TipTurn = CFrame.Angles(0, math.rad(90), 0),
	-- It leaves from the lower end of this part of the boss's model, and the
	-- tip drops to AimHeight studs above the ground by full reach.
	HandPart = "Hand_R",
	AimHeight = 3,
	-- Rolled up in the hand: CoilRadius studs round, each turn CoilGrowth
	-- studs wider per stud of bandage. CoilSpare is the least bandage kept
	-- rolled up, in studs, past the reach and the wrap.
	CoilRadius = 0.6,
	CoilGrowth = 0.01,
	CoilSpare = 1,
	-- While it flies the bandage ripples RippleAmplitude studs, RippleWaves
	-- radians of wave a stud, travelling at RippleSpeed; the ripple dies
	-- over RippleFade seconds once it's out.
	RippleAmplitude = 0.9,
	RippleWaves = 0.9,
	RippleSpeed = 30,
	RippleFade = 0.15,
	-- Nobody caught: it hangs out OutHoldTime seconds, then reels back over
	-- RetractTime.
	OutHoldTime = 0.25,
	RetractTime = 0.3,
	-- Someone caught: the bandage glides onto them over CatchGlide seconds
	-- and coils WrapLength studs of itself round them over WrapTime, a
	-- spiral WrapPadding studs out from their root, starting WrapTop studs
	-- above it and dropping WrapPitch studs per stud of bandage. It lets go
	-- WrapHold seconds after the catch and reels back over RetractTime.
	CatchGlide = 0.1,
	WrapLength = 9,
	WrapTime = 0.3,
	WrapPadding = 0.7,
	WrapTop = 1.2,
	WrapPitch = 0.14,
	WrapHold = 0.9,
	-- The right arm by hand (Common/Arms, ArmRig), degrees forward from
	-- hanging: pulled back through the wind-up, flung forward over ThrowTime
	-- as it leaves, yanked back over YankTime when it catches someone.
	ArmRig = PHARAOH_RIGHT_ARM,
	PullbackForward = -35,
	ThrowForward = 95,
	ThrowTime = 0.12,
	YankForward = 20,
	YankTime = 0.25,
	TelegraphColor = Color3.fromRGB(255, 50, 40),
	TelegraphTransparency = 0.75,
	TelegraphFillTransparency = 0.5,
	-- Sounds under SoundService.SFX for party members within ImpactRange
	-- studs: as it winds up, the crack as it leaves, and the catch (with a
	-- CatchShake for the caught player).
	WindupSound = "PharaohMummy/LashWindup",
	CrackSound = "PharaohMummy/LashCrack",
	CatchSound = "PharaohMummy/LashCatch",
	CatchShake = 0.5,
	ImpactRange = 70,
}

EnemyAttacksConfig.Kinds.DropRain = {
	-- Arms (Common/Arms, ArmRig) rise RaisedForward degrees forward and
	-- RaisedSide out over RaiseTime while it tips RearLean back, held until
	-- the last drop lands, then lowered over SettleTime.
	ArmRig = PHARAOH_ARMS,
	RaisedForward = 150,
	RaisedSide = 25,
	RearLean = 8,
	RaiseTime = 0.5,
	SettleTime = 0.5,
	-- What falls, from Shared.Assets.BossAttacks.<the attack's AssetFolder>,
	-- at DropScale of its size, sunk DropSink studs once landed. Its circle
	-- shows FallTime seconds before it lands (under the attack's Windup), as
	-- it starts falling from DropHeight studs up, tipped up to FallTilt
	-- degrees and straightening as it falls.
	DropAsset = "Sarcophagus",
	DropScale = 1,
	DropSink = 0.3,
	FallTime = 1.2,
	DropHeight = 70,
	FallTilt = 12,
	-- Seconds before a wave's circles show the server picks its spots, so
	-- they reach clients in time. At least one server tick (0.1).
	AimAhead = 0.3,
	-- Landed, it stands StandTime seconds (solid once the player is out of
	-- it), then crumbles over CrumbleTime: CrumbleParticles of sand and a
	-- sound, sinking CrumbleSink of its height as it fades.
	StandTime = 4,
	CrumbleTime = 0.6,
	CrumbleSink = 0.7,
	-- A scattered drop's spot (ScatterCount) is tried SpotTries times to land
	-- two Radii from the wave's others.
	SpotTries = 6,
	-- With a LandAsset on the attack (none by default: the drop itself
	-- stands), what's left standing once it shatters: at LandScale of its
	-- size, sunk LandSink studs.
	LandScale = 1,
	LandSink = 0.4,
	CrumbleColor = Color3.fromRGB(214, 180, 120),
	CrumbleParticles = 25,
	TelegraphColor = Color3.fromRGB(255, 50, 40),
	TelegraphTransparency = 0.75,
	TelegraphFillTransparency = 0.5,
	-- Sounds under SoundService.SFX for party members within ImpactRange
	-- studs: the fall (once a wave), each landing (with a shake fading to
	-- nothing at ImpactRange and DustParticles) and each crumble.
	FallSound = "PharaohMummy/CoffinFall",
	LandSound = "PharaohMummy/CoffinLand",
	CrumbleSound = "PharaohMummy/CoffinCrumble",
	LandShake = 0.5,
	ImpactRange = 70,
	DustColor = Color3.fromRGB(214, 180, 120),
	DustParticles = 30,
	-- With the attack's Sprout (a mine): the PrimeAsset swapped in PrimeTime
	-- seconds before it goes off, blinking to BlinkTransparency every
	-- BlinkPeriod seconds, then a fireball of BurstColor lasting BurstTime.
	PrimeTime = 0.6,
	BlinkPeriod = 0.1,
	BlinkTransparency = 0.5,
	BurstColor = Color3.fromRGB(150, 255, 120),
	BurstTime = 0.4,
}

-- The Thornstalker's shoulders: the same joint names and axes as the
-- Pharaoh Mummy's ("UpperArm_R"/"UpperArm_L", forward about X).
local THORNSTALKER_ARMS = PHARAOH_ARMS

EnemyAttacksConfig.Kinds.Spokes = {
	-- Arms (Common/Arms, ArmRig) go RaisedForward degrees up over RaiseTime
	-- while it rears RearLean back; over SlamTime, ending at the attack's
	-- Windup, they slam to SlamForward as it tips SlamLean forward and drops
	-- SlamDrop studs (the stomp). Each later wave it dips DipDepth studs over
	-- DipTime seconds. It holds HoldTime after the last wave, then straightens
	-- up over SettleTime.
	ArmRig = THORNSTALKER_ARMS,
	RaisedForward = 140,
	SlamForward = 30,
	RearLean = 10,
	SlamLean = 14,
	SlamDrop = 1.5,
	RaiseTime = 0.5,
	SlamTime = 0.15,
	DipDepth = 1,
	DipTime = 0.3,
	HoldTime = 0.3,
	SettleTime = 0.5,
	-- Seconds before its wave each lane lights up and fills (within the
	-- attack's Windup and TickInterval).
	TelegraphTime = 0.9,
	TelegraphColor = Color3.fromRGB(255, 50, 40),
	TelegraphTransparency = 0.8,
	TelegraphFillTransparency = 0.55,
	-- The roots, from Shared.Assets.BossAttacks.<the attack's AssetFolder>:
	-- RootAsset segments laid end to end along each lane (its X along the
	-- lane), at RootScale of its size on each axis (X along, Y up, Z across),
	-- sunk RootSink studs. Each bursts up over RiseTime, stands RootHold
	-- seconds and sinks away over SinkTime. A TipAsset clump at TipScale
	-- bursts up at the end of each lane as the run reaches it.
	RootAsset = "RootLineSegment",
	RootScale = Vector3.new(0.6, 0.75, 1.3),
	TipAsset = "RootSnareCluster",
	TipScale = 0.45,
	RootSink = 0.6,
	RiseTime = 0.18,
	RootHold = 0.7,
	SinkTime = 0.45,
	-- Each segment throws RootDustParticles of dirt; each tip
	-- TipLeafParticles of leaves.
	DustColor = Color3.fromRGB(110, 80, 50),
	LeafColor = Color3.fromRGB(110, 170, 60),
	RootDustParticles = 5,
	TipLeafParticles = 12,
	-- Sounds under SoundService.SFX, for party members within ImpactRange
	-- studs: each stomp (LandSound, with LandShake and DustParticles at its
	-- feet), and each row of roots (RootSound, a list plays one at random,
	-- RootPitchStep faster per row out to RootPitchMax, with RootShake). The
	-- shakes fade to nothing at ImpactRange.
	LandSound = "Boss Stomp",
	LandShake = 0.6,
	DustParticles = 25,
	RootSound = { "FenceLine/FenceBoard1", "FenceLine/FenceBoard2" },
	RootPitchStep = 0.08,
	RootPitchMax = 1.4,
	RootShake = 0.15,
	ImpactRange = 60,
	-- SegmentStyle: "Rise" (roots or crystals burst up, as above), "Explode"
	-- or "Rift". Explode: a fireball every SegmentSpacing studs along the
	-- lane, ExplodeRadius studs across at the full swell, ExplodeLift studs
	-- above the ground, fading over ExplodeTime with ExplodeParticles sparks,
	-- and one TipExplodeRadius across at each lane's end with TipSound. With
	-- LavaBlast each goes off over a lava blast (Common/LavaEffects) of that
	-- radius, the fireball shrunk to ExplodeCoreShare of it and lasting
	-- ExplodeCoreTimeShare of ExplodeTime. Rift: the lane burns open as a
	-- crack of lava (Common/LavaEffects), SegmentSpacing-stud stretches laid
	-- flush end to end, rising over RiseTime, standing RootHold (or while the
	-- lane burns) and sinking over SinkTime. RootSound plays per row.
	SegmentStyle = "Rise",
	SegmentSpacing = 7,
	ExplodeRadius = 4.5,
	TipExplodeRadius = 8,
	ExplodeLift = 2,
	ExplodeColor = Color3.fromRGB(255, 130, 40),
	ExplodeTime = 0.4,
	ExplodeParticles = 10,
	LavaBlast = false,
	ExplodeCoreShare = 1,
	ExplodeCoreTimeShare = 1,
	TipSound = "Explosion",
}

EnemyAttacksConfig.Kinds.RollingLog = {
	-- Seconds: ripping the log up into its hands from the attack's start, and
	-- bowling it down onto the lane, ending at the attack's Windup (both
	-- within it). It straightens up over SettleTime after.
	LiftTime = 0.6,
	ThrowTime = 0.3,
	SettleTime = 0.6,
	-- Arms (Common/Arms, ArmRig) come RaisedForward degrees up overhead as it
	-- lifts, tipping RearLean back, and swing down to BowlForward, tipping
	-- BowlLean forward, as it bowls.
	ArmRig = THORNSTALKER_ARMS,
	RaisedForward = 165,
	BowlForward = 60,
	RearLean = 10,
	BowlLean = 18,
	-- The log, from Shared.Assets.BossAttacks.<the attack's AssetFolder>, at
	-- LogScale of its size (its X is its length; the attack's HitWidth
	-- should match it). It's ripped from RipForward studs in front of the
	-- boss and held at HoldOffset studs from its root (+Y up, -Z forward),
	-- shaking HoldShake studs; bowled on an arc ThrowArc studs high. Rolling,
	-- it bounces up to RollBounce studs on its rough sides.
	LogAsset = "RollingLog",
	LogScale = 1,
	RipForward = 6,
	HoldOffset = Vector3.new(0, 11, -1),
	HoldShake = 0.15,
	ThrowArc = 4,
	RollBounce = 0.25,
	TelegraphColor = Color3.fromRGB(255, 50, 40),
	TelegraphTransparency = 0.75,
	TelegraphFillTransparency = 0.5,
	-- Dirt: RipParticles where it's ripped up, DustParticles where it lands
	-- and smashes, TrailParticles every TrailInterval seconds as it rolls.
	DustColor = Color3.fromRGB(110, 80, 50),
	RipParticles = 25,
	DustParticles = 25,
	TrailParticles = 4,
	TrailInterval = 0.06,
	-- The smash at the end of the lane: Chunks of ChunkAssets at ChunkScale,
	-- thrown up at about ChunkSpeed and out at ChunkSpread studs a second,
	-- fading over ChunkLife seconds, and SmashLeafParticles of leaves.
	ChunkAssets = { "BarkChunkA", "BarkChunkB" },
	Chunks = 6,
	ChunkScale = 0.6,
	ChunkSpeed = 35,
	ChunkSpread = 10,
	ChunkLife = 1.2,
	LeafColor = Color3.fromRGB(110, 170, 60),
	SmashLeafParticles = 20,
	-- Sounds under SoundService.SFX, for party members within ImpactRange
	-- studs: the rip, the landing (LandSound with LandShake), the rumble as
	-- it rolls (stopped at the smash), and the smash (with SmashShake). The
	-- shakes fade to nothing at ImpactRange.
	RipSound = "GroundSmash",
	LandSound = "Boss Stomp",
	LandShake = 0.5,
	RollSound = "Proximity/WallMoving",
	SmashSound = "PharaohMummy/CoffinCrumble",
	SmashShake = 0.4,
	ImpactRange = 70,
}

EnemyAttacksConfig.Kinds.Blast = {
	-- The glowing part that charges (the Motor6D moving it, by name): it
	-- swells to CoreGrow times its size and lights up CoreLight bright out to
	-- CoreLightRange studs in CoreColor, then settles back over SettleTime.
	-- Without one, the blast leaves MuzzleHeight studs above its root.
	CorePart = "Core",
	CoreGrow = 1.8,
	CoreColor = Color3.fromRGB(255, 200, 80),
	CoreLight = 8,
	CoreLightRange = 24,
	MuzzleHeight = 4,
	-- The blast: a neon beam from the core to BeamFloat studs above the
	-- ground at its front, BeamWidthShare of the lane's HitWidth across and
	-- BeamFlatness of that tall, with a white-hot middle BeamCoreShare of its
	-- width. It stays BlastHold seconds after reaching the end (the attack's
	-- BlastHold is its hazard's too), then fades over FadeTime. Sparks burst
	-- at its front every SparkInterval seconds, SparkParticles each; a
	-- MuzzleFlashRadius fireball flashes at the core as it fires.
	BeamColor = Color3.fromRGB(255, 120, 30),
	BeamCoreColor = Color3.fromRGB(255, 245, 210),
	BeamTransparency = 0.25,
	BeamWidthShare = 0.85,
	BeamFlatness = 0.6,
	BeamCoreShare = 0.4,
	BeamFloat = 1.5,
	BlastHold = 0.25,
	FadeTime = 0.35,
	SparkInterval = 0.05,
	SparkParticles = 8,
	MuzzleFlashRadius = 4,
	-- The beam's look: the BeamTemplate effect in Shared.Assets.Effects (its
	-- Beams' WidthShare attributes are shares of the width above, Tint "Beam" /
	-- "Core" takes BeamColor / BeamCoreColor; false draws the two neon boxes
	-- instead). Its width shimmers by BeamFlicker (a share of it), BeamFlickerRate
	-- radians a second. A Ring leaves the core every
	-- RingInterval seconds while the blast runs, travelling RingReach of the
	-- beam's length over RingTravelTime and growing from RingStartShare to
	-- RingEndShare of the width as it fades. The beam leaves the core part
	-- BeamStartShare of the core's smaller side across and widens to the full
	-- width at the ground. A template without a Ring part sends no rings.
	BeamTemplate = "CoreBeam",
	-- "Template" (the BeamTemplate effect as above) or "Laser" (the
	-- BeamTemplate is an animated laser model drawn by Common/LaserModel, which
	-- ignores the Ring and BeamStart fields; tunables in LASER_BEAM).
	BeamStyle = "Template",
	BeamStartShare = 1,
	BeamFlicker = 0.05,
	BeamFlickerRate = 45,
	RingInterval = 0.09,
	RingTravelTime = 0.35,
	RingReach = 0.55,
	RingStartShare = 0.4,
	RingEndShare = 1.6,
	-- The code pose: tipped RearLean degrees back through the charge, then
	-- FireLean forward and pushed Recoil studs back as it fires, settling over
	-- SettleTime.
	RearLean = 12,
	FireLean = 10,
	Recoil = 1.5,
	SettleTime = 0.6,
	TelegraphColor = Color3.fromRGB(255, 50, 40),
	TelegraphTransparency = 0.75,
	TelegraphFillTransparency = 0.5,
	-- Sounds under SoundService.SFX: the charge (for a local player within
	-- ImpactRange), and the shot (with FireShake and the camera pushed
	-- FirePush studs in, fading to nothing at ImpactRange).
	ChargeSound = "Sparkle",
	FireSound = "Explosion",
	FireShake = 0.8,
	FirePush = 1.5,
	ImpactRange = 90,
}

EnemyAttacksConfig.Kinds.Volcano = {
	-- The volcano (a MeshPart; its children, the lava and the crater's smoke,
	-- move with it; a "Crater" Attachment marks where blobs leave), sunk
	-- VolcanoSink studs into the ground. It rises over RiseTime (the attack's
	-- Recovery covers it), juddering RiseJudder studs side to side as it
	-- comes up, and crumbles into the ground over CrumbleTime when the boss
	-- dies. BossClearance: extra studs kept between it and the boss when the
	-- middle of the area is too close to it.
	VolcanoAsset = "Volcano",
	VolcanoSink = 0.5,
	-- Server timing: each blob's spot is picked LaunchLead seconds before it
	-- leaves the crater, so word reaches clients before its circle is due; a
	-- random spot is tried SpotTries times to land clear of the volcano; a
	-- landed blob's record is kept DropKeep seconds for late hit reports
	-- (above the hazards' late-report window, checked at load).
	LaunchLead = 0.25,
	SpotTries = 8,
	DropKeep = 3,
	RiseTime = 2,
	RiseJudder = 0.6,
	CrumbleTime = 1.2,
	BossClearance = 4,
	-- Rocks off it as it rises: DebrisPerBurst of DebrisAssets every
	-- DebrisInterval seconds from its edge, RisenDebris more as it's up, at
	-- DebrisScale of their size, thrown up at about DebrisSpeed and out at
	-- DebrisSpread studs a second, fading over DebrisLife seconds.
	DebrisAssets = { "EruptionRock" },
	DebrisScale = 0.35,
	DebrisPerBurst = 2,
	DebrisInterval = 0.15,
	RisenDebris = 8,
	DebrisSpeed = 45,
	DebrisSpread = 14,
	DebrisLife = 1.4,
	-- The cutscene camera (for players standing in the area): it eases over
	-- CameraEaseTime from where it was to CameraDistance studs from the
	-- volcano on the player's side and CameraHeight up, looking at
	-- CameraLookHeight up it, creeping CameraCreep studs in as it rises, and
	-- eases back at the end.
	CameraEaseTime = 0.6,
	CameraDistance = 48,
	CameraCreep = 10,
	CameraHeight = 18,
	CameraLookHeight = 9,
	-- The blobs: BlobAsset at BlobScale, arcing ArcHeight studs up out of the
	-- crater and tumbling up to BlobSpin radians a second; LaunchParticles
	-- of LavaColor puff from the crater as each leaves.
	BlobAsset = "LavaBlob",
	BlobScale = 1,
	ArcHeight = 30,
	BlobSpin = 8,
	LavaColor = Color3.fromRGB(255, 110, 20),
	LaunchParticles = 10,
	-- Each landing: SplashAsset at SplashScale pops up over SplashPopTime,
	-- sunk SplashSink studs, then sinks and fades over SplashTime, with
	-- SplashParticles of lava and the landing's dust, sound and shake.
	SplashAsset = "LavaSplash",
	SplashScale = 1,
	SplashPopTime = 0.15,
	SplashSink = 0.3,
	SplashTime = 0.8,
	SplashParticles = 16,
	-- The code pose: arms RaisedForward degrees up over RaiseTime, tipping
	-- RearLean back; over SlamTime, ending at Windup, they slam to
	-- SlamForward as it tips SlamLean forward and drops SlamDrop studs; it
	-- straightens up over SettleTime before the end.
	ArmRig = PHARAOH_ARMS,
	RaisedForward = 170,
	SlamForward = 40,
	RearLean = 12,
	SlamLean = 18,
	SlamDrop = 1.5,
	RaiseTime = 0.5,
	SlamTime = 0.15,
	SettleTime = 0.5,
	TelegraphColor = Color3.fromRGB(255, 50, 40),
	TelegraphTransparency = 0.7,
	TelegraphFillTransparency = 0.45,
	-- Sounds under SoundService.SFX: the rumble as it rises (stopped if it's
	-- called off), the boom as it's up (RisenShake), each blob leaving the
	-- crater and each landing (LandSound, LandShake, DustParticles); the
	-- shakes fade to nothing at ImpactRange. RiseShake shakes every frame it
	-- rises.
	RiseSound = "Proximity/WallMoving",
	RisenSound = "GroundSmash",
	LaunchSound = "Slide",
	LandSound = "PharaohMummy/SandEruption",
	LandShake = 0.25,
	RiseShake = 0.08,
	RisenShake = 1,
	ImpactRange = 90,
	DustColor = Color3.fromRGB(70, 55, 50),
	DustParticles = 30,
	-- With the attack's PullRadius (a black hole): the pull stops this many
	-- studs from its middle.
	PullStopShort = 6,
}

EnemyAttacksConfig.Kinds.Sweep = {
	-- What crosses: MoverAsset copies from Shared.Assets.BossAttacks.<the
	-- attack's AssetFolder>, at MoverScale of their size, front (-Z) first,
	-- their width along X (a wall is tiled with them). They ride MoverLift
	-- studs up, rise out of the ground over RiseTime as they set off (and sink
	-- as long at the far edge), bob BobHeight studs and roll RollDegrees
	-- side to side BobSpeed radians a second.
	MoverAsset = "PirateShip",
	MoverScale = 1,
	MoverLift = 0,
	RiseTime = 0.5,
	BobHeight = 0.6,
	BobSpeed = 4,
	RollDegrees = 4,
	-- Each lane lights TelegraphTime seconds before its mover sets off (under
	-- the attack's Windup); a wall's gap lights in GapColor instead, never
	-- within GapEdgeMargin studs of the area's side.
	TelegraphTime = 1.4,
	TelegraphColor = Color3.fromRGB(255, 50, 40),
	TelegraphTransparency = 0.75,
	TelegraphFillTransparency = 0.5,
	GapColor = Color3.fromRGB(80, 220, 120),
	GapEdgeMargin = 6,
	-- Tries at a gap at least a gap's width from the last wall's before taking any.
	GapTries = 12,
	-- Spray: SprayParticles of SprayColor off a mover's front every
	-- SprayInterval seconds, and SetOffSpray chunks of SprayAssets thrown up
	-- where it sets off (about SpraySpeed up and SpraySpread out, studs a
	-- second, fading over SprayLife).
	SprayInterval = 0.12,
	SprayColor = Color3.fromRGB(200, 235, 255),
	SprayParticles = 6,
	SprayAssets = { "SplashShard_1", "SplashShard_2", "SplashShard_3" },
	SetOffSpray = 6,
	SpraySpeed = 30,
	SpraySpread = 10,
	SprayLife = 1,
	-- Sound under SoundService.SFX as each sets off (it plays while the mover
	-- crosses and fades out as it sinks, so a long or looped track works),
	-- with SetOffShake fading to nothing at ImpactRange studs.
	SetOffSound = "Proximity/Wave",
	SetOffShake = 0.3,
	ImpactRange = 90,
	-- The code pose: the right arm raised RaisedForward degrees over
	-- RaiseTime to call them, lowered over SettleTime after Windup.
	ArmRig = PHARAOH_RIGHT_ARM,
	RaisedForward = 165,
	RaiseTime = 0.4,
	SettleTime = 0.8,
	-- With the attack's LingerTime: the ground a wall has passed glows
	-- LingerColor, LingerTransparency see-through, until it stops hurting.
	LingerColor = Color3.fromRGB(120, 220, 90),
	LingerTransparency = 0.65,
}

EnemyAttacksConfig.Kinds.Enrage = {
	-- The cutscene camera (players standing in the area): it eases over
	-- CameraEaseTime to CameraDistance studs in front of the boss and
	-- CameraHeight up, looking up at CameraLookHeight on it, and back.
	CameraEaseTime = 0.6,
	CameraDistance = 26,
	CameraHeight = 3,
	CameraLookHeight = 16,
	-- The roar at Windup: a FlashColor flash over FlashTime seconds,
	-- BurstParticles of BurstColor BurstHeight studs up its body, RoarSound
	-- and RoarShake, fading to nothing at ImpactRange studs.
	FlashColor = Color3.fromRGB(255, 40, 30),
	FlashTime = 0.6,
	BurstColor = Color3.fromRGB(255, 50, 30),
	BurstHeight = 10,
	BurstParticles = 40,
	RoarSound = "ZombieGrowl",
	RoarShake = 1.2,
	ImpactRange = 100,
	-- The haze off it for the rest of the fight: a ParticleEmitter authored
	-- in Studio in the attack's AssetFolder, copied onto its root.
	AuraAsset = "EnrageAura",
	-- The code pose: tipped LookUpLean degrees back looking up through the
	-- wind-up, lurching RoarLean forward as it roars, settling by the end.
	LookUpLean = 22,
	RoarLean = 14,
}

EnemyAttacksConfig.Kinds.Roar = {
	-- The reach circle through the wind-up.
	TelegraphColor = Color3.fromRGB(255, 50, 40),
	TelegraphTransparency = 0.75,
	TelegraphFillTransparency = 0.5,
	-- The shockwave: a flat RingColor disc RingLift studs up swelling to the
	-- attack's Radius over RingTime as it fades from RingTransparency, and
	-- DustParticles of DustColor.
	RingColor = Color3.fromRGB(235, 220, 180),
	RingTransparency = 0.35,
	RingLift = 0.3,
	RingTime = 0.45,
	DustColor = Color3.fromRGB(200, 185, 150),
	DustParticles = 35,
	-- RoarSound under SoundService.SFX, with RoarShake and the camera pushed
	-- RoarPush studs, fading to nothing at ImpactRange studs.
	RoarSound = "ZombieGrowl",
	RoarShake = 1,
	RoarPush = 2,
	ImpactRange = 70,
	-- The code pose: rearing RearLean degrees back through the wind-up,
	-- lurching RoarLean forward as it roars, settling over SettleTime.
	RearLean = 16,
	RoarLean = 18,
	SettleTime = 0.6,
}

EnemyAttacksConfig.Kinds.Temple = {
	-- The pillar, from Shared.Assets.BossAttacks.<the attack's AssetFolder>,
	-- sized to the attack's PillarRadius and PillarHeight, sunk PillarSink
	-- studs.
	PillarAsset = "RisingPillar",
	PillarSink = 0.5,
	-- The ring rises one pillar after another over RiseStagger seconds from
	-- the slam, each over RiseTime juddering RiseJudder studs (a rebuilt one
	-- too). A warned pillar shudders WarnJudder studs. A fallen one crumbles
	-- over CrumbleTime.
	RiseStagger = 1.2,
	RiseTime = 0.8,
	RiseJudder = 0.5,
	WarnJudder = 0.35,
	CrumbleTime = 0.8,
	-- Server timing: each topple is picked ToppleLead seconds before its lane
	-- lights, so word reaches clients in time; a landed one's record is kept
	-- ToppleKeep seconds for late hit reports (checked at load).
	ToppleLead = 0.3,
	ToppleKeep = 3,
	-- Stone thrown up (Common/Debris): RiseDebris as each rises, LandDebris
	-- as one crashes, CrumbleDebris as it crumbles, of DebrisAssets at
	-- DebrisScale, about DebrisSpeed up and DebrisSpread out (studs a
	-- second), fading over DebrisLife.
	DebrisAssets = { "FallingRuinChunk" },
	DebrisScale = 0.25,
	RiseDebris = 3,
	LandDebris = 8,
	CrumbleDebris = 5,
	DebrisSpeed = 35,
	DebrisSpread = 12,
	DebrisLife = 1.2,
	-- The cutscene camera (players standing in the area): eased over
	-- CameraEaseTime to CameraDistance studs from the middle of the area on
	-- the player's side and CameraHeight up, looking at CameraLookHeight up.
	CameraEaseTime = 0.7,
	CameraDistance = 70,
	CameraHeight = 55,
	CameraLookHeight = 4,
	-- The code pose (Common/Stance.Slam).
	ArmRig = PHARAOH_ARMS,
	RaisedForward = 170,
	SlamForward = 40,
	RearLean = 12,
	SlamLean = 18,
	SlamDrop = 1.5,
	RaiseTime = 0.5,
	SlamTime = 0.15,
	SettleTime = 0.5,
	TelegraphColor = Color3.fromRGB(255, 50, 40),
	TelegraphTransparency = 0.7,
	TelegraphFillTransparency = 0.45,
	-- Sounds under SoundService.SFX: each rising (RiseShake), tipping, landing
	-- (LandShake, also the slam's) and crumbling; shakes fade to nothing at
	-- ImpactRange studs.
	RiseSound = "Proximity/WallMoving",
	TipSound = "Proximity/WallMoving",
	LandSound = "GroundSmash",
	CrumbleSound = "PharaohMummy/CoffinCrumble",
	RiseShake = 0.3,
	LandShake = 0.8,
	ImpactRange = 90,
	DustColor = Color3.fromRGB(190, 175, 140),
	DustParticles = 30,
}

-- The raise-then-slam pose the area attacks below share (Common/Stance):
-- arms RaisedForward degrees up over RaiseTime, tipping RearLean back; over
-- SlamTime, ending at Windup, they slam to SlamForward as it tips SlamLean
-- forward and drops SlamDrop studs; it holds HoldTime past its last strike,
-- then straightens up over SettleTime.
local AREA_SLAM = {
	ArmRig = PHARAOH_ARMS,
	RaisedForward = 160,
	SlamForward = 35,
	RearLean = 10,
	SlamLean = 16,
	SlamDrop = 1.5,
	RaiseTime = 0.5,
	SlamTime = 0.15,
	HoldTime = 0.3,
	SettleTime = 0.5,
}

-- Copies AREA_SLAM's fields into `kind`, under its own.
local function withSlam(kind)
	for field, value in AREA_SLAM do
		if kind[field] == nil then
			kind[field] = value
		end
	end
	return kind
end

EnemyAttacksConfig.Kinds.Grid = withSlam({
	-- Each struck tile red, filling until its wave strikes; with ShowSafe the
	-- tiles a wave spares green (SafeColor), so players see where to go.
	TelegraphColor = Color3.fromRGB(255, 50, 40),
	TelegraphTransparency = 0.8,
	TelegraphFillTransparency = 0.55,
	SafeColor = Color3.fromRGB(80, 255, 120),
	ShowSafe = true,
	-- Seconds a struck tile stays dangerous from its strike (0: the moment).
	StrikeHold = 0,
	-- Lanes: how many strips each wave spares, and the most strips a safe one
	-- moves between waves. Path: how many tiles wide the path is.
	SafeCount = 1,
	MaxSafeShift = 2,
	PathWidth = 2,
	-- What a struck tile throws up: "Rise" (SpikeAsset props bursting up,
	-- Common/Spikes) or "Bolt" (BoltAsset lightning). About one every
	-- AssetSpacing studs, kept TileInset of the tile off its edges, at most
	-- MaxAssetsPerWave a wave.
	StrikeStyle = "Rise",
	AssetSpacing = 10,
	TileInset = 0.15,
	MaxAssetsPerWave = 48,
	-- A Rise prop: at SpikeScale of its size (give or take SpikeScaleJitter),
	-- sunk SpikeSink studs, up over RiseTime, standing SpikeHold, sinking over
	-- SinkTime, throwing SpikeDustParticles of DustColor.
	SpikeScale = 1,
	SpikeScaleJitter = 0.15,
	SpikeSink = 0.5,
	RiseTime = 0.2,
	SpikeHold = 0.6,
	SinkTime = 0.4,
	SpikeDustParticles = 4,
	-- A Bolt: at BoltScale, fading over BoltTime, with BoltSparks of BoltColor.
	BoltScale = 1,
	BoltTime = 0.35,
	BoltColor = Color3.fromRGB(255, 240, 120),
	BoltSparks = 6,
	-- Each wave's landing at the struck tile nearest the local player:
	-- LandSound, a shake fading to nothing at ImpactRange, DustParticles.
	DustColor = Color3.fromRGB(200, 180, 150),
	DustParticles = 16,
	LandSound = "GroundSmash",
	LandShake = 0.5,
	ImpactRange = 90,
})

EnemyAttacksConfig.Kinds.Flood = withSlam({
	-- The whole area glows TelegraphColor, from TelegraphTransparency to
	-- TelegraphFillTransparency at Windup; the safe circles show SafeColor
	-- (SafeTransparency ring, SafeFillTransparency fill). Circles are kept
	-- EdgeMargin studs in from the area's edges.
	TelegraphColor = Color3.fromRGB(255, 50, 40),
	TelegraphTransparency = 0.9,
	TelegraphFillTransparency = 0.6,
	SafeColor = Color3.fromRGB(80, 255, 120),
	SafeTransparency = 0.35,
	SafeFillTransparency = 0.55,
	EdgeMargin = 4,
	-- The glow is a slab GlowThickness studs thick, GlowLift studs above the
	-- ground (under the circles).
	GlowThickness = 0.1,
	GlowLift = 0.03,
	-- Tries at a spot apart from the others (a safe circle, a decoy) before
	-- taking any.
	SpotTries = 12,
	-- Seconds it keeps hurting from Windup (0: once), and how often then.
	-- Knock false: it hurts without throwing anyone.
	HoldTime = 0,
	Rehit = 1,
	Knock = false,
	-- Shrink: seconds the safe circle takes to close, ending at Windup.
	ShrinkTime = 3,
	-- Decoys: studs from a real circle, and seconds before Windup they turn
	-- red with DecoySound.
	DecoyDistance = 18,
	DecoyReveal = 1,
	DecoySound = "Alert",
	-- The eruption: StrikeBursts bursts of StrikeColor (StrikeParticles each)
	-- across the area outside the safe circles, StrikeProps of them with a
	-- SpikeAsset rising (no SpikeAsset, none); while it lingers, LingerBursts
	-- more every LingerInterval; the glow fades over FadeTime after.
	StrikeColor = Color3.fromRGB(255, 120, 60),
	StrikeParticles = 10,
	StrikeBursts = 24,
	StrikeProps = 10,
	LingerBursts = 6,
	LingerInterval = 0.3,
	FadeTime = 0.5,
	-- Its props (Common/Spikes), as for Grid.
	SpikeScale = 1,
	SpikeScaleJitter = 0.15,
	SpikeSink = 0.5,
	RiseTime = 0.2,
	SpikeHold = 0.6,
	SinkTime = 0.4,
	SpikeDustParticles = 4,
	DustColor = Color3.fromRGB(200, 180, 150),
	DustParticles = 20,
	LandSound = "Explosion",
	LandShake = 0.8,
	ImpactRange = 120,
})

EnemyAttacksConfig.Kinds.Mark = withSlam({
	-- The mark under each marked player, filling until it bursts.
	TelegraphColor = Color3.fromRGB(255, 80, 200),
	TelegraphTransparency = 0.5,
	TelegraphFillTransparency = 0.35,
	-- Seconds before the burst the mark stops following its player (at
	-- least one server tick, 0.1).
	LockTime = 0.6,
	-- The burst: "Burst" (a fireball of StrikeColor over FireballTime with
	-- StrikeParticles) or "Bolt" (BoltAsset lightning, arcs to everyone it
	-- caught). With a SpikeAsset, Props of it burst up round the edge.
	StrikeStyle = "Burst",
	StrikeColor = Color3.fromRGB(255, 150, 210),
	FireballTime = 0.45,
	StrikeParticles = 20,
	Props = 6,
	BoltScale = 1,
	BoltTime = 0.35,
	BoltColor = Color3.fromRGB(255, 240, 120),
	BoltSparks = 10,
	SpikeScale = 1,
	SpikeScaleJitter = 0.15,
	SpikeSink = 0.5,
	RiseTime = 0.2,
	SpikeHold = 0.5,
	SinkTime = 0.4,
	SpikeDustParticles = 4,
	DustColor = Color3.fromRGB(255, 190, 220),
	DustParticles = 16,
	LandSound = "Explosion",
	LandShake = 0.5,
	ImpactRange = 90,
})

EnemyAttacksConfig.Kinds.Rotor = withSlam({
	-- Degrees each line's hazard reaches ahead of the line itself.
	LeadAngle = 6,
	-- Each line is SegmentAsset copies at SegmentScale, end to end; behind it
	-- TrailGhosts copies spread over its trail, the nearest
	-- GhostTransparency see-through and the rest fading out.
	SegmentScale = 1,
	TrailGhosts = 3,
	GhostTransparency = 0.5,
	-- A lightning strike (BoltAsset, Common/Spikes.Bolt) on a line every
	-- BoltInterval seconds.
	BoltInterval = 0.35,
	BoltScale = 1,
	BoltTime = 0.3,
	BoltColor = Color3.fromRGB(255, 240, 120),
	BoltSparks = 6,
	-- The hum (looped) for a local player within ImpactRange of the boss,
	-- and the slam as it starts.
	LoopSound = "Proximity/WallMoving",
	-- Studs past ImpactRange the hum keeps going, so it doesn't stop and
	-- start at the edge.
	HumStopMargin = 10,
	-- Beyond this many studs from the camera it isn't drawn at all.
	DrawDistance = 300,
	DustColor = Color3.fromRGB(255, 240, 160),
	DustParticles = 30,
	LandSound = "Boss Stomp",
	LandShake = 1,
	ImpactRange = 90,
})

EnemyAttacksConfig.Kinds.Cage = withSlam({
	-- The circle round each caged player, filling until the walls burst up.
	TelegraphColor = Color3.fromRGB(255, 50, 40),
	TelegraphTransparency = 0.7,
	TelegraphFillTransparency = 0.5,
	-- The walls (SpikeAsset, Common/Spikes): each WallOverlap of its width
	-- over the next so the ring is closed, HitThickness studs deep for the
	-- hit, standing HoldTime seconds solid before sinking.
	WallOverlap = 0.15,
	HitThickness = 3,
	HoldTime = 3,
	SpikeScale = 1,
	SpikeScaleJitter = 0,
	SpikeSink = 0.5,
	RiseTime = 0.25,
	SinkTime = 0.5,
	SpikeDustParticles = 4,
	DustColor = Color3.fromRGB(120, 80, 60),
	DustParticles = 20,
	LandSound = "GroundSmash",
	LandShake = 0.5,
	ImpactRange = 90,
})

-- The arm rigs above by name, for an attack in EnemiesConfig whose boss
-- doesn't have its kind's default rig (its ArmRig field). UpperArms is every
-- rig with "UpperArm_R"/"UpperArm_L" shoulders (Pharaoh Mummy, Thornstalker,
-- Undead Yeti).
------------------------------------------------------------------------
-- Regular zombies' special attacks
------------------------------------------------------------------------

-- What goes off where an enemy dies (its DeathAttack): an exploder's blast,
-- a puddle. Sounds are under SoundService.SFX.
EnemyAttacksConfig.Kinds.DeathBurst = {
	-- The circle through its fuse (none when it goes off at once).
	TelegraphColor = Color3.fromRGB(255, 50, 40),
	TelegraphTransparency = 0.75,
	TelegraphFillTransparency = 0.45,
	-- A fireball of BurstColor swelling to the attack's Radius over
	-- FireballTime, FireballLift studs off the ground (false: no fireball,
	-- only the splash of dust).
	Fireball = true,
	BurstColor = Color3.fromRGB(255, 150, 60),
	FireballTime = 0.45,
	FireballLift = 1.5,
	-- The splash (Common/Impact): DustParticles of DustColor, LandSound and a
	-- LandShake fading to nothing at ImpactRange studs.
	DustColor = Color3.fromRGB(255, 120, 50),
	DustParticles = 35,
	LandSound = "Explosion",
	LandShake = 0.7,
	ImpactRange = 60,
	-- A puddle (with the attack's PuddleTime): PuddleAsset from
	-- Shared.Assets.BossAttacks.<the attack's AssetFolder>, sunk PuddleSink
	-- studs, spreading over PuddleSpreadTime, fading over its last
	-- PuddleFadeTime seconds. The attack's PuddleColor recolours it.
	PuddleAsset = "MudPuddle",
	PuddleSink = 0.2,
	PuddleSpreadTime = 0.25,
	PuddleFadeTime = 0.6,
}

-- An exploder's fuse.
EnemyAttacksConfig.Kinds.Detonate = {
	-- The circle of its blast filling round it.
	TelegraphColor = Color3.fromRGB(255, 50, 40),
	TelegraphTransparency = 0.75,
	TelegraphFillTransparency = 0.45,
	-- It swells to SwellScale times its size by the end, shaking up to Shake
	-- studs, and blinks BlinkColor for BlinkTime seconds, the blinks
	-- quickening from BlinkStart to BlinkEnd seconds apart, each with
	-- BeepSound for a local player within ImpactRange studs.
	SwellScale = 1.35,
	Shake = 0.35,
	BlinkColor = Color3.fromRGB(255, 255, 255),
	BlinkTime = 0.12,
	BlinkStart = 0.45,
	BlinkEnd = 0.08,
	BeepSound = "CountdownBeep",
	ImpactRange = 70,
}

-- A zombie grabbing the nearest player and holding them.
EnemyAttacksConfig.Kinds.Grab = {
	-- The strip of its reach through the wind-up.
	TelegraphColor = Color3.fromRGB(255, 50, 40),
	TelegraphTransparency = 0.75,
	TelegraphFillTransparency = 0.45,
	-- Both arms come up ArmsForward degrees (90 is straight ahead), ArmsIn
	-- degrees in toward each other, as it leans WindupLean degrees back;
	-- at Windup it lunges LungeDistance studs in over LungeTime.
	ArmsForward = 85,
	ArmsIn = -15,
	WindupLean = 10,
	LungeDistance = 1.5,
	LungeTime = 0.15,
	-- Holding someone it leans HoldLean degrees in, wobbling ShakeLean
	-- degrees at ShakeSpeed (radians a second). Letting go it stumbles
	-- StumbleDistance studs back and StumbleLean degrees over the attack's
	-- StumbleTime.
	HoldLean = 12,
	ShakeLean = 6,
	ShakeSpeed = 22,
	StumbleDistance = 2.5,
	StumbleLean = 18,
	-- The squeeze hurts the held player while they're within SqueezeRadius
	-- studs of where it pulled them.
	SqueezeRadius = 6,
	-- Seconds after being let go (or breaking free) that no zombie can grab
	-- that player again; while held, none can either.
	ImmuneTime = 3,
	-- With nobody caught, the server waits this share of the attack's
	-- MissRecovery for the caught player's report before giving up (a later
	-- report still holds them).
	MissWaitShare = 0.75,
	-- The fastest anyone presses, a second: the server refuses a break-free
	-- sooner than the attack's Presses could have been pressed at it.
	MaxPressRate = 15,
	-- Breaking free pushes the player EscapePush studs a second away and
	-- EscapeHop up. Sounds: the catch, and breaking free.
	EscapePush = 45,
	EscapeHop = 25,
	CatchSound = "CartoonPunch",
	EscapeSound = "Slide",
	-- Seconds the hold animation fades out as the release starts.
	AnimationBlend = 0.1,
	ImpactRange = 60,
}

-- A zombie howling to speed up the zombies round it.
EnemyAttacksConfig.Kinds.Howl = {
	-- The boosted enemies' aura: a ParticleEmitter in
	-- Shared.Assets.BossAttacks.<the attack's AssetFolder>.
	AssetFolder = "Zombies",
	AuraAsset = "HowlAura",
	-- The shockwave (Common/Shockwave): a RingColor disc swelling to the
	-- attack's Radius, as in Roar, with HowlSound, HowlShake and the camera
	-- pushed HowlPush studs, fading to nothing at ImpactRange.
	RingColor = Color3.fromRGB(255, 70, 60),
	RingTransparency = 0.45,
	RingLift = 0.3,
	RingTime = 0.5,
	DustColor = Color3.fromRGB(255, 90, 80),
	DustParticles = 25,
	HowlSound = "ZombieGrowl",
	HowlShake = 0.4,
	HowlPush = 1,
	ImpactRange = 70,
	-- The pose: RearLean degrees back through the wind-up, HowlLean forward
	-- as it howls, settling over SettleTime.
	RearLean = 22,
	HowlLean = 12,
	SettleTime = 0.5,
}

-- A zombie tunnelling under a player and bursting up.
EnemyAttacksConfig.Kinds.Burrow = {
	-- The circle where it will burst up, from its lock to Windup.
	TelegraphColor = Color3.fromRGB(255, 50, 40),
	TelegraphTransparency = 0.75,
	TelegraphFillTransparency = 0.45,
	-- It sinks its height plus BuryExtra studs. Dirt: DustParticles of
	-- DustColor as it dives and bursts out, TrailParticles every
	-- TrailInterval seconds while it tunnels.
	BuryExtra = 1,
	DustColor = Color3.fromRGB(130, 105, 75),
	DustParticles = 35,
	TrailParticles = 4,
	TrailInterval = 0.08,
	-- Bursting out it leaps LeapHeight studs (over the attack's EmergeTime),
	-- with LandSound and a LandShake fading to nothing at ImpactRange.
	LeapHeight = 5,
	LandSound = "GroundSmash",
	LandShake = 0.6,
	ImpactRange = 55,
	-- Underground it shows where it swims: MoundAsset (a Model in
	-- Shared.Assets.BossAttacks.<AssetFolder>, Studio) bulges up over it,
	-- growing in over MoundGrowTime seconds and gone as it bursts out,
	-- bobbing MoundBobHeight studs MoundBobSpeed times a second and
	-- leaning MoundLean degrees the way it swims. Every FurrowSpacing studs it
	-- leaves a FurrowAsset patch of churned earth (a Part), turned up to
	-- FurrowJitter degrees at random, that fades over FurrowLife seconds.
	AssetFolder = "Zombies",
	MoundAsset = "BurrowMound",
	MoundGrowTime = 0.25,
	MoundBobHeight = 0.25,
	MoundBobSpeed = 2.5,
	MoundLean = 10,
	FurrowAsset = "BurrowFurrow",
	FurrowSpacing = 2.2,
	FurrowJitter = 20,
	FurrowLife = 1.6,
}

EnemyAttacksConfig.ArmRigs = {
	Swampjaw = SWAMPJAW_ARMS,
	UpperArms = PHARAOH_ARMS,
	RightUpperArm = PHARAOH_RIGHT_ARM,
}

-- Seconds after its moment a one-off effect (a roar, a ship setting off)
-- still plays: a viewer who arrives later (a late join, a client that
-- stalled) skips it instead of hearing it all at once.
EnemyAttacksConfig.LATE_EFFECT_WINDOW = 0.5

-- Attacks that cover the whole area but a safe part (Grid, Flood, Sweep's
-- Walls): every safe spot is placed within reach of every player standing in
-- the area when it's shown. Reach is the player's walk speed times the
-- warning's seconds times REACH_SHARE (0.75: a quarter to spare for turning
-- and lag).
EnemyAttacksConfig.AREA_ATTACKS = {
	REACH_SHARE = 0.75,
}

-- Bubbles gurgling on a puddle (Common/Puddle) whose attack sets
-- PuddleBubbles = true (the Swampjaw's Mud Bomb). Each is a copy of ASSET
-- from the attack's Shared.Assets.BossAttacks.<AssetFolder> (Studio: a small
-- ball, no collisions or queries), coloured as it was authored.
EnemyAttacksConfig.PUDDLE_BUBBLES = {
	ASSET = "MudBubble",
	-- Bubbles rise anywhere within this share of the puddle's radius from its
	-- middle, and stand this share of the puddle's height above its centre.
	SPREAD_SHARE = 0.7,
	SURFACE_SHARE = 0.25,
	-- Each grows to between these shares of the puddle's radius wide (and
	-- HEIGHT_SHARE of that tall) over GROW_TIME seconds...
	MIN_WIDTH_SHARE = 0.09,
	MAX_WIDTH_SHARE = 0.19,
	HEIGHT_SHARE = 0.8,
	GROW_TIME = 0.42,
	-- ...then pops: flattens out to POP_SCALE times its width and fades over
	-- POP_TIME seconds.
	POP_SCALE = 1.18,
	POP_TIME = 0.18,
	-- Seconds between one bubble and the next, picked at random in this range.
	MIN_GAP = 0.14,
	MAX_GAP = 0.34,
}

-- Seconds a looped or long attack sound (a rumble, the sea) fades out over
-- once the effect it belongs to is over (JuiceDirector.StopSound).
EnemyAttacksConfig.SOUND_FADE = 0.4

-- Ground telegraphs draw on the highest ground under them (Common/GroundLift),
-- so the path down an area's middle, which stands above the grass, never
-- covers one.
EnemyAttacksConfig.GROUND_LIFT = {
	-- Studs between the points sampled across a telegraph's footprint, widened
	-- so no footprint takes more than MAX_SAMPLES raycasts (an area-wide one
	-- would otherwise take hundreds in one frame).
	SAMPLE_SPACING = 4,
	MAX_SAMPLES = 120,
	-- Only surfaces at most this many studs above where it was placed count,
	-- so a wall or prop in the footprint doesn't lift it into the air.
	MAX_STEP = 1.5,
	-- How far below where it was placed each sample looks, in studs.
	PROBE_BELOW = 2,
	-- Every ground telegraph's two flat layers (GroundCircle, GroundSector,
	-- GroundStrip): THICKNESS studs thick, the outline OUTLINE_LIFT studs over
	-- the ground and the growing fill FILL_LIFT. Clear of floor decals (an
	-- arena's paw print, pads) and of each other, so neither z-fights and
	-- flickers.
	THICKNESS = 0.04,
	OUTLINE_LIFT = 0.18,
	FILL_LIFT = 0.25,
}

-- Lava effects built in code (Common/LavaEffects), used by Spokes' "Rift"
-- segments and LavaBlast explosions (the Molten Colossus's lanes). Sizes in
-- studs, times in seconds, speeds in studs a second, angles in degrees unless
-- said otherwise.
EnemyAttacksConfig.LAVA_EFFECTS = {
	-- The molten channel, its hot seam, the split rock either side and the
	-- dark rock tones (the lighter one mixed in at random up to BASALT_MIX).
	MOLTEN_COLOR = Color3.fromRGB(255, 91, 12),
	HOT_COLOR = Color3.fromRGB(255, 212, 68),
	BASALT_COLOR = Color3.fromRGB(54, 40, 51),
	BASALT_LIGHT_COLOR = Color3.fromRGB(95, 57, 54),
	BASALT_MIX = 0.7,
	-- Particle textures. Fire is bright enough to stay orange; ash is smoke
	-- (fire_main.dds would turn it brown).
	FIRE_TEXTURE = "rbxasset://textures/particles/fire_main.dds",
	SMOKE_TEXTURE = "rbxasset://textures/particles/smoke_main.dds",
	SPARK_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds",
	-- Every effect particle: spread, spin (degrees a second either way) and
	-- its transparency over its life (opaque, then thinning to nothing).
	SPREAD = 32,
	SPIN = 70,
	PARTICLE_TRANSPARENCY = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.12),
		NumberSequenceKeypoint.new(0.6, 0.34),
		NumberSequenceKeypoint.new(1, 1),
	}),
	-- Cinders: sparks thrown up (MIN_SPEED_SHARE to all of the caller's
	-- speed) that fall back under GRAVITY (studs a second squared), SIZE
	-- shrinking to END_SIZE over LIFE, spread SPREAD, LIGHT light-emitting.
	CINDERS = {
		GRAVITY = 25,
		LIFE = NumberRange.new(0.32, 0.65),
		SIZE = 0.52,
		END_SIZE = 0.08,
		SPREAD = 52,
		MIN_SPEED_SHARE = 0.65,
		LIGHT = 0.9,
	},
	-- A rift: one stretch of a burning crack along a lane.
	RIFT = {
		-- Drawn as KINKS straight pieces whose joints wander KINK of the lane's
		-- width off its middle, alternately each side (both ends on it, so
		-- stretches meet flush), LIFT above the ground. Each piece overlaps the
		-- next by OVERLAP studs so no gap shows at the kinks.
		KINKS = 3,
		KINK = NumberRange.new(0.09, 0.18),
		LIFT = 0.09,
		OVERLAP = 0.25,
		-- The molten channel (CHANNEL_WIDTH of the lane's width, CHANNEL_HEIGHT
		-- tall) and the hot seam on it (SEAM_WIDTH of the width, SEAM_HEIGHT
		-- tall, SEAM_OFFSET studs from the channel's middle: right, up, along).
		CHANNEL_WIDTH = 0.53,
		CHANNEL_HEIGHT = 0.26,
		SEAM_WIDTH = 0.17,
		SEAM_HEIGHT = 0.07,
		SEAM_OFFSET = Vector3.new(0.12, 0.14, 0),
		-- Split rock wedges either side: BANK_WIDTH of the lane's width wide,
		-- BANK_OFFSET of it out from the middle, BANK_HEIGHT tall (raised
		-- BANK_LIFT of that), BANK_LENGTH of the piece long, tipped BANK_TILT
		-- radians outward.
		BANK_WIDTH = 0.3,
		BANK_OFFSET = 0.31,
		BANK_HEIGHT = NumberRange.new(0.65, 1.35),
		BANK_LIFT = 0.24,
		BANK_LENGTH = 0.99,
		BANK_TILT = NumberRange.new(0.12, 0.32),
		-- It rises RISE_DEPTH out of the ground and sinks SINK_DEPTH back in.
		RISE_DEPTH = 1.45,
		SINK_DEPTH = 1.6,
		-- A plume of flame from VENT_LIFT above it while it stands (RATE a
		-- second), and CINDERS sparks at CINDER_SPEED as it opens.
		VENT_LIFT = 0.4,
		PLUME = {
			RATE = 6,
			SIZE = NumberSequence.new(1.7, 0.35),
			SPEED = NumberRange.new(2, 4),
			LIFE = NumberRange.new(0.28, 0.48),
			LIGHT = 0.8,
		},
		CINDERS = 7,
		CINDER_SPEED = 11,
	},
	-- A lava blast of radius r (an explosion's). TIP_ values are for a lane's
	-- end; sizes and speeds marked "x r" are multiplied by r.
	BLAST = {
		-- The blast's origin sits LIFT above the ground; it all goes LIFE after.
		LIFT = 0.22,
		LIFE = 1.2,
		-- Jets of fire (TRAILS, TIP_TRAILS of them) arcing out to REACH x r and
		-- HEIGHT x r high over TRAIL_FLIGHT, each a trail TRAIL_WIDTH x r wide
		-- lasting TRAIL_LIFE (MIN_LENGTH studs between its segments), its
		-- colour TRAIL_START_COLOR through the molten colour (at
		-- TRAIL_MID) to TRAIL_END_COLOR, fading by TRAIL_TRANSPARENCY.
		TRAILS = 3,
		TIP_TRAILS = 6,
		REACH = NumberRange.new(1.03, 1.32),
		HEIGHT = NumberRange.new(1.15, 1.65),
		TRAIL_FLIGHT = 0.62,
		TRAIL_WIDTH = 0.39,
		TRAIL_LIFE = 0.45,
		TRAIL_MIN_LENGTH = 0.05,
		TRAIL_START_COLOR = Color3.fromRGB(255, 245, 156),
		TRAIL_MID = 0.4,
		TRAIL_END_COLOR = Color3.fromRGB(166, 30, 8),
		TRAIL_TRANSPARENCY = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.02),
			NumberSequenceKeypoint.new(0.55, 0.17),
			NumberSequenceKeypoint.new(1, 1),
		}),
		TRAIL_LIGHT = 0.95,
		-- Flames licking off each jet's head (SIZE x r shrinking to END_SIZE
		-- studs), RATE a second, BURST at once.
		LICK = {
			SIZE = 0.64,
			END_SIZE = 0.19,
			SPEED = NumberRange.new(0.6, 1.8),
			LIFE = NumberRange.new(0.14, 0.26),
			RATE = 30,
			BURST = 2,
			LIGHT = 0.95,
		},
		-- The burst of flame: COUNT (TIP_COUNT) flames, SIZE x r shrinking to
		-- END_SIZE x r, SPEED x r, fading from the hot colour to END_COLOR.
		FLAMES = {
			COUNT = 13,
			TIP_COUNT = 20,
			SIZE = 1.25,
			END_SIZE = 0.46,
			SPEED = NumberRange.new(1.8, 3.2),
			LIFE = NumberRange.new(0.24, 0.46),
			END_COLOR = Color3.fromRGB(217, 52, 9),
			LIGHT = 0.8,
		},
		-- Ash: COUNT (TIP_COUNT) puffs, SIZE x r growing to END_SIZE x r,
		-- COLOR darkening to the basalt colour.
		ASH = {
			COUNT = 3,
			TIP_COUNT = 6,
			SIZE = 0.38,
			END_SIZE = 0.95,
			SPEED = NumberRange.new(4, 8),
			LIFE = NumberRange.new(0.45, 0.8),
			COLOR = Color3.fromRGB(108, 69, 59),
		},
		-- Cinders: COUNT (TIP_COUNT) at CINDER_SPEED x r.
		CINDERS = 9,
		TIP_CINDERS = 18,
		CINDER_SPEED = 4,
		-- The pressure ring: four curved beams (SEGMENTS each, TRANSPARENCY)
		-- racing out from RING_START x r to r over RING_TIME, their curve
		-- growing from RING_CURVE x r to RING_END_CURVE x r as they thin from
		-- RING_WIDTH studs to nothing.
		RING_START = 0.35,
		RING_TIME = 0.24,
		RING_CURVE = 0.19,
		RING_END_CURVE = 0.552,
		RING_WIDTH = 0.45,
		RING_SEGMENTS = 6,
		RING_TRANSPARENCY = 0.1,
	},
}

-- An animated laser drawn from a model template (Common/LaserModel), Blast's
-- BeamStyle "Laser": the Molten Colossus's golden chest laser. Rates are a
-- second.
EnemyAttacksConfig.LASER_BEAM = {
	-- Its texture tiles scroll along the beam TILE_SCROLL_RATE times a second,
	-- and its Phase nodes (waves) flow down it NODE_FLOW_RATE lengths a second.
	TILE_SCROLL_RATE = 0.64,
	NODE_FLOW_RATE = 0.76,
	-- The muzzle bloom shows until the fade passes this share.
	MUZZLE_FADE = 0.6,
	-- Offsets each spark's and bolt's timing by this share of a cycle per
	-- index (the golden ratio's fraction, so neighbours never line up).
	STAGGER = 0.618,
	-- Sparks (its FlashBlade beams) flicking out of the muzzle: each relights
	-- RATE times a second (RATE_STEP more for each of RATE_VARIANTS groups so
	-- they don't pulse together) and points up to WANDER radians off where it
	-- was authored, a new way each relight (noise sampled WANDER_SCALE apart
	-- per spark and WANDER_CHANGE apart per relight). It's LENGTH studs plus
	-- LENGTH_SHARE of its reach long, fades in over the first 1 / FADE_IN and
	-- out over the last 1 / FADE_OUT of its life, WIDTH_BOOST times as wide.
	SPARKS = {
		RATE = 2.1,
		RATE_STEP = 0.23,
		RATE_VARIANTS = 5,
		WANDER = 1.3,
		WANDER_SCALE = 0.48,
		WANDER_CHANGE = 0.8,
		LENGTH = 0.65,
		LENGTH_SHARE = 0.5,
		FADE_IN = 8,
		FADE_OUT = 7,
		WIDTH_BOOST = 1.6,
	},
	-- Bolts (its chained Filament beams) spiralling down the beam: each
	-- travels SPEED studs a second (SPEED_STEP more per SPEED_VARIANTS group),
	-- looping every LOOP studs, and sways SWAY radians at SWAY_RATE radians a
	-- second, PHASE_STEP radians out of step with the bolt before. It bends
	-- up to BEND radians and BEND_RADIUS studs, re-bent FLICKER times a second
	-- (noise sampled NOISE_BOLT apart per bolt, NOISE_POINT per point and
	-- NOISE_FLICKER per re-bend). It starts RADIUS studs from the middle and
	-- widens FLARE studs per stud travelled.
	BOLTS = {
		SPEED = 28,
		SPEED_STEP = 4,
		SPEED_VARIANTS = 4,
		LOOP = 48,
		SWAY = 0.55,
		SWAY_RATE = 3,
		PHASE_STEP = 2.4,
		BEND = 0.65,
		BEND_RADIUS = 1.25,
		FLICKER = 12,
		NOISE_BOLT = 0.7,
		NOISE_POINT = 1.4,
		NOISE_FLICKER = 0.7,
		RADIUS = 2.25,
		FLARE = 0.055,
	},
}

-- The Cagebreaker's Feeding Frenzy (EnemyAttacks/SackThrow): a feed sack
-- grabbed, thrown and burst into minions.
EnemyAttacksConfig.Kinds.SackThrow = {
	-- Seconds from the start the sack appears in the hand, and leaves it
	-- (match the throw animation's Grab and Release markers).
	GrabTime = 0.25,
	LaunchTime = 0.98,
	-- The part of the boss that holds it, and the sack's place against it.
	HandPart = "Hand_R",
	HoldOffset = CFrame.new(0, -2.5, 0),
	-- The sack's flight: ArcHeight studs high at its top, tumbling FlightSpin
	-- radians over the trip.
	ArcHeight = 18,
	FlightSpin = 6,
	-- The sack and what's left of it, from Shared.Assets.BossAttacks.<the
	-- attack's AssetFolder>. The torn sack lies TornTime seconds, sunk
	-- TornSink studs, then sinks away as it fades over TornFadeTime.
	SackAsset = "FeedSack",
	TornAsset = "TornSack",
	TornTime = 8,
	TornSink = 0.4,
	TornFadeTime = 1,
	-- The code pose (without a ThrowAnimation): leaning WindupLean degrees
	-- back, snapping ThrowLean forward over ThrowTime.
	WindupLean = 14,
	ThrowLean = 18,
	ThrowTime = 0.5,
	-- Where it lands, shown from the start.
	TelegraphColor = Color3.fromRGB(255, 50, 40),
	TelegraphTransparency = 0.75,
	TelegraphFillTransparency = 0.5,
	-- Sounds under SoundService.SFX for players within ImpactRange: the
	-- throw, and the landing (with a shake fading to nothing at ImpactRange
	-- and DustParticles), on top of the sack's own burst (SackBurst).
	ThrowSound = "Whoosh",
	LandSound = "GroundSmash",
	LandShake = 0.4,
	ImpactRange = 70,
	DustColor = Color3.fromRGB(214, 184, 128),
	DustParticles = 20,
}

-- A boss dropping out of the sky into its arena (EnemyAttacks/Entrance).
EnemyAttacksConfig.Kinds.Entrance = {
	-- Studs above its spot it falls from.
	DropHeight = 120,
	-- Its shadow on the ground while it falls.
	TelegraphColor = Color3.fromRGB(20, 20, 20),
	TelegraphTransparency = 0.6,
	TelegraphFillTransparency = 0.35,
	-- The landing: a shockwave ShockwaveScale times its Radius across, a
	-- LandShake shake and the camera pushed LandPush studs (fading to nothing
	-- at ImpactRange), DustParticles of DustColor and DebrisCount chunks of
	-- DebrisAssets (from its AssetFolder) thrown up at DebrisSpeed, out at
	-- DebrisSpread, fading over DebrisLife.
	ShockwaveScale = 2.5,
	RingColor = Color3.fromRGB(235, 220, 180),
	RingTransparency = 0.3,
	RingLift = 0.3,
	RingTime = 0.6,
	LandShake = 1.4,
	LandPush = 3,
	ImpactRange = 200,
	DustColor = Color3.fromRGB(150, 130, 110),
	DustParticles = 80,
	DebrisAssets = { "Rubble_A", "Rubble_B", "Rubble_C" },
	DebrisCount = 14,
	DebrisSpeed = 55,
	DebrisSpread = 18,
	DebrisLife = 1.4,
	DebrisScale = 1.2,
	-- Seconds after landing it plays its RoarAnimation and RoarSound.
	RoarAt = 0.6,
	-- Sounds under SoundService.SFX: the whistle of the fall, the landing,
	-- the roar.
	FallSound = "Whoosh",
	LandSound = "GroundSmash",
	RoarSound = "ZombieGrowl",
}

-- Chunks attacks throw up (EnemyAttacks/Common/Debris).
EnemyAttacksConfig.Debris = {
	-- How fast a chunk tumbles, in radians a second at most on each axis.
	SPIN = 10,
}

-- A feed sack bursting where it lands (the Cagebreaker's Feeding Frenzy;
-- EnemyAttacks/Common/SackBurst). The look is the Asset template in
-- Shared.Assets.BossAttacks.<AssetFolder>: its emitters' EmitCount / EmitDelay /
-- Tint attributes set the particles (VFXUtils), Color tints the dust,
-- and its flat Ring grows from RingStartSize to RingEndSize studs across over
-- RingTime, fading from RingTransparency. For a local player within
-- ImpactRange: Sound (one of the list at random) and a Shake fading to
-- nothing at ImpactRange.
EnemyAttacksConfig.SackBurst = {
	AssetFolder = "Cagebreaker",
	Asset = "SackBurst",
	Color = Color3.fromRGB(214, 184, 128),
	RingStartSize = 4,
	RingEndSize = 20,
	RingTime = 0.4,
	RingTransparency = 0,
	Sound = { "StrawBurst/HayLand1", "StrawBurst/HayLand2" },
	Shake = 0.3,
	ImpactRange = 60,
}

-- Attack animations (EnemyAttacks/Common/AttackAnimations).
EnemyAttacksConfig.AttackAnimations = {
	-- Seconds a one-shot attack animation may drift from the attack's own
	-- clock before it's put back in step (hit-stop holds the clock, not the
	-- animation).
	SYNC_TOLERANCE = 0.1,
}

-- The red glow an attack can show through its wind-up, building to
-- FillTransparency at the hit, then fading over FadeTime
-- (EnemyAttacks/Common/WindupGlow; Animation, Lunge, Lob, Cone and Spin use it).
EnemyAttacksConfig.WindupGlow = {
	Color = Color3.fromRGB(255, 40, 40),
	FillTransparency = 0.35,
	FadeTime = 0.25,
}

-- An attack's own value for `field`, or its kind's default.
function EnemyAttacksConfig.Get(attack, field: string): any
	local value = attack[field]
	if value ~= nil then
		return value
	end
	local defaults = EnemyAttacksConfig.Kinds[attack.Kind]
	return defaults and defaults[field]
end

return EnemyAttacksConfig
