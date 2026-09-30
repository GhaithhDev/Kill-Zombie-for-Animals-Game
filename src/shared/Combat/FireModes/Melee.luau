--[[
	Melee

	Turns a swing into a hitbox: a box in front of the attacker, turned toward
	the target when there is one, or straight ahead for a manual swing at
	nothing.
]]

local WeaponStats = require(script.Parent.Parent.WeaponStats)

local Melee = {}

export type Query = {
	CFrame: CFrame,
	Size: Vector3,
	Direction: Vector3,
}

function Melee.Build(weaponConfig, step: number, rootCFrame: CFrame, targetPosition: Vector3?): Query
	local origin = rootCFrame.Position
	local direction = rootCFrame.LookVector

	if targetPosition then
		local flat = (targetPosition - origin) * Vector3.new(1, 0, 1)
		if flat.Magnitude > 0.01 then
			direction = flat.Unit
		end
	end

	local facing = CFrame.lookAt(origin, origin + direction)
	return {
		CFrame = facing * CFrame.new(0, 0, -WeaponStats.Get(weaponConfig, "HitboxOffset", step)),
		Size = WeaponStats.Get(weaponConfig, "Hitbox", step),
		Direction = direction,
	}
end

return Melee
