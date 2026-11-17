--[[
	AttackConfig

	The config one attack runs on. An ordinary attack runs on its weapon's
	WeaponsConfig entry. A special attack's strike (SpecialAttacksConfig)
	runs on a copy of it with the strike's fields laid over: its own fire
	mode, Damage (DamageScale seconds of the weapon's damage per second),
	Cooldown (CooldownScale) and anything else it names. Both sides build the
	same copy from the same configs, so client prediction and server checks
	agree, and everything downstream (fire modes, DamageMath, the hit checks)
	reads it like any weapon config.

	A strike's copy has no chain (every per-step stat is its first step) and
	carries Strike (its name) and SpecialOf (the weapon id).
	Copies are built once and cached; load-time checks stop the game on a
	special that names a missing weapon, kind field or fire mode field.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local AnimationsConfig = require(ReplicatedStorage.Shared.Configs.Animations.AnimationsConfig)
local SpecialAttacksConfig = require(ReplicatedStorage.Shared.Configs.SpecialAttacksConfig)
local WeaponsConfig = require(ReplicatedStorage.Shared.Configs.WeaponsConfig)

--//Modules
local WeaponStats = require(script.Parent.WeaponStats)

local AttackConfig = {}

-- Fields of a strike entry that steer how it's built or checked, never
-- copied onto the config.
local STRIKE_ONLY = { DamageScale = true, CooldownScale = true, Count = true, Interval = true, SamePoint = true }

-- What each strike fire mode needs, on top of WeaponsConfig's own checks.
local REQUIRED = {
	Burst = { "BlastRadius" },
	Area = { "Shape" },
	Projectile = { "ProjectileSpeed" },
	Explosive = { "ProjectileSpeed", "BlastRadius" },
}
local SHAPE_FIELDS = {
	Line = { "Length", "Width" },
	Cone = { "Range", "ConeAngle" },
}

local cache: { [string]: { [string]: any } } = {}

local function build(weaponId: string, strikeName: string)
	local weapon = WeaponsConfig.Items[weaponId]
	local special = SpecialAttacksConfig.Items[weaponId]
	local strike = special and special.Strikes[strikeName]
	assert(weapon and strike, `AttackConfig: {weaponId} has no strike {strikeName}`)

	local config = table.clone(weapon)
	-- No chain: every per-step stat is its first step.
	config.ChainAttack = nil
	for _, stat in WeaponsConfig.PER_STEP_STATS do
		local value = config[stat]
		if typeof(value) == "table" then
			config[stat] = value[1]
		end
	end
	-- A strike through another fire mode is one hit per target.
	if strike.FireMode and strike.FireMode ~= weapon.FireMode then
		config.Pellets = nil
		config.Spread = nil
		config.SpinUpTime = nil
	end

	for key, value in strike do
		if not STRIKE_ONLY[key] then
			config[key] = value
		end
	end
	if strike.DamageScale then
		config.Damage = math.max(1, math.floor(WeaponStats.DamagePerSecond(weapon) * strike.DamageScale + 0.5))
	end
	if strike.CooldownScale then
		config.Cooldown = config.Cooldown * strike.CooldownScale
	end
	config.Strike = strikeName
	config.SpecialOf = weaponId
	return config
end

-- The config an attack runs on: the weapon's, or its special's strike.
function AttackConfig.Of(weaponId: string, strikeName: string?): any
	if strikeName == nil then
		return WeaponsConfig.Items[weaponId]
	end
	local byWeapon = cache[weaponId]
	if not byWeapon then
		byWeapon = {}
		cache[weaponId] = byWeapon
	end
	local config = byWeapon[strikeName]
	if not config then
		config = build(weaponId, strikeName)
		byWeapon[strikeName] = config
	end
	return config
end

-- Whether `weaponId`'s special has a strike called `strikeName` (both
-- client-sent, so checked before Of is trusted with them).
function AttackConfig.HasStrike(weaponId: any, strikeName: any): boolean
	if typeof(weaponId) ~= "string" or typeof(strikeName) ~= "string" then
		return false
	end
	local special = SpecialAttacksConfig.Items[weaponId]
	return special ~= nil and special.Strikes[strikeName] ~= nil
end

------------------------------------------------------------------------
-- Load-time checks
------------------------------------------------------------------------

for _, weaponId in WeaponsConfig.Order do
	local special = SpecialAttacksConfig.Items[weaponId]
	if not special then
		error(`SpecialAttacksConfig: {weaponId} has no special attack`)
	end
	for _, field in { "Name", "Kind", "Cooldown", "Duration", "Strikes" } do
		if special[field] == nil then
			error(`SpecialAttacksConfig.{weaponId}: needs {field}`)
		end
	end
end
for weaponId, special in SpecialAttacksConfig.Items do
	if not WeaponsConfig.Items[weaponId] then
		error(`SpecialAttacksConfig: no weapon {weaponId}`)
	end
	if special.Animation and not AnimationsConfig[special.Animation] then
		error(`SpecialAttacksConfig.{weaponId}: no animation {special.Animation} in AnimationsConfig`)
	end
	for strikeName, strike in special.Strikes do
		local config = AttackConfig.Of(weaponId, strikeName)
		for _, field in REQUIRED[config.FireMode] or {} do
			if config[field] == nil then
				error(`SpecialAttacksConfig.{weaponId}.{strikeName}: FireMode {config.FireMode} needs {field}`)
			end
		end
		local shape = SHAPE_FIELDS[config.Shape]
		if config.FireMode == "Area" and not shape then
			error(`SpecialAttacksConfig.{weaponId}.{strikeName}: Shape must be Line or Cone`)
		end
		for _, field in shape or {} do
			if config[field] == nil then
				error(`SpecialAttacksConfig.{weaponId}.{strikeName}: Shape {config.Shape} needs {field}`)
			end
		end
		if strike.Count == nil and strike.Interval == nil and not config.Cooldown then
			error(`SpecialAttacksConfig.{weaponId}.{strikeName}: needs a Count or an Interval`)
		end
	end
end

return AttackConfig
