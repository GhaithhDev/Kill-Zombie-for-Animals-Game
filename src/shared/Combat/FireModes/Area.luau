--[[
	Area

	A special attack's strike over a shape on the ground, all at once:
	  Line  Length studs from shot.Origin (else the attacker) along
	        shot.Direction (else the aim), Width studs wide: Phantom Dash's
	        cut, Railshot, Grand Haul, the Sweeping Beam's ticks
	  Cone  Range studs from shot.Origin (else the attacker), ConeAngle
	        degrees wide round the aim: Dragon's Breath
	Every target whose edge it touches (flat) is struck, nearest first and at
	most MaxTargets. The aim is shot.Direction, else toward shot.AimPoint or
	the target, else ahead.

	Each contact carries Shape = { Origin, Direction }, which goes to the
	server on the hit record. The server holds the origin to the attacker
	(ReadShape: within tolerance of where they stood, and the same for all
	the strike's hits) and checks every target against the same shape
	(Covers), so a client can't stretch a line into a circle.

	Needs Shape and its fields. Fire mode interface: see Melee's header.
]]

local Area = {}

Area.AnnouncesShots = false
Area.AimsAtClick = false

local FLAT = Vector3.new(1, 0, 1)
-- Up close a cone hits at any angle: within this many studs of its origin
-- (beyond the target's own radius).
local CONE_POINT_BLANK = 3
-- Studs two reports of one strike's origin may differ by and still match.
local SHAPE_MATCH = 0.5

-- Client only, so the server can require this module for Reach.
local ContextRouter = nil

export type Shape = { Origin: Vector3, Direction: Vector3 }

function Area.Reach(weaponConfig, _step: number): number
	if weaponConfig.Shape == "Line" then
		return weaponConfig.Length + weaponConfig.Width / 2
	end
	return weaponConfig.Range
end

-- The flat direction a strike aims along.
function Area.DirectionOf(shot): Vector3
	local root: CFrame = shot.Root
	local direction = shot.Direction
	if not direction then
		local toward = if shot.AimPoint then shot.AimPoint elseif shot.Target then shot.Target:GetPosition() else nil
		direction = if toward then toward - root.Position else root.LookVector
	end
	direction *= FLAT
	return if direction.Magnitude > 0.01 then direction.Unit else (root.LookVector * FLAT).Unit
end

-- Whether a target at `position` (`radius` wide) is inside the shape,
-- `tolerance` studs generous, and how far along (or out) it is. Shared by
-- the client's strike and the server's check.
function Area.Covers(config, shape: Shape, position: Vector3, radius: number, tolerance: number): (boolean, number)
	local offset = (position - shape.Origin) * FLAT
	if config.Shape == "Line" then
		local along = math.clamp(offset:Dot(shape.Direction), 0, config.Length)
		local gap = (offset - shape.Direction * along).Magnitude - radius
		return gap <= config.Width / 2 + tolerance, along
	end
	local distance = offset.Magnitude
	if distance - radius > config.Range + tolerance then
		return false, distance
	end
	if distance <= radius + CONE_POINT_BLANK + tolerance then
		return true, distance
	end
	local angle = math.deg(math.acos(math.clamp(offset.Unit:Dot(shape.Direction), -1, 1)))
	local slack = math.deg(math.asin(math.clamp((radius + tolerance) / distance, 0, 1)))
	return angle <= config.ConeAngle / 2 + slack, distance
end

-- Server: the shape a hit record names, if its origin is where the attacker
-- stood (within `tolerance`) and it's the same as the strike's other hits.
function Area.ReadShape(shot, record: any, tolerance: number): Shape?
	if typeof(record) ~= "table" then
		return nil
	end
	local origin, direction = record.Origin, record.Direction
	if typeof(origin) ~= "Vector3" or origin ~= origin or typeof(direction) ~= "Vector3" or direction ~= direction then
		return nil
	end
	direction *= FLAT
	if direction.Magnitude < 0.5 or direction.Magnitude > 1.5 or shot:DistanceTo(origin) > tolerance then
		return nil
	end
	local shape = { Origin = origin, Direction = direction.Unit }
	local pinned = shot.Shape
	if not pinned then
		shot.Shape = shape
		return shape
	end
	local same = (pinned.Origin - origin).Magnitude <= SHAPE_MATCH and pinned.Direction:Dot(shape.Direction) > 0.999
	return if same then pinned else nil
end

function Area.Fire(shot)
	if not ContextRouter then
		ContextRouter = require(script.Parent.Parent.ContextRouter)
	end
	local root: CFrame = shot.Root
	local shape: Shape = { Origin = shot.Origin or root.Position, Direction = Area.DirectionOf(shot) }
	local found = {}
	for _, target in ContextRouter.GetTargets() do
		local inside, along = Area.Covers(shot.Config, shape, target:GetPosition(), target.Radius or 0, 0)
		if inside then
			table.insert(found, { Target = target, Along = along })
		end
	end
	table.sort(found, function(a, b)
		return a.Along < b.Along
	end)

	local contacts = {}
	for i = 1, math.min(#found, shot.Config.MaxTargets) do
		local target = found[i].Target
		table.insert(contacts, { Target = target, Position = target:GetPosition(), Shape = shape })
	end
	if #contacts > 0 then
		shot.Report(contacts)
	end
end

return Area
