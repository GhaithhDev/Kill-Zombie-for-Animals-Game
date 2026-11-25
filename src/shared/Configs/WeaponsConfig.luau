local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AnimationsConfig = require(ReplicatedStorage.Shared.Configs.Animations.AnimationsConfig)
local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)

--//Combat
local WeaponStats = require(ReplicatedStorage.Shared.Combat.WeaponStats)

local WeaponsConfig = {}

-- A gun's own values for CombatConfig.PROJECTILE; each one left out uses it.
export type ProjectileStats = {
	-- Studs of forgiveness around a projectile when it checks what it touched.
	HitRadius: number?,
	-- Studs it flies past the gun's Range (also how far past Range the server
	-- accepts its hits).
	ExtraDistance: number?,
	-- The neon streak it's drawn as.
	Color: Color3?,
	Width: number?,
	Length: number?,
	-- A part of the gun's model (by name) that flies instead of the streak,
	-- front (its +Y face) first: the Harpoon Gun's harpoon. No default.
	Part: string?,
	-- Studs per second it's reeled back to the gun on a rope once it stops
	-- (at a wall, its last target, or the end of its flight), hitting what it
	-- passes again on the way. No default: without it, it isn't tethered.
	-- With a Part, it docks back onto that part of the gun.
	ReturnSpeed: number?,
	-- The rope (see CombatConfig.PROJECTILE ROPE_*).
	RopeColor: Color3?,
	RopeWidth: number?,
	RopeSag: number?,
}

-- How a weapon turns in the hand while its hold pose plays
-- (WeaponHoldGripController). An animation can't move the weapon's weld, so
-- this turns it instead: breathing from Guard to Inhale and back in time with
-- the hold animation's loop, faded out under any swing.
export type HoldGrip = {
	-- Degrees about the hand weld's X, Y and Z (applied in that order) at the
	-- top and the middle of the hold's loop.
	Guard: Vector3,
	Inhale: Vector3,
	-- How far down the palm the handle sits, as a share of the hand's height.
	PalmDrop: number,
}

export type Juice = {
	-- Module name under ReplicatedStorage.Shared.Combat.Juice.Components. The
	-- rest of the table is that component's parameters.
	Component: string,
	[string]: any,
}

-- A stat that is either one value, or (only when ChainAttack is on) one value
-- per chain step, in step order.
export type PerStep<T> = T | { T }

-- A name, or a table of names one is picked from at random each time (never
-- the same one twice in a row).
export type Variants = string | { string }

-- An AnimationsConfig key, or one with the speed to play it at (2 plays it in
-- half the time). Speed only changes the animation: HitTime and Cooldown are
-- real seconds, so scale them with it.
export type AnimationVariant = string | { Name: string, Speed: number? }
export type AnimationVariants = AnimationVariant | { AnimationVariant }

export type Weapon = {
	Name: string,
	-- Cash it costs on the ladder (Order); the first weapon's is ignored.
	Price: number,
	-- Its tier, which colours its card in the weapon shop
	-- (WeaponShopConfig.CARD.RARITIES): Common, UnCommon, Rare, Epic,
	-- Legendary, Mythic, Cosmic or Secret, rising up the ladder.
	Rarity: string,
	-- Model name under ReplicatedStorage.Shared.Assets.Weapons. Needs a Handle
	-- part (the grip); the swing trail uses TrailTop/TrailBottom attachments,
	-- and a gun's shots leave from its Muzzle attachment.
	Model: string,
	-- Optional: how big it shows on its weapon pad, as a multiplier of
	-- WeaponShopConfig.PADS.DISPLAY_SIZE (its longest side there; 1 if unset).
	-- It's raised to match, its bottom staying where a 1's would be.
	PadScale: number?,
	-- Module name under ReplicatedStorage.Shared.Combat.FireModes: "Melee"
	-- (a hitbox in front of the player), "Projectile" (a gun), "Explosive"
	-- (a gun whose shells burst, hurting everything around), "Stream" (a
	-- cone of flames that burns everything in it on every tick), "Beam" (a
	-- straight line that hits everything along it on every tick) or "Chain"
	-- (a bolt that strikes one target and jumps on to the ones near it).
	FireMode: string,

	-- Chaining: consecutive swings step through SwingAnimations in order
	-- (1, 2, 3, 1, ...), and the chain goes back to step 1 when the player
	-- doesn't swing again within ChainResetTime of the cooldown ending.
	-- The number of entries in SwingAnimations IS the chain's length, and
	-- every per-step stat below must have exactly that many entries.
	--
	-- The server trusts the step the client reports only as far as the fire
	-- budget allows: each step spends its own Cooldown. So keep every step's
	-- Damage / Cooldown close to the chain's average - a step that's much
	-- better than the rest is what an exploiter would claim on every swing.
	ChainAttack: boolean?,
	-- Replaces CombatConfig.CHAIN_RESET_TIME for this weapon.
	ChainResetTime: number?,

	-- Per hit. On a gun, per pellet.
	Damage: PerStep<number>,
	-- Seconds from this swing (or shot) to the next. On a chain, the last
	-- entry is the recovery after the finisher.
	Cooldown: PerStep<number>,
	-- Seconds from the start of the swing to the hit; on a gun, to the shot.
	HitTime: PerStep<number>,
	-- Auto-attack starts a swing when a target is this close (studs from the
	-- HumanoidRootPart to its edge). Keep it within the hitbox's reach
	-- (HitboxOffset + Hitbox.Z / 2) or the swing will miss. A gun's
	-- projectiles fly this far (plus their ExtraDistance); a Stream's flames
	-- and a Beam reach this far.
	Range: PerStep<number>,
	-- Melee only.
	Hitbox: PerStep<Vector3>?,
	-- Melee only. Studs in front of the HumanoidRootPart to the hitbox's centre.
	HitboxOffset: PerStep<number>?,
	-- Melee: enemies one swing can hit. Gun: enemies one projectile passes
	-- through before it stops (1 = the first one it touches). Stream: enemies
	-- one tick can burn. Beam: the enemy it stops against (1 = the first it
	-- reaches), burning through any before it. Chain: enemies one bolt can
	-- strike, its first target included.
	MaxTargets: PerStep<number>,

	-- Guns only (any FireMode but "Melee"; SpinUpTime also spins up a Stream
	-- or Beam); none of these can be per step, and a gun can't ChainAttack.
	-- Studs per second (an Explosive lob's: across the ground).
	ProjectileSpeed: number?,
	-- Projectiles per shot (default 1), e.g. a shotgun's pellets.
	Pellets: number?,
	-- Degrees: the most a projectile strays from where the shot was aimed.
	Spread: number?,
	-- Seconds the gun spins before its first shot (the minigun); it keeps
	-- spinning while it keeps firing (CombatConfig.SPIN_DOWN_DELAY).
	SpinUpTime: number?,
	-- Overrides CombatConfig.PROJECTILE for this gun (see ProjectileStats);
	-- read through WeaponsConfig.GetProjectileStat.
	Projectile: ProjectileStats?,
	-- Explosive only. Studs from the burst within which enemies are hurt (with
	-- CombatConfig.EXPLOSIVE's falloff); MaxTargets caps how many.
	BlastRadius: number?,
	-- Explosive only. Studs per second squared pulling the shell down, so it
	-- lobs; without it, it flies straight.
	Gravity: number?,
	-- Explosive only. Whether the shooter sees a ring where each shell will
	-- land (default true); a rapid-fire gun turns it off.
	LandingRing: boolean?,
	-- Stream only. Degrees either side of the aim its flames burn (half the
	-- cone's width). Each tick is a shot: Cooldown apart, HitTime 0.
	ConeAngle: number?,
	-- Beam only. Studs either side of the beam's line an enemy can stand (to
	-- its edge) and still be hit. Each tick is a shot, as on a Stream.
	BeamWidth: number?,
	-- Chain only. Studs a bolt can jump from one target to the next (flat,
	-- edge to edge), and each jump's damage as a share of the one before (0
	-- to 1).
	JumpRange: number?,
	JumpFalloff: number?,
	-- Its hits freeze area enemies (CombatConfig.FREEZE): one that takes
	-- Share of its max health from this weapon without a break freezes for
	-- Duration seconds, can't move, turn or attack meanwhile, and isn't
	-- knocked back. It thaws on time and the freeze builds from zero again.
	-- Sound plays as its ice crystal forms and MeltSound as the crystal melts
	-- away (not when the enemy dies frozen and it shatters), each for a local
	-- player within FREEZE.SOUND_RANGE of the enemy. Either is a sound under
	-- SoundService.SFX by name or "Folder/Name" path, or
	-- { Path = ..., StartAt = seconds }.
	Freeze: {
		Share: number,
		Duration: number,
		Sound: (string | { Path: string, StartAt: number? })?,
		MeltSound: (string | { Path: string, StartAt: number? })?,
	}?,

	-- AnimationsConfig keys, played on every swing; on a gun, on every shot
	-- (its shoot animation). Without ChainAttack a table is a set of random
	-- variants; with it, each entry is one chain step (and can itself be a
	-- table of variants). Any animation can be { Name = key, Speed = n }.
	SwingAnimations: (AnimationVariants | { AnimationVariants })?,
	-- Sound names (or "Folder/Name" paths) under SoundService.SFX, following
	-- the same rules as SwingAnimations. On a chain, a list shorter than the
	-- chain wraps around. SwingSounds play on the swing (a gun's shot);
	-- ImpactSounds once per swing or shot that hits anything.
	SwingSounds: (Variants | { Variants })?,
	ImpactSounds: (Variants | { Variants })?,
	-- AnimationsConfig key played (Action priority) while the weapon shows in
	-- the hand: on equip, and again when a held Tool is put away. Stopped while
	-- a Tool is held, so the Tool's own hold pose can raise the arm. On a gun,
	-- its hold pose: a pose that raises the arm turns the gun with the hand, so
	-- set Grip to point it forward again.
	EquipAnimation: string?,
	-- Replaces CombatConfig.DEFAULT_GRIP for this weapon.
	Grip: CFrame?,
	-- Turns the weapon in the hand while EquipAnimation plays (see HoldGrip).
	-- Can't be combined with Recoil juice, which moves the same weld.
	HoldGrip: HoldGrip?,
	Juice: { Juice },
}

-- The ladder, each weapon for its Price (the first is everyone's from the
-- start), in the order the shop lists them; any can be bought. Lists every
-- weapon exactly once.
--
-- Balance rule (checked below): every weapon beats the one before it on one
-- target over time (WeaponStats.DamagePerSecond: a fast gun with small hits can
-- beat a slow one with big hits), and its Price is higher. Crowd weapons
-- (cleaves, blasts, cones, chains, piercing) also out-damage the one before
-- them against a group. Damage climbs about x2.5 per area, like zombie health
-- (EnemiesConfig), so each area's recommended weapon (AreasConfig.Biomes'
-- Weapons) kills its zombies in a few seconds. Prices are roughly 10-20
-- minutes of a full base's income from the area before (AnimalsConfig).
WeaponsConfig.Order = {
	"Sword",
	"Katana",
	"Greatsword",
	"Pistol",
	"SubmachineGun",
	"Rifle",
	"Shotgun",
	"Minigun",
	"FreezeGun",
	"GrenadeLauncher",
	"Flamethrower",
	"HarpoonGun",
	"RocketLauncher",
	"LaserRifle",
	"TeslaGun",
	"PlasmaCannon",
	"ApocalypseMinigun",
}

-- Sounds several weapons share (SoundService.SFX.Weapons): a blade or a
-- bullet going into a zombie. Each is a set of random variants.
local FLESH_HITS = { "Weapons/FleshHit1", "Weapons/FleshHit2", "Weapons/FleshHit3" }
local BULLET_IMPACTS =
	{ "Weapons/BulletImpact1", "Weapons/BulletImpact2", "Weapons/BulletImpact3", "Weapons/BulletImpact4" }

WeaponsConfig.Items = {
	Sword = {
		Name = "Sword",
		Price = 0,
		Rarity = "Common",
		Model = "Sword",
		PadScale = 2,
		FireMode = "Melee",
		-- A three-step chain: Forehand Slash, Backhand Rise, Lunging Thrust
		-- (tools/MeleePoses.luau; each HitTime matches its animation's hit
		-- keyframe). The two slashes are quick and wide; the thrust is the
		-- finisher, slower, longer and narrow, skewering a line.
		ChainAttack = true,
		Damage = { 22, 22, 38 },
		Cooldown = { 0.42, 0.42, 0.75 },
		HitTime = { 0.12, 0.1, 0.2 },
		Range = { 7.5, 7.5, 10 },
		Hitbox = { Vector3.new(8, 6, 8), Vector3.new(8, 6, 8), Vector3.new(4, 6, 11) },
		HitboxOffset = { 4, 4, 5.5 },
		MaxTargets = 3,
		SwingAnimations = { "SwordSlash1", "SwordSlash2", "SwordThrust" },
		-- One entry for every chain step, itself a set of variants.
		SwingSounds = {
			{ "Weapons/SwordSwing1", "Weapons/SwordSwing2" },
			{ "Weapons/SwordSwing2", "Weapons/SwordSwing3" },
			{ "Weapons/SwordSwing3" },
		},
		ImpactSounds = { FLESH_HITS },
		-- Carried low, the blade angled across the body, breathing with the
		-- hold's loop.
		EquipAnimation = "SwordHold",
		HoldGrip = {
			Guard = Vector3.new(-56.1, -38.3, -46.5),
			Inhale = Vector3.new(-57.8, -38.3, -46.2),
			PalmDrop = 0.12,
		},
		Juice = {
			{ Component = "SwingTrail", Color = Color3.fromRGB(200, 230, 255), Lifetime = 0.15 },
			-- Matches its three animations (tools/MeleePoses.luau).
			{
				Component = "Slash",
				Color = Color3.fromRGB(40, 150, 255),
				Steps = {
					{ Style = "Arc", Tilt = 8 }, -- Forehand Slash: flat, right to left
					{ Style = "Arc", Tilt = 25, Mirror = true, Height = 0.6 }, -- Backhand Rise: left low to right high
					{ Style = "Thrust", Ring = "Tip", Finisher = true }, -- Lunging Thrust
				},
			},
			{ Component = "HitFlash" },
			{ Component = "HitReaction", Strength = 1 },
			{ Component = "DamageNumbers" },
			{ Component = "Knockback", Force = 22 },
			{ Component = "ScreenShake", On = "Landed", Strength = 0.18 },
			{ Component = "HitStop", On = "Kill", Duration = 0.05 },
			{ Component = "DeathPop", FlingChance = 0.4 },
		},
	},

	Katana = {
		Name = "Katana",
		Price = 5_000,
		Rarity = "Common",
		Model = "Katana",
		PadScale = 2,
		FireMode = "Melee",
		-- A three-step chain: a diagonal cut, a flat cut, then the Rising Moon
		-- Cut finisher, a vertical cut ripping straight up from a crouch
		-- (tools/MeleePoses.luau; each HitTime matches its animation's hit
		-- keyframe). The finisher's hitbox is taller, for the upward sweep.
		ChainAttack = true,
		Damage = { 32, 36, 58 },
		Cooldown = { 0.42, 0.45, 0.75 },
		HitTime = { 0.1, 0.15, 0.18 },
		Range = { 8.5, 9.5, 9 },
		Hitbox = { Vector3.new(5, 6, 9), Vector3.new(5, 6, 9), Vector3.new(5, 9, 9) },
		HitboxOffset = { 4.5, 4.5, 4.5 },
		MaxTargets = { 2, 3, 4 },
		SwingAnimations = { "KatanaSwing1", "KatanaSwing2", "KatanaSwing3" },
		SwingSounds = { "KatanaSlash1", "KatanaSlash1", "KatanaSlash1" },
		ImpactSounds = { "KatanaSlash2", "KatanaSlash2", "KatanaSlash2" },
		EquipAnimation = "KatanaHold",
		Juice = {
			{ Component = "SwingTrail", Color = Color3.fromRGB(255, 120, 160), Lifetime = 0.1 },
			{
				Component = "Slash",
				Color = Color3.fromRGB(255, 50, 140),
				Size = 1.1,
				Steps = {
					{ Style = "Arc", Tilt = 40, Mirror = true, Height = 0.6 }, -- diagonal, sweeping left to right like its animation
					{ Style = "Arc", Tilt = -5 }, -- flat, sweeping right to left like its animation
					{ Style = "Arc", Tilt = 90, Mirror = true, Height = 0.6, Finisher = true }, -- Rising Moon Cut: vertical, bottom to top
				},
			},
			{ Component = "HitFlash" },
			{ Component = "HitReaction", Strength = 1 },
			{ Component = "DamageNumbers" },
			{ Component = "Knockback", Force = 12 },
			{ Component = "ScreenShake", On = "Landed", Strength = 0.1 },
			{ Component = "HitStop", On = "Kill", Duration = 0.04 },
			{ Component = "DeathPop", FlingChance = 0.5 },
		},
	},

	Greatsword = {
		Name = "Greatsword",
		Price = 150_000,
		Rarity = "UnCommon",
		Model = "Greatsword",
		PadScale = 2,
		FireMode = "Melee",
		ChainAttack = true,
		Damage = 60,
		Cooldown = { 0.55, 0.55, 0.8 },
		HitTime = { 0.15, 0.15, 0.225 },
		Range = 8,
		Hitbox = Vector3.new(11, 7, 9),
		HitboxOffset = 4.5,
		MaxTargets = 6,
		SwingAnimations = {
			{ Name = "GreatSwordSwing1", Speed = 2 },
			{ Name = "GreatSwordSwing2", Speed = 2 },
			{ Name = "GreatSwordSwing3", Speed = 2 },
		},
		-- One entry for every chain step, itself a pair of variants.
		SwingSounds = { { "Weapons/HeavySwing1", "Weapons/HeavySwing2" } },
		ImpactSounds = { { "Weapons/HeavyHit1", "Weapons/HeavyHit2" } },
		EquipAnimation = "GreatSwordHold",
		Juice = {
			{ Component = "SwingTrail", Color = Color3.fromRGB(255, 170, 60), Lifetime = 0.22 },
			{
				Component = "Slash",
				Color = Color3.fromRGB(255, 110, 20),
				Size = 1.45,
				Steps = {
					{ Style = "Arc", Tilt = -10, Height = 0 }, -- right to left, like its animation
					{ Style = "Arc", Tilt = 10, Mirror = true, Height = 0 }, -- left to right, like its animation
					{ Style = "Arc", Tilt = 60, Center = 25, Height = 0.5, Ring = "Ground", Finisher = true }, -- overhead smash, angled so it reads from behind
				},
			},
			{ Component = "HitFlash" },
			{ Component = "HitReaction", Strength = 1.4 },
			{ Component = "DamageNumbers" },
			{ Component = "Knockback", Force = 40 },
			{ Component = "ScreenShake", On = "Landed", Strength = 0.35 },
			{ Component = "HitStop", On = "Landed", Duration = 0.07 },
			{ Component = "DeathPop", FlingChance = 0.95 },
		},
	},

	-- Guns. Models are placeholders.
	Pistol = {
		Name = "Pistol",
		Price = 300_000,
		Rarity = "UnCommon",
		Model = "Pistol",
		FireMode = "Projectile",
		Damage = 80,
		Cooldown = 0.3,
		HitTime = 0,
		Range = 40,
		MaxTargets = 1,
		ProjectileSpeed = 220,
		Spread = 1.5,
		Grip = CFrame.new(0, 0, 0) * CFrame.Angles(math.rad(-90), 0, 0),
		-- Any of HitRadius, ExtraDistance, Color, Width, Length.
		Projectile = {},
		-- AnimationsConfig keys: the hold pose, and the animation on every shot.
		EquipAnimation = "PistolHold",
		SwingAnimations = "PistolShoot",
		SwingSounds = { "Weapons/PistolShot1", "Weapons/PistolShot2" },
		ImpactSounds = BULLET_IMPACTS,
		Juice = {
			{ Component = "MuzzleFlash", Size = 1.2 },
			{ Component = "Recoil", Distance = 0.25, Angle = 10, Time = 0.12 },
			{ Component = "ImpactBurst", Count = 5 },
			{ Component = "HitFlash" },
			{ Component = "HitReaction", Strength = 0.8 },
			{ Component = "DamageNumbers" },
			{ Component = "Knockback", Force = 6 },
			{ Component = "ScreenShake", On = "Fired", Strength = 0.04 },
			{ Component = "HitStop", On = "Kill", Duration = 0.03 },
			{ Component = "DeathPop" },
		},
	},

	-- An extra beside the GDD's weapons: the first automatic, between the
	-- Pistol and the Rifle. Light, fast shots at one enemy at a time. No shoot
	-- animation, since it would restart every shot; Recoil gives the kick.
	-- Placeholder hold animation (the Rifle's) and sounds (the Minigun's
	-- shot).
	SubmachineGun = {
		Name = "Submachine Gun",
		Price = 450_000,
		Rarity = "Rare",
		Model = "SubmachineGun",
		PadScale = 2,
		FireMode = "Projectile",
		Grip = CFrame.new(0, 0, 0) * CFrame.Angles(math.rad(-90), 0, 0),
		-- 50 a second.
		Damage = 46,
		Cooldown = 0.12,
		HitTime = 0,
		Range = 35,
		MaxTargets = 1,
		ProjectileSpeed = 240,
		Spread = 3,
		Projectile = { Width = 0.15, Length = 1.8 },
		EquipAnimation = "RifleHold",
		SwingSounds = { "Weapons/SmgShot1", "Weapons/SmgShot2", "Weapons/SmgShot3" },
		ImpactSounds = BULLET_IMPACTS,
		Juice = {
			{ Component = "MuzzleFlash", Size = 1 },
			{ Component = "Recoil", Distance = 0.1, Angle = 3, Time = 0.07 },
			{ Component = "ImpactBurst", Count = 3 },
			{ Component = "HitFlash" },
			{ Component = "HitReaction", Strength = 0.6 },
			{ Component = "DamageNumbers" },
			{ Component = "Knockback", Force = 3 },
			{ Component = "ScreenShake", On = "Fired", Strength = 0.02 },
			{ Component = "DeathPop" },
		},
	},

	Rifle = {
		Name = "Rifle",
		Price = 900_000,
		Rarity = "Rare",
		Model = "Rifle",
		PadScale = 2,
		FireMode = "Projectile",
		Damage = 315,
		Cooldown = 0.6,
		HitTime = 0,
		Range = 70,
		Grip = CFrame.new(0, 0, 0) * CFrame.Angles(math.rad(-90), 0, 0),
		-- Passes through the first enemy into a second.
		MaxTargets = 2,
		ProjectileSpeed = 320,
		Spread = 0,
		Projectile = { Length = 4 },
		EquipAnimation = "RifleHold",
		SwingAnimations = "RifleShoot",
		SwingSounds = { "Weapons/RifleShot1", "Weapons/RifleShot2" },
		ImpactSounds = BULLET_IMPACTS,
		Juice = {
			{ Component = "MuzzleFlash", Size = 1.8 },
			{ Component = "Recoil", Distance = 0.45, Angle = 14, Time = 0.18 },
			{ Component = "ImpactBurst", Count = 8 },
			{ Component = "HitFlash" },
			{ Component = "HitReaction", Strength = 1.2 },
			{ Component = "DamageNumbers" },
			{ Component = "Knockback", Force = 14 },
			{ Component = "ScreenShake", On = "Fired", Strength = 0.1 },
			{ Component = "HitStop", On = "Kill", Duration = 0.05 },
			{ Component = "DeathPop" },
		},
	},

	Shotgun = {
		Name = "Shotgun",
		Price = 3_000_000,
		Rarity = "Rare",
		Model = "Shotgun",
		PadScale = 2,
		FireMode = "Projectile",
		Grip = CFrame.new(0, 0, 0) * CFrame.Angles(math.rad(-90), 0, 0),
		-- Per pellet.
		Damage = 100,
		Cooldown = 0.85,
		HitTime = 0,
		Range = 24,
		MaxTargets = 1,
		ProjectileSpeed = 180,
		Pellets = 7,
		Spread = 9,
		Projectile = { Length = 1.5 },
		EquipAnimation = "ShotgunHold",
		SwingAnimations = "ShotgunShoot",
		SwingSounds = { "Weapons/ShotgunShot1", "Weapons/ShotgunShot2" },
		ImpactSounds = BULLET_IMPACTS,
		Juice = {
			{ Component = "MuzzleFlash", Size = 2.4 },
			{ Component = "Recoil", Distance = 0.6, Angle = 20, Time = 0.25 },
			{ Component = "ImpactBurst", Count = 4 },
			{ Component = "HitFlash" },
			{ Component = "HitReaction", Strength = 0.7 },
			{ Component = "DamageNumbers" },
			-- Per pellet, so a full blast shoves 7 times as hard.
			{ Component = "Knockback", Force = 4 },
			{ Component = "ScreenShake", On = "Fired", Strength = 0.16 },
			{ Component = "HitStop", On = "Landed", Duration = 0.04 },
			{ Component = "DeathPop", FlingChance = 0.5 },
		},
	},

	Minigun = {
		Name = "Minigun",
		Price = 12_000_000,
		Rarity = "Epic",
		Model = "Minigun",
		PadScale = 2,
		FireMode = "Projectile",
		Grip = CFrame.new(0, 0, 0) * CFrame.Angles(math.rad(-90), 0, 0),
		Damage = 190,
		Cooldown = 0.08,
		HitTime = 0,
		Range = 45,
		MaxTargets = 1,
		ProjectileSpeed = 260,
		Spread = 4,
		SpinUpTime = 0.6,
		Projectile = { Width = 0.15 },
		EquipAnimation = "MiniGunHold",
		SwingAnimations = "MiniGunShoot",
		SwingSounds = "Firearms/Minigun/MinigunShoot",
		-- No ImpactSounds: at this rate of fire they would only be noise.
		Juice = {
			{ Component = "MuzzleFlash", Size = 1 },
			{ Component = "Recoil", Distance = 0.12, Angle = 3, Time = 0.06 },
			{ Component = "BarrelSpin", Speed = 25, Sound = "Firearms/Minigun/MinigunWindup", EndSound = {Path = "Firearms/Minigun/MinigunWinddown", StartAt = .4} },
			{ Component = "ImpactBurst", Count = 3 },
			{ Component = "HitFlash" },
			{ Component = "HitReaction", Strength = 0.6 },
			{ Component = "DamageNumbers" },
			{ Component = "Knockback", Force = 3 },
			{ Component = "ScreenShake", On = "Fired", Strength = 0.025 },
			{ Component = "DeathPop" },
		},
	},

	-- Frozen Lands, an extra beside the GDD's two. The Flamethrower's icy
	-- sibling: a cone of snow (Stream) that freezes what it holds (Freeze).
	-- FlameStream's Snow style draws it; its Coolant glows and its nozzle
	-- breathes frost (the model's). No shoot animation, since it would replay
	-- every tick, and no sound yet. Placeholder hold animation (the Rifle's).
	FreezeGun = {
		Name = "Freeze Gun",
		Price = 25_000_000,
		Rarity = "Epic",
		Model = "FreezeGun",
		PadScale = 2,
		FireMode = "Stream",
		Grip = CFrame.new(0, 0, 0) * CFrame.Angles(math.rad(-90), 0, 0),
		-- Per tick, to each enemy in the snow: 60 a second.
		Damage = 270,
		Cooldown = 0.1,
		HitTime = 0,
		Range = 18,
		ConeAngle = 22,
		-- Enemies one tick can hit.
		MaxTargets = 6,
		-- A quarter of an enemy's health without a break, then frozen for 3 s:
		-- under half a second of snow on a 100-health Zombie, about 10 s on a
		-- 2500-health boss. Placeholder sounds for the crystal forming and
		-- melting.
		Freeze = { Share = 0.25, Duration = 3, Sound = "Weapons/IceFreeze", MeltSound = "Weapons/IceShatter" },
		EquipAnimation = "RifleHold",
		Juice = {
			{ Component = "FlameStream", Style = "Snow", Sound = "Weapons/FrostLoop" },
			-- A rumble rather than a kick: settled before the next tick.
			{ Component = "Recoil", Distance = 0.03, Angle = 1.5, Time = 0.08 },
			{ Component = "ImpactBurst", Color = Color3.fromRGB(200, 240, 255), Count = 2 },
			{ Component = "HitFlash", Color = Color3.fromRGB(150, 220, 255), Duration = 0.15 },
			{ Component = "HitReaction", Strength = 0.3 },
			{ Component = "DamageNumbers" },
			-- Per tick, so the snow slows the crowd; a frozen enemy isn't moved.
			{ Component = "Knockback", Force = 1.5 },
			{ Component = "DeathPop", Color = Color3.fromRGB(180, 230, 255), FlingChance = 0.3 },
		},
	},

	-- Lava Lands. Lobs its grenade (Projectile Part) where the target will be,
	-- bursting on the first thing it touches. DrumTurn hides the grenade in the
	-- barrel as it flies and turns the drum to the next one. Placeholder hold
	-- and shoot animations (the Rifle's).
	GrenadeLauncher = {
		Name = "Grenade Launcher",
		Price = 90_000_000,
		Rarity = "Legendary",
		Model = "GrenadeLauncher",
		PadScale = 2,
		FireMode = "Explosive",
		Grip = CFrame.new(0, 0, 0) * CFrame.Angles(math.rad(-90), 0, 0),
		-- At the middle of the blast; EXPLOSIVE's falloff takes it to half at
		-- the edge.
		Damage = 3_400,
		Cooldown = 0.9,
		HitTime = 0,
		Range = 55,
		-- Enemies one blast can hurt.
		MaxTargets = 12,
		-- Across the ground: a full-range lob takes 55/80 = 0.7 s.
		ProjectileSpeed = 80,
		Gravity = 70,
		BlastRadius = 8,
		Spread = 0,
		Projectile = { Part = "Grenade" },
		EquipAnimation = "RifleHold",
		SwingAnimations = "RifleShoot",
		SwingSounds = "Weapons/GrenadeLaunch",
		-- No ImpactSounds: the burst plays EXPLOSIVE.BLAST_SOUND, hit or miss.
		Juice = {
			{ Component = "DrumTurn" },
			{ Component = "MuzzleFlash", Size = 1.6 },
			{ Component = "Recoil", Distance = 0.55, Angle = 16, Time = 0.22 },
			{ Component = "ImpactBurst", Count = 10 },
			{ Component = "HitFlash" },
			{ Component = "HitReaction", Strength = 1.4 },
			{ Component = "DamageNumbers" },
			{ Component = "Knockback", Force = 30 },
			{ Component = "ScreenShake", On = "Landed", Strength = 0.25 },
			{ Component = "HitStop", On = "Kill", Duration = 0.05 },
			{ Component = "DeathPop", FlingChance = 0.9 },
		},
	},

	-- Lava Lands. Holds a cone of fire in front of the player (Stream): every
	-- tick, its Cooldown, burns each enemy in it. FlameStream draws the flames
	-- from the nozzle to the cone's end and lights them; the gun's Pilot keeps
	-- its own small flame (the model's). No shoot animation, since it would
	-- replay every tick, and no sound yet. Placeholder hold animation (the
	-- Rifle's).
	Flamethrower = {
		Name = "Flamethrower",
		Price = 175_000_000,
		Rarity = "Legendary",
		Model = "Flamethrower",
		PadScale = 2,
		FireMode = "Stream",
		Grip = CFrame.new(0, 0, 0) * CFrame.Angles(math.rad(-90), 0, 0),
		-- Per tick, to each enemy in the flames: 100 a second.
		Damage = 860,
		Cooldown = 0.1,
		HitTime = 0,
		Range = 20,
		ConeAngle = 25,
		-- Enemies one tick can burn.
		MaxTargets = 8,
		EquipAnimation = "RifleHold",
		Juice = {
			{ Component = "FlameStream", Sound = "Weapons/FlameLoop" },
			-- A rumble rather than a kick: settled before the next tick.
			{ Component = "Recoil", Distance = 0.03, Angle = 1.5, Time = 0.08 },
			{ Component = "ImpactBurst", Color = Color3.fromRGB(255, 150, 60), Count = 2 },
			{ Component = "HitFlash", Color = Color3.fromRGB(255, 120, 40), Duration = 0.15 },
			{ Component = "HitReaction", Strength = 0.4 },
			{ Component = "DamageNumbers" },
			-- Per tick, so the flames hold the crowd back.
			{ Component = "Knockback", Force = 2 },
			{ Component = "DeathPop", Color = Color3.fromRGB(255, 130, 40), FlingChance = 0.3 },
		},
	},

	-- Ocean Depths. Its shot is the harpoon itself (Projectile Part) on a rope,
	-- reeled back in to dock on the gun (ReturnSpeed), and it hits on the way
	-- back too. HarpoonReel hides the one on the gun meanwhile and turns the
	-- reel. Placeholder hold and shoot animations (the Rifle's) and sounds.
	HarpoonGun = {
		Name = "Harpoon Gun",
		Price = 350_000_000,
		Rarity = "Mythic",
		Model = "HarpoonGun",
		PadScale = 2,
		FireMode = "Projectile",
		Grip = CFrame.new(0, 0, 0) * CFrame.Angles(math.rad(-90), 0, 0),
		Damage = 9_500,
		Cooldown = 1.2,
		HitTime = 0,
		Range = 60,
		-- Passes through every enemy in its line.
		MaxTargets = 50,
		ProjectileSpeed = 150,
		Spread = 0,
		-- Out and back from full range: 66/150 + 66/140 = 0.91 s, inside the
		-- Cooldown, so it's docked before the next shot.
		Projectile = { Part = "Harpoon", ReturnSpeed = 140 },
		EquipAnimation = "RifleHold",
		SwingAnimations = "RifleShoot",
		SwingSounds = "Weapons/HarpoonShot",
		ImpactSounds = { "Weapons/HarpoonHit1", "Weapons/HarpoonHit2" },
		Juice = {
			{ Component = "HarpoonReel" },
			{ Component = "Recoil", Distance = 0.5, Angle = 12, Time = 0.2 },
			{ Component = "ImpactBurst", Count = 6 },
			{ Component = "HitFlash" },
			{ Component = "HitReaction", Strength = 1.2 },
			{ Component = "DamageNumbers" },
			{ Component = "Knockback", Force = 8 },
			{ Component = "ScreenShake", On = "Fired", Strength = 0.12 },
			{ Component = "HitStop", On = "Kill", Duration = 0.04 },
			{ Component = "DeathPop", FlingChance = 0.6 },
		},
	},

	-- Ancient Lands. Flies its rocket (Projectile Part) straight where the
	-- target will be (no Gravity), for a big blast that shoves hard. ReloadPart
	-- hides the rocket on the launcher until it reloads, and a second
	-- MuzzleFlash fires out of the back (Backblast). Placeholder hold and shoot
	-- animations (the Rifle's) and sounds.
	RocketLauncher = {
		Name = "Rocket Launcher",
		Price = 700_000_000,
		Rarity = "Mythic",
		Model = "RocketLauncher",
		PadScale = 2,
		FireMode = "Explosive",
		Grip = CFrame.new(0, 0, 0) * CFrame.Angles(math.rad(-90), 0, 0),
		-- At the middle of the blast; EXPLOSIVE's falloff takes it to half at
		-- the edge.
		Damage = 32_000,
		Cooldown = 1.6,
		HitTime = 0,
		Range = 70,
		-- Enemies one blast can hurt.
		MaxTargets = 20,
		-- A full-range shot takes 70/110 = 0.64 s.
		ProjectileSpeed = 110,
		BlastRadius = 14,
		Spread = 0,
		Projectile = { Part = "Rocket" },
		EquipAnimation = "RifleHold",
		SwingAnimations = "RifleShoot",
		SwingSounds = "Weapons/RocketLaunch",
		-- No ImpactSounds: the burst plays EXPLOSIVE.BLAST_SOUND, hit or miss.
		Juice = {
			{ Component = "ReloadPart" },
			{ Component = "MuzzleFlash", Size = 2 },
			{
				Component = "MuzzleFlash",
				Attachment = "Backblast",
				Size = 3,
				Color = Color3.fromRGB(255, 190, 120),
				Duration = 0.12,
			},
			{ Component = "Recoil", Distance = 0.8, Angle = 10, Time = 0.3 },
			{ Component = "ImpactBurst", Count = 14 },
			{ Component = "HitFlash" },
			{ Component = "HitReaction", Strength = 1.8 },
			{ Component = "DamageNumbers" },
			{ Component = "Knockback", Force = 50 },
			{ Component = "ScreenShake", On = "Fired", Strength = 0.15 },
			{ Component = "ScreenShake", On = "Landed", Strength = 0.4 },
			{ Component = "HitStop", On = "Kill", Duration = 0.06 },
			{ Component = "DeathPop", FlingChance = 1 },
		},
	},

	-- The last area's, the top of the ladder: a Minigun of small explosive
	-- rounds, flown straight (no Gravity) as orange balls (no Projectile
	-- Part), with no landing ring at this rate. Spins up and turns its
	-- Barrels like the Minigun, and uses its hold and shoot animations.
	ApocalypseMinigun = {
		Name = "Apocalypse Minigun",
		Price = 6_000_000_000,
		Rarity = "Secret",
		Model = "ApocalypseMinigun",
		PadScale = 2,
		FireMode = "Explosive",
		Grip = CFrame.new(0, 0, 0) * CFrame.Angles(math.rad(-90), 0, 0),
		-- At the middle of each round's blast; EXPLOSIVE's falloff takes it to
		-- half at the edge.
		Damage = 115_000,
		Cooldown = 0.1,
		HitTime = 0,
		Range = 50,
		-- Enemies one round's blast can hurt.
		MaxTargets = 6,
		ProjectileSpeed = 160,
		BlastRadius = 4,
		LandingRing = false,
		SpinUpTime = 0.8,
		Projectile = { Color = Color3.fromRGB(255, 120, 30), Width = 0.15 },
		EquipAnimation = "MiniGunHold",
		SwingAnimations = "MiniGunShoot",
		SwingSounds = "Firearms/Minigun/MinigunShoot2",
		-- No ImpactSounds: each burst plays EXPLOSIVE.BLAST_SOUND.
		Juice = {
			{ Component = "MuzzleFlash", Size = 1.2, Color = Color3.fromRGB(255, 140, 50) },
			{ Component = "Recoil", Distance = 0.14, Angle = 3, Time = 0.06 },
			{
				Component = "BarrelSpin",
				Speed = 30,
				Sound = "Firearms/Minigun/MinigunWindup",
				EndSound = { Path = "Firearms/Minigun/MinigunWinddown", StartAt = 0.4 },
			},
			{ Component = "ImpactBurst", Count = 4 },
			{ Component = "HitFlash" },
			{ Component = "HitReaction", Strength = 0.8 },
			{ Component = "DamageNumbers" },
			{ Component = "Knockback", Force = 4 },
			{ Component = "ScreenShake", On = "Fired", Strength = 0.03 },
			{ Component = "DeathPop", FlingChance = 0.8 },
		},
	},

	-- Area 8. A laser beam (Beam) held on the first enemy in its way, once its
	-- Prongs have spun up (SpinUpTime; BarrelSpin turns them). LaserBeam draws
	-- the beam from the lens to that enemy (or the first wall, or its Range)
	-- and brightens the Emitter while it fires. No shoot animation, since it would replay
	-- every tick. Placeholder hold animation (the Rifle's) and spin sounds
	-- (the Minigun's); no beam sound yet.
	LaserRifle = {
		Name = "Laser Rifle",
		Price = 2_000_000_000,
		Rarity = "Cosmic",
		Model = "LaserRifle",
		PadScale = 2,
		FireMode = "Beam",
		Grip = CFrame.new(0, 0, 0) * CFrame.Angles(math.rad(-90), 0, 0),
		-- Per tick, to each enemy in the beam: 150 a second.
		Damage = 9_300,
		Cooldown = 0.1,
		HitTime = 0,
		Range = 60,
		BeamWidth = 1.5,
		-- It stops at the first enemy it reaches.
		MaxTargets = 1,
		SpinUpTime = 0.6,
		EquipAnimation = "RifleHold",
		Juice = {
			{
				Component = "BarrelSpin",
				Part = "Prongs",
				Speed = 30,
				Sound = "Weapons/EnergySpinUp",
				EndSound = "Weapons/PowerDown",
			},
			{ Component = "LaserBeam", Sound = "Weapons/LaserLoop" },
			-- A rumble rather than a kick: settled before the next tick.
			{ Component = "Recoil", Distance = 0.03, Angle = 1, Time = 0.08 },
			{ Component = "ImpactBurst", Color = Color3.fromRGB(255, 80, 100), Count = 2 },
			{ Component = "HitFlash", Color = Color3.fromRGB(255, 60, 90), Duration = 0.12 },
			{ Component = "HitReaction", Strength = 0.4 },
			{ Component = "DamageNumbers" },
			{ Component = "Knockback", Force = 1.5 },
			{ Component = "DeathPop", FlingChance = 0.4 },
		},
	},

	-- Area 9. Each shot a bolt of lightning (Chain) that strikes its target
	-- and jumps on to the nearest enemies near it, each jump doing less, once
	-- its Electrodes have spun up (SpinUpTime; BarrelSpin turns them).
	-- Lightning draws the bolt for everyone who sees it. Placeholder hold and
	-- shoot animations (the Rifle's) and sounds.
	TeslaGun = {
		Name = "Tesla Gun",
		Price = 3_000_000_000,
		Rarity = "Cosmic",
		Model = "TeslaGun",
		PadScale = 2,
		FireMode = "Chain",
		Grip = CFrame.new(0, 0, 0) * CFrame.Angles(math.rad(-90), 0, 0),
		-- To its first target; each jump does JumpFalloff of the one before:
		-- 90, 68, 51, 38, 28.
		Damage = 70_000,
		Cooldown = 0.5,
		HitTime = 0,
		Range = 45,
		-- Its first target and up to 4 jumps.
		MaxTargets = 5,
		JumpRange = 14,
		JumpFalloff = 0.75,
		SpinUpTime = 0.5,
		EquipAnimation = "RifleHold",
		SwingAnimations = "RifleShoot",
		SwingSounds = { "Weapons/TeslaZap1", "Weapons/TeslaZap2" },
		ImpactSounds = "Weapons/TeslaHit",
		Juice = {
			{
				Component = "BarrelSpin",
				Part = "Electrodes",
				Speed = 25,
				Sound = "Weapons/EnergySpinUp",
				EndSound = "Weapons/PowerDown",
			},
			{ Component = "MuzzleFlash", Size = 1.6, Color = Color3.fromRGB(190, 140, 255), Duration = 0.08 },
			{ Component = "Recoil", Distance = 0.25, Angle = 6, Time = 0.15 },
			{ Component = "ImpactBurst", Color = Color3.fromRGB(200, 160, 255), Count = 6 },
			{ Component = "HitFlash", Color = Color3.fromRGB(210, 180, 255), Duration = 0.15 },
			{ Component = "HitReaction", Strength = 1 },
			{ Component = "DamageNumbers" },
			{ Component = "Knockback", Force = 6 },
			{ Component = "ScreenShake", On = "Fired", Strength = 0.06 },
			{ Component = "DeathPop", FlingChance = 0.5 },
		},
	},

	-- Area 9. Charges for its HitTime (ChargeGlow swells and brightens its
	-- Core meanwhile, the character keeps facing the target), then flies a
	-- slow plasma ball straight (no Gravity, no Projectile Part) for a huge
	-- blast. No shoot animation: it would play as the charge starts, so the
	-- kick is Recoil's, on the shot. Placeholder hold animation (the Rifle's)
	-- and sounds; the charge-up whirr plays as SwingSounds.
	PlasmaCannon = {
		Name = "Plasma Cannon",
		Price = 4_000_000_000,
		Rarity = "Secret",
		Model = "PlasmaCannon",
		PadScale = 2,
		FireMode = "Explosive",
		Grip = CFrame.new(0, 0, 0) * CFrame.Angles(math.rad(-90), 0, 0),
		-- At the middle of the blast; EXPLOSIVE's falloff takes it to half at
		-- the edge.
		Damage = 600_000, -- From the trigger: 1.5 s of charge, then the shot, then 0.7 s more.
		HitTime = 1.5,
		Cooldown = 2.2,
		Range = 75,
		-- Enemies one blast can hurt.
		MaxTargets = 25,
		-- A full-range shot takes 81/70 = 1.2 s.
		ProjectileSpeed = 70,
		BlastRadius = 18,
		-- A plasma ball 1.8 studs across (3 x Width), as forgiving to hit with.
		Projectile = { Color = Color3.fromRGB(80, 220, 255), Width = 0.6, HitRadius = 0.9 },
		EquipAnimation = "RifleHold",
		SwingSounds = "Weapons/PlasmaCharge",
		-- No ImpactSounds: the burst plays EXPLOSIVE.BLAST_SOUND, hit or miss.
		Juice = {
			{ Component = "ChargeGlow" },
			-- The shot itself, as the charge lets go.
			{ Component = "Sound", On = "Fired", Sound = "Weapons/PlasmaFire" },
			{ Component = "MuzzleFlash", Size = 2.6, Color = Color3.fromRGB(120, 230, 255), Duration = 0.12 },
			{ Component = "Recoil", Distance = 0.7, Angle = 14, Time = 0.35 },
			{ Component = "ImpactBurst", Count = 16 },
			{ Component = "HitFlash" },
			{ Component = "HitReaction", Strength = 2 },
			{ Component = "DamageNumbers" },
			{ Component = "Knockback", Force = 60 },
			{ Component = "ScreenShake", On = "Fired", Strength = 0.2 },
			{ Component = "ScreenShake", On = "Landed", Strength = 0.5 },
			{ Component = "HitStop", On = "Kill", Duration = 0.06 },
			{ Component = "DeathPop", FlingChance = 1 },
		},
	},
} :: { [string]: Weapon }

-- Stats that can be given per chain step.
WeaponsConfig.PER_STEP_STATS = { "Damage", "Cooldown", "HitTime", "Range", "Hitbox", "HitboxOffset", "MaxTargets" }

-- What each fire mode needs on top of the fields every weapon has.
local REQUIRED_BY_FIRE_MODE = {
	Melee = { "Hitbox", "HitboxOffset" },
	Projectile = { "ProjectileSpeed" },
	Explosive = { "ProjectileSpeed", "BlastRadius" },
	Stream = { "ConeAngle" },
	Beam = { "BeamWidth" },
	Chain = { "JumpRange", "JumpFalloff" },
}

-- Each ProjectileStats field, the CombatConfig.PROJECTILE value it overrides
-- (if any), and its type.
local PROJECTILE_STATS = {
	HitRadius = { Default = "HIT_RADIUS", Type = "number" },
	ExtraDistance = { Default = "EXTRA_DISTANCE", Type = "number" },
	Color = { Default = "COLOR", Type = "Color3" },
	Width = { Default = "WIDTH", Type = "number" },
	Length = { Default = "LENGTH", Type = "number" },
	Part = { Type = "string" },
	ReturnSpeed = { Type = "number" },
	RopeColor = { Default = "ROPE_COLOR", Type = "Color3" },
	RopeWidth = { Default = "ROPE_WIDTH", Type = "number" },
	RopeSag = { Default = "ROPE_SAG", Type = "number" },
}

-- A gun's projectile value: its own (Projectile entry), else
-- CombatConfig.PROJECTILE's (nil for a field without one).
function WeaponsConfig.GetProjectileStat(weapon: Weapon, field: string): any
	local own = weapon.Projectile and (weapon.Projectile :: any)[field]
	if own ~= nil then
		return own
	end
	local default = PROJECTILE_STATS[field].Default
	return if default then CombatConfig.PROJECTILE[default] else nil
end

-- Every animation a weapon names, however its Variants nest, as { Name, Speed }.
local function animations(weapon: Weapon): { { Name: string, Speed: any } }
	local found = {}
	local function add(value: any)
		if typeof(value) == "string" then
			table.insert(found, { Name = value })
		elseif typeof(value) == "table" and value.Name ~= nil then
			table.insert(found, value)
		elseif typeof(value) == "table" then
			for _, entry in value do
				add(entry)
			end
		end
	end
	add(weapon.SwingAnimations)
	add(weapon.EquipAnimation)
	return found
end

-- A per-step table that doesn't match the chain is a config mistake, and
-- guessing (wrapping, or reusing the last entry) would silently change damage,
-- so it stops the game from loading instead. So does a weapon missing what
-- its fire mode needs, a misspelt Projectile field, or an animation name that
-- isn't in AnimationsConfig (it would just never play) or has a bad Speed.
for id, weapon in WeaponsConfig.Items do
	for _, animation in animations(weapon) do
		if not AnimationsConfig[animation.Name] then
			error(`WeaponsConfig.{id}: animation "{animation.Name}" isn't in AnimationsConfig`)
		end
		local speed = animation.Speed
		if speed ~= nil and (typeof(speed) ~= "number" or speed <= 0) then
			error(`WeaponsConfig.{id}: animation "{animation.Name}" has Speed {speed}; it must be a number above 0`)
		end
	end
	if weapon.Projectile ~= nil then
		if weapon.FireMode ~= "Projectile" and weapon.FireMode ~= "Explosive" then
			error(`WeaponsConfig.{id}: only a gun can have a Projectile entry`)
		end
		for field, value in weapon.Projectile :: any do
			local stat = PROJECTILE_STATS[field]
			if not stat then
				error(`WeaponsConfig.{id}.Projectile: unknown field {field}`)
			end
			if typeof(value) ~= stat.Type then
				error(`WeaponsConfig.{id}.Projectile.{field} must be a {stat.Type}`)
			end
		end
	end

	local padScale = weapon.PadScale
	if padScale ~= nil and (typeof(padScale) ~= "number" or padScale <= 0) then
		error(`WeaponsConfig.{id}.PadScale must be a number above 0`)
	end

	if weapon.FireMode == "Chain" then
		local falloff = weapon.JumpFalloff
		if typeof(falloff) ~= "number" or falloff <= 0 or falloff > 1 then
			error(`WeaponsConfig.{id}.JumpFalloff must be above 0 and at most 1`)
		end
	end

	local freeze = weapon.Freeze
	if freeze ~= nil then
		if typeof(freeze) ~= "table" or typeof(freeze.Share) ~= "number" or typeof(freeze.Duration) ~= "number" then
			error(`WeaponsConfig.{id}.Freeze needs a Share and a Duration`)
		end
		if freeze.Share <= 0 or freeze.Duration <= 0 then
			error(`WeaponsConfig.{id}.Freeze: Share and Duration must be above 0`)
		end
		for _, field in { "Sound", "MeltSound" } do
			local sound = freeze[field]
			local valid = sound == nil
				or typeof(sound) == "string"
				or (typeof(sound) == "table" and typeof(sound.Path) == "string")
			if not valid then
				error(`WeaponsConfig.{id}.Freeze.{field} must be a sound name or path, or a table with a Path`)
			end
		end
	end

	local holdGrip = weapon.HoldGrip
	if holdGrip ~= nil then
		if typeof(holdGrip.Guard) ~= "Vector3" or typeof(holdGrip.Inhale) ~= "Vector3" or typeof(holdGrip.PalmDrop) ~= "number" then
			error(`WeaponsConfig.{id}.HoldGrip needs Guard and Inhale (Vector3 degrees) and a PalmDrop`)
		end
		if not weapon.EquipAnimation then
			error(`WeaponsConfig.{id}.HoldGrip needs an EquipAnimation to follow`)
		end
		for _, juice in weapon.Juice do
			if juice.Component == "Recoil" then
				error(`WeaponsConfig.{id}: HoldGrip and Recoil both move the hand weld; use one`)
			end
		end
	end

	local required = REQUIRED_BY_FIRE_MODE[weapon.FireMode]
	if not required then
		error(`WeaponsConfig.{id}: unknown FireMode {weapon.FireMode}`)
	end
	for _, field in required do
		if weapon[field] == nil then
			error(`WeaponsConfig.{id}: FireMode {weapon.FireMode} needs {field}`)
		end
	end
	if weapon.FireMode ~= "Melee" and weapon.ChainAttack then
		error(`WeaponsConfig.{id}: only a melee weapon can ChainAttack`)
	end

	local chainLength = 1
	if weapon.ChainAttack then
		if typeof(weapon.SwingAnimations) ~= "table" or #weapon.SwingAnimations < 2 then
			error(`WeaponsConfig.{id}: ChainAttack needs SwingAnimations to list at least 2 steps`)
		end
		chainLength = #weapon.SwingAnimations
	end

	for _, stat in WeaponsConfig.PER_STEP_STATS do
		local value = weapon[stat]
		if typeof(value) ~= "table" then
			continue
		end
		if not weapon.ChainAttack then
			error(`WeaponsConfig.{id}.{stat} is per step, but ChainAttack is off`)
		end
		if #value ~= chainLength then
			error(`WeaponsConfig.{id}.{stat} has {#value} steps, but SwingAnimations has {chainLength}`)
		end
	end

	if typeof(weapon.Price) ~= "number" or weapon.Price < 0 then
		error(`WeaponsConfig.{id}: needs a Price`)
	end
	if not table.find(WeaponsConfig.Order, id) then
		error(`WeaponsConfig.{id}: isn't in Order, so it can never be bought`)
	end
end
for index, id in WeaponsConfig.Order do
	if not WeaponsConfig.Items[id] then
		error(`WeaponsConfig.Order: no weapon {id}`)
	end
	if table.find(WeaponsConfig.Order, id) ~= index then
		error(`WeaponsConfig.Order: {id} is listed twice`)
	end
end

for index = 2, #WeaponsConfig.Order do
	local previous = WeaponsConfig.Items[WeaponsConfig.Order[index - 1]]
	local weapon = WeaponsConfig.Items[WeaponsConfig.Order[index]]
	if WeaponStats.DamagePerSecond(weapon) <= WeaponStats.DamagePerSecond(previous) then
		warn(`WeaponsConfig.Order: {weapon.Name} does less damage per second than {previous.Name}, the weapon before it`)
	end
	if weapon.Price <= previous.Price then
		warn(`WeaponsConfig.Order: {weapon.Name} costs no more than {previous.Name}, the weapon before it`)
	end
end

-- The weapon everyone owns from the start: the ladder's first.
WeaponsConfig.STARTER = WeaponsConfig.Order[1]

-- The next weapon on the ladder for a player owning `owned` ([id] = true),
-- or nil once they own them all.
function WeaponsConfig.GetNext(owned: { [string]: boolean }): string?
	for _, id in WeaponsConfig.Order do
		if not owned[id] then
			return id
		end
	end
	return nil
end

return WeaponsConfig
