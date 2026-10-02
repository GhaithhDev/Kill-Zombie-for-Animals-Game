--[[
	Projectiles

	Flies guns' projectiles on the client (FireModes/Projectile). Each one moves
	every frame and sweeps a sphere along its path through the active context's
	hittable parts (ContextRouter). What it touches is reported to the shot
	that fired it, grouped per frame. A projectile stops at its MaxTargets'th
	target, or once it has flown its Distance; a target that's dead or already
	struck by it is flown through.

	A shot without OnContacts (someone else's, drawn here) reports nothing:
	its projectiles only stop at what they touch.

	Hit-stop (JuiceDirector.Frozen) holds projectiles in the air, like enemies.
]]

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ContextRouter = require(script.Parent.ContextRouter)
local JuiceDirector = require(script.Parent.Juice.JuiceDirector)

-- How far past a part a projectile moves before looking again, and how many
-- looks one frame may take (each part it flies through costs one).
local SKIP_DISTANCE = 0.05
local MAX_CASTS_PER_STEP = 8

export type Spec = {
	Origin: Vector3,
	Directions: { Vector3 },
	Speed: number,
	Distance: number,
	MaxTargets: number,
	-- The sphere it sweeps, in studs: forgiveness around the streak.
	HitRadius: number,
	Color: Color3,
	Width: number,
	Length: number,
	-- Gets { { Target, Position } } each frame something is struck.
	OnContacts: (({ any }) -> ())?,
}

type Projectile = {
	Spec: Spec,
	Position: Vector3,
	Direction: Vector3,
	Flown: number,
	HitsLeft: number,
	Struck: { [any]: true },
	Part: BasePart,
}

local Projectiles = {}

local active: { Projectile } = {}
local folder: Folder? = nil
local connection: RBXScriptConnection? = nil

local castParams = RaycastParams.new()
castParams.FilterType = Enum.RaycastFilterType.Include
local overlapParams = OverlapParams.new()
overlapParams.FilterType = Enum.RaycastFilterType.Include

local function getFolder(): Folder
	if not folder or not folder.Parent then
		folder = Instance.new("Folder")
		folder.Name = "Projectiles"
		folder.Parent = Workspace
	end
	return folder :: Folder
end

local function draw(projectile: Projectile)
	-- The streak trails behind the tip, but never back past the muzzle.
	local spec = projectile.Spec
	local length = math.max(math.min(spec.Length, projectile.Flown), 0.05)
	local part = projectile.Part
	if part.Size.Z ~= length then
		part.Size = Vector3.new(spec.Width, spec.Width, length)
	end
	local center = projectile.Position - projectile.Direction * (length / 2)
	part.CFrame = CFrame.lookAt(center, center + projectile.Direction)
end

local function remove(index: number)
	local projectile = active[index]
	projectile.Part:Destroy()
	active[index] = active[#active]
	active[#active] = nil
end

local function strike(projectile: Projectile, target: any, position: Vector3, contacts: { [Spec]: { any } })
	projectile.Struck[target] = true
	projectile.HitsLeft -= 1
	local spec = projectile.Spec
	if spec.OnContacts then
		local list = contacts[spec]
		if not list then
			list = {}
			contacts[spec] = list
		end
		table.insert(list, { Target = target, Position = position })
	end
end

-- Moves one projectile `distance` along its path. Returns whether it stopped
-- on a target.
local function fly(projectile: Projectile, distance: number, contacts: { [Spec]: { any } }): boolean
	local direction = projectile.Direction
	local remaining = distance
	for _ = 1, MAX_CASTS_PER_STEP do
		if remaining <= 0 then
			break
		end
		local result = Workspace:Spherecast(projectile.Position, projectile.Spec.HitRadius, direction * remaining, castParams)
		if not result then
			break
		end
		projectile.Position += direction * result.Distance
		projectile.Flown += result.Distance
		remaining -= result.Distance

		local target = ContextRouter.TargetOf(result.Instance :: BasePart)
		if target and not projectile.Struck[target] then
			strike(projectile, target, result.Position, contacts)
			if projectile.HitsLeft <= 0 then
				return true
			end
		end
		-- A sphere that starts inside a part doesn't see it, so this one is
		-- flown through.
		local skip = math.min(SKIP_DISTANCE, remaining)
		projectile.Position += direction * skip
		projectile.Flown += skip
		remaining -= skip
	end
	projectile.Position += direction * remaining
	projectile.Flown += remaining
	return false
end

local function step(dt: number)
	if JuiceDirector.IsFrozen() then
		return
	end
	castParams.FilterDescendantsInstances = ContextRouter.GetHittable()

	local contacts: { [Spec]: { any } } = {}
	for index = #active, 1, -1 do
		local projectile = active[index]
		local spec = projectile.Spec
		local distance = math.min(spec.Speed * dt, spec.Distance - projectile.Flown)
		local stopped = fly(projectile, distance, contacts)
		if stopped or projectile.Flown >= spec.Distance - 1e-3 then
			remove(index)
		else
			draw(projectile)
		end
	end

	for spec, list in contacts do
		(spec.OnContacts :: any)(list)
	end

	if #active == 0 and connection then
		connection:Disconnect()
		connection = nil
	end
end

-- Targets the muzzle already sits inside: a sphere starting inside a part
-- doesn't see it, so a shot fired point-blank checks them first.
local function strikeAtMuzzle(projectiles: { Projectile }, spec: Spec)
	local origin = spec.Origin
	overlapParams.FilterDescendantsInstances = ContextRouter.GetHittable()
	local touching = {}
	for _, part in Workspace:GetPartBoundsInRadius(origin, spec.HitRadius, overlapParams) do
		local target = ContextRouter.TargetOf(part)
		if target and not table.find(touching, target) then
			table.insert(touching, target)
		end
	end
	if #touching == 0 then
		return
	end

	local contacts: { [Spec]: { any } } = {}
	for _, projectile in projectiles do
		for _, target in touching do
			if projectile.HitsLeft > 0 then
				strike(projectile, target, origin, contacts)
			end
		end
	end
	local list = contacts[spec]
	if list then
		(spec.OnContacts :: any)(list)
	end
end

function Projectiles.Fire(spec: Spec)
	local parent = getFolder()
	local spawned = {}
	for _, direction in spec.Directions do
		local part = Instance.new("Part")
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Material = Enum.Material.Neon
		part.Color = spec.Color
		part.Size = Vector3.new(spec.Width, spec.Width, 0.05)

		local projectile: Projectile = {
			Spec = spec,
			Position = spec.Origin,
			Direction = direction,
			Flown = 0,
			HitsLeft = spec.MaxTargets,
			Struck = {},
			Part = part,
		}
		draw(projectile)
		part.Parent = parent
		table.insert(spawned, projectile)
	end

	strikeAtMuzzle(spawned, spec)
	for _, projectile in spawned do
		if projectile.HitsLeft > 0 then
			table.insert(active, projectile)
		else
			projectile.Part:Destroy()
		end
	end

	if #active > 0 and not connection then
		connection = RunService.Heartbeat:Connect(step)
	end
end

return Projectiles
