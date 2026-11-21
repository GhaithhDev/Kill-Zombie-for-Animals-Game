--[[
	DamageMath

	The one place damage is calculated. The client predicts with it and the
	server recalculates with it, so it may only use values both sides have (the
	weapon config today, server-replicated stats later), and it always returns
	a whole number so rounding can't make the two sides disagree.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local CritConfig = require(ReplicatedStorage.Shared.Configs.CritConfig)

--//Modules
local WeaponStats = require(script.Parent.WeaponStats)

local DamageMath = {}

function DamageMath.Compute(weaponConfig, step: number): number
	return math.floor(WeaponStats.Get(weaponConfig, "Damage", step))
end

-- `scale` of a hit's damage (a blast's falloff), still whole and at least 1.
-- Each side scales by the distance it sees, so these can differ a little; the
-- server's health updates settle it.
function DamageMath.Scaled(weaponConfig, step: number, scale: number): number
	return math.max(1, math.floor(DamageMath.Compute(weaponConfig, step) * scale + 0.5))
end

-- A hit's `damage` (from Compute or Scaled) when it crits (Combat/Crit
-- decides whether it does), still whole.
function DamageMath.Critical(damage: number): number
	return math.floor(damage * CritConfig.DAMAGE_MULTIPLIER + 0.5)
end

return DamageMath
