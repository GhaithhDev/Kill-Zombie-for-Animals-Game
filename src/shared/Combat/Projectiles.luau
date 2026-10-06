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

	A projectile is a neon streak, or a copy of its Template (a part of the
	gun's model, like the Harpoon Gun's harpoon) flying front first.

	A tethered one (Spec.Tether, the Harpoon Gun's) flies on a rope from the
	gun, drooping as it pays out. Where it would be gone it's reeled back in
	instead, the rope pulled straight: dragged tail first toward the gun, it
	docks onto the gun's own copy of its Template. Nothing stops it on the way
	back, and it strikes what it passes again (a second pass: what it struck
	on the way out can be struck once more). Tether.OnUpdate follows it.

	Hit-stop (JuiceDirector.Frozen) holds projectiles in the air, like enemies,
	and slow motion (JuiceDirector.TimeScale) slows them.

	WorldStop gives other straight lines (FireModes/Beam's beam) the same
	world check.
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
-- Turns a CFrame.lookAt so a template's +Y points along it and its +Z up.
local TEMPLATE_TURN = CFrame.Angles(-math.pi / 2, 0, 0)
-- A rope's droop is this share of how far its Beam curve's control points sit
-- below its ends (the middle of a cubic Bezier).
local BEZIER_MIDDLE = 0.75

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
	-- Flown instead of the streak, copied per projectile: its front (+Y face)
	-- at the tip, its top (+Z) up.
	Template: BasePart?,
	-- Ties a Template projectile to the gun on a rope, to be reeled back in.
	Tether: Tether?,
	-- Gets { { Target, Position } } each frame something is struck.
	OnContacts: (({ any }) -> ())?,
}

export type Tether = {
	-- Where the rope leaves the gun.
	Anchor: Attachment,
	-- The gun's own copy of the Template, where it docks (tip on tip).
	Dock: BasePart,
	-- Studs per second it's reeled back in.
	Speed: number,
	RopeColor: Color3,
	RopeWidth: number,
	-- How far the rope droops while it pays out, as a share of its length.
	RopeSag: number,
	-- Every frame it's out: the projectile's part (to tell them apart), studs
	-- from its tip to the dock's, and whether it has docked (or was dropped,
	-- its gun gone). Last called with docked = true.
	OnUpdate: ((key: BasePart, paidOut: number, docked: boolean) -> ())?,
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
	-- A tethered one: its rope, and whether it's being reeled back in.
	Rope: Beam?,
	Returning: boolean,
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
	local spec = projectile.Spec
	if spec.Template then
		local part = projectile.Part
		local center = projectile.Position - projectile.Direction * (part.Size.Y / 2)
		part.CFrame = CFrame.lookAt(center, center + projectile.Direction) * TEMPLATE_TURN
		return
	end
	-- The streak trails behind the tip, but never back past the muzzle.
	local length = math.max(math.min(spec.Length, projectile.Flown), 0.05)
	local part = projectile.Part
	if part.Size.Z ~= length then
		part.Size = Vector3.new(spec.Width, spec.Width, length)
	end
	local center = projectile.Position - projectile.Direction * (length / 2)
	part.CFrame = CFrame.lookAt(center, center + projectile.Direction)
end

-- Where a tethered projectile's tip docks: the tip of the gun's own copy.
local function dockTip(tether: Tether): Vector3
	local dock = tether.Dock
	return dock.CFrame:PointToWorldSpace(Vector3.new(0, dock.Size.Y / 2, 0))
end

local function report(projectile: Projectile, docked: boolean)
	local tether = projectile.Spec.Tether
	if tether and tether.OnUpdate then
		local paidOut = if docked then 0 else (projectile.Position - dockTip(tether)).Magnitude
		tether.OnUpdate(projectile.Part, paidOut, docked)
	end
end

-- Turns an attachment so its X axis (the way a Beam curves from it) points
-- along `worldAxis`, straight up or down.
local function pointAxis(attachment: Attachment, worldAxis: Vector3)
	local parent = attachment.Parent :: BasePart
	local world = CFrame.fromMatrix(Vector3.zero, worldAxis, Vector3.xAxis)
	attachment.CFrame = CFrame.new(attachment.Position) * parent.CFrame.Rotation:Inverse() * world
end

-- Droops a paying-out rope by its RopeSag: both of the Beam's control points
-- below its ends. Reeled in, it's straight.
local function drawRope(projectile: Projectile)
	local rope = projectile.Rope
	if not rope or not rope.Attachment0 or not rope.Attachment0.Parent then
		return
	end
	local curve = 0
	if not projectile.Returning then
		local length = (rope.Attachment1.WorldPosition - rope.Attachment0.WorldPosition).Magnitude
		curve = (projectile.Spec.Tether :: Tether).RopeSag * length / BEZIER_MIDDLE
		pointAxis(rope.Attachment0, -Vector3.yAxis)
		pointAxis(rope.Attachment1, Vector3.yAxis)
	end
	rope.CurveSize0 = curve
	rope.CurveSize1 = curve
end

-- The rope from the gun (an attachment of its own at the Anchor's place, so
-- each projectile has one) to the middle of the projectile's back face.
local function tie(projectile: Projectile)
	local tether = projectile.Spec.Tether :: Tether
	local part = projectile.Part
	local from = Instance.new("Attachment")
	from.Name = "TetherRope"
	from.CFrame = tether.Anchor.CFrame
	from.Parent = tether.Anchor.Parent
	local to = Instance.new("Attachment")
	to.Name = "RopeEnd"
	to.Position = Vector3.new(0, -part.Size.Y / 2, 0)
	to.Parent = part

	local rope = Instance.new("Beam")
	rope.Attachment0 = from
	rope.Attachment1 = to
	rope.Color = ColorSequence.new(tether.RopeColor)
	rope.Transparency = NumberSequence.new(0)
	rope.Width0 = tether.RopeWidth
	rope.Width1 = tether.RopeWidth
	rope.FaceCamera = true
	rope.LightInfluence = 1
	rope.Segments = 10
	rope.Parent = part
	projectile.Rope = rope
end

local function remove(index: number)
	local projectile = active[index]
	if projectile.Spec.Tether then
		report(projectile, true)
	end
	if projectile.Rope and projectile.Rope.Attachment0 then
		projectile.Rope.Attachment0:Destroy()
	end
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

-- The world checks leave out the hittable parts and every character.
local function excludeFromWorld(hittable: { Instance })
	local exclude = table.clone(hittable)
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	worldParams.FilterDescendantsInstances = exclude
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
-- stopped it. On its way back (tethered) nothing does: walls, bodies and its
-- last target are flown through.
local function fly(projectile: Projectile, distance: number, contacts: { [Spec]: { any } }): boolean
	local direction = projectile.Direction
	local returning = projectile.Returning
	local remaining = distance
	for _ = 1, MAX_CASTS_PER_STEP do
		if remaining <= 0 then
			break
		end
		local wall = if returning then nil else worldStop(projectile.Position, direction * remaining)
		local result = Workspace:Spherecast(projectile.Position, projectile.Spec.HitRadius, direction * remaining, castParams)
		if result and (not wall or result.Distance <= wall) then
			advance(projectile, result.Distance)
			remaining -= result.Distance

			local part = result.Instance
			local target = ContextRouter.TargetOf(part :: BasePart)
			if target then
				if not projectile.Struck[target] and projectile.HitsLeft > 0 then
					strike(projectile, target, result.Position, contacts)
					if projectile.HitsLeft <= 0 and not returning then
						return true
					end
				end
			elseif not returning and not struckBody(projectile, part) then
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

-- A tethered projectile, where it would be gone: reeled back from here on,
-- on a fresh pass.
local function startReturn(projectile: Projectile)
	projectile.Returning = true
	projectile.Struck = {}
	projectile.HitsLeft = projectile.Spec.MaxTargets
	draw(projectile)
	drawRope(projectile)
end

-- Pulls a tethered projectile `dt` along its rope toward the gun, striking
-- what it passes. Its tip points away from the gun (it's dragged tail
-- first), turning to the dock's way over the last of its length. Returns
-- whether it's back (or dropped, its gun gone).
local function reelIn(projectile: Projectile, dt: number, contacts: { [Spec]: { any } }): boolean
	local tether = projectile.Spec.Tether :: Tether
	local dock = tether.Dock
	if not dock.Parent then
		return true
	end
	local toDock = dockTip(tether) - projectile.Position
	local distance = toDock.Magnitude
	local move = math.min(tether.Speed * dt, distance)
	if distance > 1e-3 then
		projectile.Direction = toDock / distance
		fly(projectile, move, contacts)
	end
	local left = distance - move
	if left <= 1e-3 then
		return true
	end

	local part = projectile.Part
	local length = part.Size.Y
	local away = (CFrame.lookAt(Vector3.zero, -projectile.Direction) * TEMPLATE_TURN).Rotation
	local rotation = away:Lerp(dock.CFrame.Rotation, math.clamp(1 - left / length, 0, 1))
	part.CFrame = CFrame.new(projectile.Position - rotation.YVector * (length / 2)) * rotation
	return false
end

local function step(dt: number)
	if JuiceDirector.IsFrozen() then
		return
	end
	dt *= JuiceDirector.TimeScale()
	local hittable = ContextRouter.GetHittable()
	castParams.FilterDescendantsInstances = hittable
	excludeFromWorld(hittable)

	local contacts: { [Spec]: { any } } = {}
	for index = #active, 1, -1 do
		local projectile = active[index]
		local spec = projectile.Spec
		if projectile.Returning then
			if reelIn(projectile, dt, contacts) then
				remove(index)
			else
				report(projectile, false)
			end
			continue
		end
		local distance = math.min(spec.Speed * dt, spec.Distance - projectile.Flown)
		local stopped = fly(projectile, distance, contacts)
		if stopped or projectile.Flown >= spec.Distance - 1e-3 then
			if spec.Tether then
				startReturn(projectile)
				report(projectile, false)
			else
				remove(index)
			end
		else
			draw(projectile)
			drawRope(projectile)
			report(projectile, false)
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

local function newPart(spec: Spec): BasePart
	local template = spec.Template
	if template then
		local part = template:Clone()
		-- Free of the joints that held it to the gun.
		for _, item in part:GetDescendants() do
			if item:IsA("JointInstance") or item:IsA("WeldConstraint") or item:IsA("Constraint") then
				item:Destroy()
			end
		end
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		return part
	end
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = spec.Color
	part.Size = Vector3.new(spec.Width, spec.Width, 0.05)
	return part
end

function Projectiles.Fire(spec: Spec)
	local parent = getFolder()
	local spawned = {}
	for _, direction in spec.Directions do
		local part = newPart(spec)
		local projectile: Projectile = {
			Spec = spec,
			Position = spec.Origin,
			Direction = direction,
			Flown = 0,
			HitsLeft = spec.MaxTargets,
			Struck = {},
			StruckModels = {},
			Part = part,
			Returning = false,
		}
		draw(projectile)
		part.Parent = parent
		if spec.Tether then
			tie(projectile)
			drawRope(projectile)
			report(projectile, false)
		end
		table.insert(spawned, projectile)
	end

	strikeAtMuzzle(spawned, spec)
	for _, projectile in spawned do
		if projectile.HitsLeft > 0 then
			table.insert(active, projectile)
		elseif spec.Tether then
			-- Spent at the muzzle: straight back in.
			startReturn(projectile)
			table.insert(active, projectile)
		else
			projectile.Part:Destroy()
		end
	end

	if #active > 0 and not connection then
		connection = RunService.Heartbeat:Connect(step)
	end
end

-- How far along `travel` from `from` the world stops a straight line (a
-- beam), if it does, by the same rules as a projectile.
function Projectiles.WorldStop(from: Vector3, travel: Vector3): number?
	excludeFromWorld(ContextRouter.GetHittable())
	return worldStop(from, travel)
end

return Projectiles
