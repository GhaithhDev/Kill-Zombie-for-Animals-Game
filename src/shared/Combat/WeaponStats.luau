--[[
	WeaponStats

	Reads weapon config values that can vary by chain step or come as a set of
	random variants (see WeaponsConfig). Shared, so the client and server read
	a step's stats the same way.
]]

local WeaponStats = {}

function WeaponStats.ChainLength(weaponConfig): number
	return if weaponConfig.ChainAttack then #weaponConfig.SwingAnimations else 1
end

-- A stat's value for a chain step. Steps outside the chain are nil, so a
-- caller validating a client-sent step gets nothing back rather than a
-- neighbouring step's value.
function WeaponStats.Get(weaponConfig, stat: string, step: number): any
	local value = weaponConfig[stat]
	if typeof(value) == "table" then
		return value[step]
	end
	return value
end

-- How hard a weapon hits one target over time: every step of its chain, all
-- of a gun's pellets, and a tethered projectile's way back (it strikes the
-- same enemy out and back), over the time the chain takes. What the shop and
-- the new-item popup show, and what "more powerful" means on the ladder.
function WeaponStats.DamagePerSecond(weaponConfig): number
	local damage, time = 0, 0
	for step = 1, WeaponStats.ChainLength(weaponConfig) do
		damage += WeaponStats.Get(weaponConfig, "Damage", step) * (weaponConfig.Pellets or 1)
		time += WeaponStats.Get(weaponConfig, "Cooldown", step)
	end
	local projectile = weaponConfig.Projectile
	if projectile and projectile.ReturnSpeed then
		damage *= 2
	end
	return if time > 0 then damage / time else 0
end

-- Picks one entry from a Variants value: a string (or an animation's
-- { Name, Speed } table) is itself, a list gives a random entry that isn't the
-- one picked last time from that same list. `memory` remembers the last pick
-- per list and belongs to the caller.
function WeaponStats.PickVariant(variants: any, memory: { [any]: number }): any
	if typeof(variants) ~= "table" or variants.Name ~= nil then
		return variants
	end
	local count = #variants
	if count <= 1 then
		return variants[1]
	end

	local last = memory[variants]
	local index
	if last then
		-- Drawn from every index but the last one picked.
		index = math.random(count - 1)
		if index >= last then
			index += 1
		end
	else
		index = math.random(count)
	end
	memory[variants] = index
	return variants[index]
end

-- The entry to use for a swing's animation or sound: a name, or for an
-- animation possibly a { Name, Speed } table (see AnimationOf). On a chain
-- weapon a table lists one entry per step (wrapping when it's shorter than the
-- chain), and each entry can itself be a set of variants; otherwise the whole
-- value is one set of variants.
function WeaponStats.Pick(weaponConfig, field: string, step: number, memory: { [any]: number }): any
	local value = weaponConfig[field]
	if value == nil then
		return nil
	end
	if weaponConfig.ChainAttack and typeof(value) == "table" then
		value = value[(step - 1) % #value + 1]
	end
	return WeaponStats.PickVariant(value, memory)
end

-- A picked animation's AnimationsConfig key and the speed to play it at.
function WeaponStats.AnimationOf(picked: any): (string?, number)
	if typeof(picked) == "table" then
		return picked.Name, picked.Speed or 1
	end
	return picked, 1
end

return WeaponStats
