--[[
	Melee

	Turns a swing into a hitbox: a box in front of the attacker, turned toward
	the target when there is one, or straight ahead for a manual swing at
	nothing. At the hit moment it strikes the context's targets the box
	overlaps: the one the swing was aimed at first, then whoever is closest to
	the middle of the box, up to MaxTargets.

	A fire mode implements:
	  Fire(shot)                  client: works out what the attack touched
	                              and calls shot.Report(contacts), at once or
	                              as it happens
	  Reach(weaponConfig, step)   how far from the attacker's centre a hit can
	                              land (the server adds its own tolerance)
	  AnnouncesShots              true when the server is told of each shot
	                              before its hits (WeaponValidator.OpenShot)
	  AimsAtClick                 true when a click or tap aims it
	shot = { Weapon, Config, Step, Intent, Root, Muzzle, Target?, AimPoint?,
	Report }.
]]

local Workspace = game:GetService("Workspace")

local ContextRouter = require(script.Parent.Parent.ContextRouter)
local WeaponStats = require(script.Parent.Parent.WeaponStats)

local Melee = {}

Melee.AnnouncesShots = false
Melee.AimsAtClick = false

export type Query = {
	CFrame: CFrame,
	Size: Vector3,
	Direction: Vector3,
}

local overlapParams = OverlapParams.new()
overlapParams.FilterType = Enum.RaycastFilterType.Include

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

function Melee.Reach(weaponConfig, step: number): number
	local range = WeaponStats.Get(weaponConfig, "Range", step) or 0
	local hitbox = WeaponStats.Get(weaponConfig, "Hitbox", step)
	local offset = WeaponStats.Get(weaponConfig, "HitboxOffset", step) or 0
	local hitboxReach = if typeof(hitbox) == "Vector3" then offset + hitbox.Z / 2 else 0
	return math.max(range, hitboxReach)
end

function Melee.Fire(shot)
	local target = shot.Target
	local query = Melee.Build(shot.Config, shot.Step, shot.Root, target and target:GetPosition())

	overlapParams.FilterDescendantsInstances = ContextRouter.GetHittable()
	local struck = {}
	local seen = {}
	for _, part in Workspace:GetPartBoundsInBox(query.CFrame, query.Size, overlapParams) do
		local candidate = ContextRouter.TargetOf(part)
		if candidate and not seen[candidate] then
			seen[candidate] = true
			table.insert(struck, candidate)
		end
	end

	local center = query.CFrame.Position
	table.sort(struck, function(a, b)
		local aIsTarget, bIsTarget = a == target, b == target
		if aIsTarget ~= bIsTarget then
			return aIsTarget
		end
		return (a:GetPosition() - center).Magnitude < (b:GetPosition() - center).Magnitude
	end)

	-- Each struck where the swing met it: the middle of the box, which keeps a
	-- big boss's damage numbers on the attacker's side.
	local contacts = {}
	for i = 1, math.min(#struck, WeaponStats.Get(shot.Config, "MaxTargets", shot.Step)) do
		table.insert(contacts, { Target = struck[i], Position = center })
	end
	shot.Report(contacts)
end

return Melee
