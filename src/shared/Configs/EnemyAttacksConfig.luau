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
