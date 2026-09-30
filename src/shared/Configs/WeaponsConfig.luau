local WeaponsConfig = {}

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

export type Weapon = {
	Name: string,
	-- Model name under ReplicatedStorage.Shared.Assets.Weapons. Needs a Handle
	-- part (the grip); the swing trail uses TrailTop/TrailBottom attachments.
	Model: string,
	-- Module name under ReplicatedStorage.Shared.Combat.FireModes.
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

	Damage: PerStep<number>,
	-- Seconds from this swing to the next. On a chain, the last entry is the
	-- recovery after the finisher.
	Cooldown: PerStep<number>,
	-- Seconds from the start of the swing to the hit.
	HitTime: PerStep<number>,
	-- Auto-attack starts a swing when a target is this close (studs from the
	-- HumanoidRootPart). Keep it within the hitbox's reach
	-- (HitboxOffset + Hitbox.Z / 2) or the swing will miss.
	Range: PerStep<number>,
	Hitbox: PerStep<Vector3>,
	-- Studs in front of the HumanoidRootPart to the hitbox's centre.
	HitboxOffset: PerStep<number>,
	MaxTargets: PerStep<number>,

	-- AnimationsConfig keys. Without ChainAttack a table is a set of random
	-- variants; with it, each entry is one chain step (and can itself be a
	-- table of variants).
	SwingAnimations: Variants | { Variants },
	-- Sound names (or "Folder/Name" paths) under SoundService.SFX, following
	-- the same rules as SwingAnimations. On a chain, a list shorter than the
	-- chain wraps around. SwingSounds play on the swing; ImpactSounds once per
	-- swing that hits anything.
	SwingSounds: (Variants | { Variants })?,
	ImpactSounds: (Variants | { Variants })?,
	-- AnimationsConfig key played when the weapon is equipped.
	EquipAnimation: string?,
	-- Replaces CombatConfig.DEFAULT_GRIP for this weapon.
	Grip: CFrame?,
	Juice: { Juice },
}

-- The order the Studio-only weapon cycle key walks through.
WeaponsConfig.Order = { "Sword", "Katana", "Greatsword" }

WeaponsConfig.Items = {
	Sword = {
		Name = "Sword",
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
			{ Component = "DamageNumbers" },
			{ Component = "Knockback", Force = 22 },
			{ Component = "ScreenShake", On = "Landed", Strength = 0.18 },
			{ Component = "HitStop", On = "Kill", Duration = 0.05 },
			{ Component = "DeathPop" },
		},
	},

	Katana = {
		Name = "Katana",
		Model = "Katana",
		FireMode = "Melee",
		ChainAttack = true,
		Damage = { 12, 15 },
		Cooldown = { 0.45, 0.7 },
		HitTime = { 0.1, 0.15},
		Range = { 8.5, 9.5 },
		Hitbox = { Vector3.new(5, 6, 9), Vector3.new(5, 6, 9) },
		HitboxOffset = { 4.5, 4.5 },
		MaxTargets = { 2, 3 },
		SwingAnimations = { "KatanaSwing1", "KatanaSwing2"},
		SwingSounds = { "KatanaSlash1", "KatanaSlash1" },
		ImpactSounds = { "KatanaSlash2", "KatanaSlash2"},
		EquipAnimation = "KatanaIdle",
		Juice = {
			{ Component = "SwingTrail", Color = Color3.fromRGB(255, 120, 160), Lifetime = 0.1 },
			{ Component = "HitFlash" },
			{ Component = "DamageNumbers" },
			{ Component = "Knockback", Force = 12 },
			{ Component = "ScreenShake", On = "Landed", Strength = 0.1 },
			{ Component = "HitStop", On = "Kill", Duration = 0.04 },
			{ Component = "DeathPop" },
		},
	},

	Greatsword = {
		Name = "Greatsword",
		Model = "Greatsword",
		FireMode = "Melee",
		Damage = 60,
		Cooldown = 1.1,
		HitTime = 0.3,
		Range = 8,
		Hitbox = Vector3.new(11, 7, 9),
		HitboxOffset = 4.5,
		MaxTargets = 6,
		SwingAnimations = "BatSwing",
		SwingSounds = "Slide",
		ImpactSounds = "GroundSmash",
		EquipAnimation = nil,
		Juice = {
			{ Component = "SwingTrail", Color = Color3.fromRGB(255, 170, 60), Lifetime = 0.22 },
			{ Component = "HitFlash" },
			{ Component = "DamageNumbers" },
			{ Component = "Knockback", Force = 40 },
			{ Component = "ScreenShake", On = "Landed", Strength = 0.35 },
			{ Component = "HitStop", On = "Landed", Duration = 0.07 },
			{ Component = "DeathPop" },
		},
	},
} :: { [string]: Weapon }

-- Stats that can be given per chain step.
WeaponsConfig.PER_STEP_STATS = { "Damage", "Cooldown", "HitTime", "Range", "Hitbox", "HitboxOffset", "MaxTargets" }

-- A per-step table that doesn't match the chain is a config mistake, and
-- guessing (wrapping, or reusing the last entry) would silently change damage,
-- so it stops the game from loading instead.
for id, weapon in WeaponsConfig.Items do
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
end

return WeaponsConfig
