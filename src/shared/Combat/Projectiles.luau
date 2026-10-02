--[[
	Projectiles

	Flies guns' projectiles on the client (FireModes/Projectile). Each one moves
	every frame and sweeps a sphere along its path through the active context's
	hittable parts (ContextRouter). What it touches is reported to the shot
	that fired it, grouped per frame. A projectile is gone at the first thing
	that stops it, or once it has flown its Distance:
	  - its MaxTargets'th target (an earlier one is flown through, as is the
	    body of any enemy it already struck, even if that hit killed it)
	  - an enemy's body that can't be hit (dying, or still rising)
	  - the world: any part that collides and can be queried, or terrain,
	    along a thin ray. Characters are ignored, and so are invisible parts.

	A shot without OnContacts (someone else's, drawn here) reports nothing:
	its projectiles only stop at what they touch.

	Hit-stop (JuiceDirector.Frozen) holds projectiles in the air, like enemies,
	and slow motion (JuiceDirector.TimeScale) slows them.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ContextRouter = require(script.Parent.ContextRouter)
local JuiceDirector = require(script.Parent.Juice.JuiceDirector)

-- How far past a part a projectile moves before looking again, and how many
-- looks one frame may take (each part it flies through costs one).
local SKIP_DISTANCE = 0.05
local MAX_CASTS_PER_STEP = 8
-- A world part at least this transparent (an invisible wall) doesn't stop a
-- projectile.
local INVISIBLE = 0.9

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
	-- The models of the targets it struck, so it flies on through one that
	-- died of the hit.
	StruckModels: { Instance },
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
-- The world: everything but the hittable parts (castParams' job) and
-- characters. Effects (projectiles, orbs, corpses, cages) can't be queried.
local worldParams = RaycastParams.new()
worldParams.FilterType = Enum.RaycastFilterType.Exclude
worldParams.RespectCanCollide = true
worldParams.IgnoreWater = true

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
	if typeof(target.Model) == "Instance" then
		table.insert(projectile.StruckModels, target.Model)
	end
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

local function advance(projectile: Projectile, distance: number)
	projectile.Position += projectile.Direction * distance
	projectile.Flown += distance
end

-- How far along `travel` from `from` the world stops a projectile, if it does.
local function worldStop(from: Vector3, travel: Vector3): number?
	local covered = 0
	for _ = 1, MAX_CASTS_PER_STEP do
		local result = Workspace:Raycast(from, travel, worldParams)
		if not result then
			return nil
		end
		local part = result.Instance
		if part:IsA("Terrain") or (part :: BasePart).Transparency < INVISIBLE then
			return covered + result.Distance
		end
		-- An invisible wall: on past it.
		local past = result.Distance + SKIP_DISTANCE
		if past >= travel.Magnitude then
			return nil
		end
		covered += past
		from += travel.Unit * past
		travel = travel.Unit * (travel.Magnitude - past)
	end
	return nil
end

local function struckBody(projectile: Projectile, part: Instance): boolean
	for _, model in projectile.StruckModels do
		if part:IsDescendantOf(model) then
			return true
		end
	end
	return false
end

-- Moves one projectile `distance` along its path. Returns whether something
-- stopped it.
local function fly(projectile: Projectile, distance: number, contacts: { [Spec]: { any } }): boolean
	local direction = projectile.Direction
	local remaining = distance
	for _ = 1, MAX_CASTS_PER_STEP do
		if remaining <= 0 then
			break
		end
		local wall = worldStop(projectile.Position, direction * remaining)
		local result = Workspace:Spherecast(projectile.Position, projectile.Spec.HitRadius, direction * remaining, castParams)
		if result and (not wall or result.Distance <= wall) then
			advance(projectile, result.Distance)
			remaining -= result.Distance

			local part = result.Instance
			local target = ContextRouter.TargetOf(part :: BasePart)
			if target then
				if not projectile.Struck[target] then
					strike(projectile, target, result.Position, contacts)
					if projectile.HitsLeft <= 0 then
						return true
					end
				end
			elseif not struckBody(projectile, part) then
				-- A body that can't be hit (dying, or still rising) stops it.
				return true
			end
			-- A sphere that starts inside a part doesn't see it, so this one is
			-- flown through.
			local skip = math.min(SKIP_DISTANCE, remaining)
			advance(projectile, skip)
			remaining -= skip
		elseif wall then
			advance(projectile, wall)
			return true
		else
			break
		end
	end
	advance(projectile, remaining)
	return false
end

local function step(dt: number)
	if JuiceDirector.IsFrozen() then
		return
	end
	dt *= JuiceDirector.TimeScale()
	local hittable = ContextRouter.GetHittable()
	castParams.FilterDescendantsInstances = hittable
	local exclude = table.clone(hittable)
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	worldParams.FilterDescendantsInstances = exclude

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
			StruckModels = {},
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
