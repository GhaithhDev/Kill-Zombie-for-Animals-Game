--[[
	DamageMath

	The one place damage is calculated. The client predicts with it and the
	server recalculates with it, so it may only use values both sides have (the
	weapon config today, server-replicated stats later), and it always returns
	a whole number so rounding can't make the two sides disagree.
]]

local WeaponStats = require(script.Parent.WeaponStats)

local DamageMath = {}

function DamageMath.Compute(weaponConfig, step: number): number
	return math.floor(WeaponStats.Get(weaponConfig, "Damage", step))
end

return DamageMath
