local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AnimationsConfig = require(ReplicatedStorage.Shared.Configs.Animations.AnimationsConfig)
local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)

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
	-- Model name under ReplicatedStorage.Shared.Assets.Weapons. Needs a Handle
	-- part (the grip); the swing trail uses TrailTop/TrailBottom attachments,
	-- and a gun's shots leave from its Muzzle attachment.
	Model: string,
	-- Module name under ReplicatedStorage.Shared.Combat.FireModes: "Melee"
	-- (a hitbox in front of the player) or "Projectile" (a gun).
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
	-- projectiles fly this far (plus their ExtraDistance).
	Range: PerStep<number>,
	-- Melee only.
	Hitbox: PerStep<Vector3>?,
	-- Melee only. Studs in front of the HumanoidRootPart to the hitbox's centre.
	HitboxOffset: PerStep<number>?,
	-- Melee: enemies one swing can hit. Gun: enemies one projectile passes
	-- through before it stops (1 = the first one it touches).
	MaxTargets: PerStep<number>,

	-- Guns only (FireMode "Projectile"); none of these can be per step, and a
	-- gun can't ChainAttack.
	-- Studs per second.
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
	Juice: { Juice },
}

-- The ladder, each weapon for its Price (the first is everyone's from the
-- start). The shop frame offers the next one in this order; the pads sell any
-- of them. Lists every weapon exactly once.
WeaponsConfig.Order = { "Sword", "Katana", "Greatsword", "Pistol", "Rifle", "Shotgun", "Minigun", "HarpoonGun" }

WeaponsConfig.Items = {
	Sword = {
		Name = "Sword",
		Price = 0,
		Model = "Sword",
		FireMode = "Melee",
		Damage = 25,
		Cooldown = 0.55,
		HitTime = 0.15,
		Range = 7.5,
		Hitbox = Vector3.new(7, 6, 8),
		HitboxOffset = 4,
		MaxTargets = 3,
		SwingAnimations = "BatSwing",
		SwingSounds = "Slide",
		ImpactSounds = { "EggCracking", "FlashRed" },
		EquipAnimation = nil,
		Juice = {
			{ Component = "SwingTrail", Color = Color3.fromRGB(200, 230, 255), Lifetime = 0.15 },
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
		Model = "Katana",
		FireMode = "Melee",
		ChainAttack = true,
		Damage = { 25, 35 },
		Cooldown = { 0.45, 0.7 },
		HitTime = { 0.1, 0.15},
		Range = { 8.5, 9.5 },
		Hitbox = { Vector3.new(5, 6, 9), Vector3.new(5, 6, 9) },
		HitboxOffset = { 4.5, 4.5 },
		MaxTargets = { 2, 3 },
		SwingAnimations = { "KatanaSwing1", "KatanaSwing2"},
		SwingSounds = { "KatanaSlash1", "KatanaSlash1" },
		ImpactSounds = { "KatanaSlash2", "KatanaSlash2"},
		EquipAnimation = "KatanaHold",
		Juice = {
			{ Component = "SwingTrail", Color = Color3.fromRGB(255, 120, 160), Lifetime = 0.1 },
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
		Price = 25_000,
		Model = "Greatsword",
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
		SwingSounds = "Slide",
		ImpactSounds = "GroundSmash",
		EquipAnimation = "GreatSwordHold",
		Juice = {
			{ Component = "SwingTrail", Color = Color3.fromRGB(255, 170, 60), Lifetime = 0.22 },
			{ Component = "HitFlash" },
			{ Component = "HitReaction", Strength = 1.4 },
			{ Component = "DamageNumbers" },
			{ Component = "Knockback", Force = 40 },
			{ Component = "ScreenShake", On = "Landed", Strength = 0.35 },
			{ Component = "HitStop", On = "Landed", Duration = 0.07 },
			{ Component = "DeathPop", FlingChance = 0.95 },
		},
	},

	-- Guns. Sounds and models are placeholders.
	Pistol = {
		Name = "Pistol",
		Price = 100_000,
		Model = "Pistol",
		FireMode = "Projectile",
		Damage = 14,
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
		SwingSounds = "SlashHit1",
		ImpactSounds = "FlashRed",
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

	Rifle = {
		Name = "Rifle",
		Price = 350_000,
		Model = "Rifle",
		FireMode = "Projectile",
		Damage = 33,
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
		SwingSounds = "SlashHit3",
		ImpactSounds = "FlashRed",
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
		Price = 1_000_000,
		Model = "Shotgun",
		FireMode = "Projectile",
		Grip = CFrame.new(0, 0, 0) * CFrame.Angles(math.rad(-90), 0, 0),
		-- Per pellet.
		Damage = 7,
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
		SwingSounds = "GroundSmash",
		ImpactSounds = "EggCracking",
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
		Price = 3_000_000,
		Model = "Minigun",
		FireMode = "Projectile",
		Grip = CFrame.new(0, 0, 0) * CFrame.Angles(math.rad(-90), 0, 0),
		Damage = 5,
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
		ImpactSounds = "",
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

	-- Ocean Depths. Its shot is the harpoon itself (Projectile Part) on a rope,
	-- reeled back in to dock on the gun (ReturnSpeed), and it hits on the way
	-- back too. HarpoonReel hides the one on the gun meanwhile and turns the
	-- reel. Placeholder hold and shoot animations (the Rifle's) and sounds.
	HarpoonGun = {
		Name = "Harpoon Gun",
		Price = 2_000_000_000,
		Model = "HarpoonGun",
		FireMode = "Projectile",
		Grip = CFrame.new(0, 0, 0) * CFrame.Angles(math.rad(-90), 0, 0),
		Damage = 120,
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
		SwingSounds = "Slide",
		ImpactSounds = "SlashHit2",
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
} :: { [string]: Weapon }

-- Stats that can be given per chain step.
WeaponsConfig.PER_STEP_STATS = { "Damage", "Cooldown", "HitTime", "Range", "Hitbox", "HitboxOffset", "MaxTargets" }

-- What each fire mode needs on top of the fields every weapon has.
local REQUIRED_BY_FIRE_MODE = {
	Melee = { "Hitbox", "HitboxOffset" },
	Projectile = { "ProjectileSpeed" },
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
		if weapon.FireMode ~= "Projectile" then
			error(`WeaponsConfig.{id}: only a Projectile weapon can have a Projectile entry`)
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

	local required = REQUIRED_BY_FIRE_MODE[weapon.FireMode]
	if not required then
		error(`WeaponsConfig.{id}: unknown FireMode {weapon.FireMode}`)
	end
	for _, field in required do
		if weapon[field] == nil then
			error(`WeaponsConfig.{id}: FireMode {weapon.FireMode} needs {field}`)
		end
	end
	if weapon.FireMode == "Projectile" and weapon.ChainAttack then
		error(`WeaponsConfig.{id}: a Projectile weapon can't ChainAttack`)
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
