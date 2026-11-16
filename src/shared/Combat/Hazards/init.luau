--[[
	Hazards

	What an enemy attack can hurt, as data: the shapes on the ground it's
	dangerous in, when, and how a player dodges each. An attack kind that
	has a `Hazards(attack, follow)` function lists them (EnemyAttacks); the
	same list is built on the server and on every client from the attack's
	plan, so all sides agree on what hits.

	The hit player's own client judges them every frame against its own
	character, on the clock the attack is drawn at (Hazards/LocalJudge), so
	what you see is what hits, with no delay. The server takes its report,
	and also catches clear hits nobody reported (Hazards/Judge).

	A hazard:
	  Shape        "Circle", "Box" or "Ring".
	  From, To     Server times it's dangerous between.
	  Dodge        "Outside" (default; be out of the shape) or "Airborne"
	               (be off the ground as it reaches you).
	  Damage       Dealt per hit.
	  Group        Hazards sharing a Group hit a player once between them
	               (a line of fences, a set of splashes); default each its own.
	  Rehit        Seconds after a hit it can hit the same player again;
	               default once.
	  Knock        false: it hurts without throwing (a strip that keeps
	               burning); default it throws, once per KnockGroup.
	  KnockGroup   Hazards sharing a KnockGroup throw a player once between
               them; default the whole attack, so a player is thrown once
               per attack (each charge of a rampage has its own).
  KnockFrom    Where a hit player is thrown away from (a Vector3 or a
	               function of their position); default the shape's middle.
	               For an attack whose Knockback pulls (Pull), where they're
	               pulled toward instead.
	  Victims      The most players it can hit between them all (a bandage
	               that catches one); default any number. The server keeps
	               to it, first come. Each client also holds back while as
	               many party members in the same fight are inside it and
	               ahead of it (LocalJudge), or once the attack names who
	               was caught (its State.CaughtUserId).
	  ClaimOrder   With Victims: a function of a player's position giving
	               who it reaches first (lowest first), e.g. the distance
	               along a line; default the distance from its middle.

	  Circle   Center (a Vector3, or a function of time for one that moves,
	           like a charging boss or the enemy itself) and Radius.
	  Box      Center, Direction (flat, its length's way), Length, Width.
	           Center and Length can be functions of time, for a box that
	           grows (a bandage shooting out covers all it has passed).
	  Ring     Center, StartRadius, Speed (studs a second from From), MaxRadius:
	           a shockwave rolling out. It hits as its middle line crosses
	           you; Width is only how it's drawn.
	  Sector   Center, Direction (flat, its middle's way), Angle (its full
	           width in degrees) and Radius: a slice of a circle, like a
	           cone in front of an enemy or one wedge of a pattern round it.

	All positions are flat (Y ignored). Test sweeps the time between two
	checks, so a fast shape can't skip a player between frames or ticks.
]]

local FLAT = Vector3.new(1, 0, 1)

export type Hazard = {
	Shape: string,
	From: number,
	To: number,
	Dodge: string?,
	Damage: number,
	Group: string?,
	KnockGroup: string?,
	Knock: boolean?,
	Rehit: number?,
	KnockFrom: (Vector3 | (Vector3) -> Vector3)?,
	Victims: number?,
	ClaimOrder: ((Vector3) -> number)?,
	Center: Vector3 | (number) -> Vector3,
	Radius: number?,
	Direction: Vector3?,
	Length: (number | (number) -> number)?,
	Angle: number?,
	Width: number?,
	StartRadius: number?,
	Speed: number?,
	MaxRadius: number?,
}

local Hazards = {}

-- The hazard's middle at time `t`.
function Hazards.CenterAt(hazard: Hazard, t: number): Vector3
	local center = hazard.Center
	if typeof(center) == "function" then
		return (center :: (number) -> Vector3)(t) * FLAT
	end
	return (center :: Vector3) * FLAT
end

-- The box's length at time `t`.
local function lengthAt(hazard: Hazard, t: number): number
	local length = hazard.Length
	if typeof(length) == "function" then
		return (length :: (number) -> number)(t)
	end
	return length :: number
end

-- Studs from `point` to the segment `a`-`b`, flat.
local function toSegment(point: Vector3, a: Vector3, b: Vector3): number
	local along = (b - a) * FLAT
	local length = along.Magnitude
	if length < 0.01 then
		return ((point - a) * FLAT).Magnitude
	end
	local t = math.clamp(((point - a) * FLAT):Dot(along) / (length * length), 0, 1)
	return ((point - (a + along * t)) * FLAT).Magnitude
end

-- Whether `offset` (flat, from the sector's point) is inside the sector
-- grown by `margin` studs on every side (shrunk, for a negative one).
local function inSector(hazard: Hazard, offset: Vector3, margin: number): boolean
	local distance = offset.Magnitude
	if distance > (hazard.Radius :: number) + margin then
		return false
	end
	local direction = hazard.Direction :: Vector3
	local half = math.rad(hazard.Angle :: number) / 2
	-- Its two edges, as unit vectors.
	local left = CFrame.Angles(0, half, 0):VectorToWorldSpace(direction)
	local right = CFrame.Angles(0, -half, 0):VectorToWorldSpace(direction)
	-- Signed studs inside each edge: positive on the sector's side.
	local insideLeft = -left:Cross(offset).Y
	local insideRight = right:Cross(offset).Y
	if half >= math.pi / 2 then
		-- Wider than a half circle: inside unless outside both edges.
		local inside = math.max(insideLeft, insideRight)
		return inside >= -margin
	end
	-- Behind the point counts only within `margin` of it.
	if offset:Dot(direction) < 0 and distance > math.max(margin, 0) then
		return false
	end
	return insideLeft >= -margin and insideRight >= -margin
end

local function ringRadius(hazard: Hazard, t: number): number
	local start = hazard.StartRadius :: number
	return math.clamp(start + (hazard.Speed :: number) * (t - hazard.From), start, hazard.MaxRadius :: number)
end

-- Whether a player at `position` is hit at some moment between `t0` and
-- `t1` (server time). `margin` grows the shape (negative shrinks it: the
-- server's strict check); `airborne` says the player is off the ground.
function Hazards.Test(hazard: Hazard, position: Vector3, t0: number, t1: number, margin: number, airborne: boolean): boolean
	if t1 < hazard.From or t0 > hazard.To then
		return false
	end
	if hazard.Dodge == "Airborne" and airborne then
		return false
	end
	local a, b = math.max(t0, hazard.From), math.min(t1, hazard.To)
	local point = position * FLAT

	if hazard.Shape == "Circle" then
		local reach = (hazard.Radius :: number) + margin
		return toSegment(point, Hazards.CenterAt(hazard, a), Hazards.CenterAt(hazard, b)) <= reach
	elseif hazard.Shape == "Box" then
		-- A box that moves along its length (a rolling log) covers all it
		-- travelled between the two checks, so it can't step over a player.
		local direction = hazard.Direction :: Vector3
		local from, to = Hazards.CenterAt(hazard, a), Hazards.CenterAt(hazard, b)
		local travelled = math.abs((to - from):Dot(direction))
		local offset = point - (from + to) / 2
		local along = offset:Dot(direction)
		local across = (offset - direction * along).Magnitude
		return math.abs(along) <= lengthAt(hazard, b) / 2 + travelled / 2 + margin and across <= (hazard.Width :: number) / 2 + margin
	elseif hazard.Shape == "Ring" then
		-- From the middle on the first check, so standing inside is no dodge.
		local inner = if t0 <= hazard.From then 0 else ringRadius(hazard, a)
		local outer = ringRadius(hazard, b)
		local distance = (point - Hazards.CenterAt(hazard, b)).Magnitude
		local slack = math.max(margin, 0)
		return distance >= inner - slack and distance <= outer + slack
	elseif hazard.Shape == "Sector" then
		return inSector(hazard, point - Hazards.CenterAt(hazard, b), margin)
	end
	error(`Hazards: unknown shape {tostring(hazard.Shape)}`)
end

-- Where a player at `position` hit by it is thrown away from.
function Hazards.KnockFrom(hazard: Hazard, position: Vector3, t: number): Vector3
	local from = hazard.KnockFrom
	if typeof(from) == "function" then
		return (from :: (Vector3) -> Vector3)(position)
	elseif typeof(from) == "Vector3" then
		return from
	end
	return Hazards.CenterAt(hazard, t)
end

-- A KnockFrom that throws a player forward, along `direction` (a flat unit
-- vector): what a rolling log or a passing ship does.
function Hazards.Forward(direction: Vector3): (Vector3) -> Vector3
	return function(position: Vector3): Vector3
		return position * FLAT - direction * 4
	end
end

-- A KnockFrom that throws a player sideways out of the line from `start`
-- along `direction` (flat unit vector), away from the nearest point on it,
-- or forward along it if they're right on it, never back toward `start`.
function Hazards.Sideways(start: Vector3, direction: Vector3): (Vector3) -> Vector3
	local origin = start * FLAT
	return function(position: Vector3): Vector3
		local flat = position * FLAT
		local nearest = origin + direction * (flat - origin):Dot(direction)
		if (flat - nearest).Magnitude < 1 then
			return flat - direction * 4
		end
		return nearest
	end
end

-- The key a hit is kept under, so Groups share one.
function Hazards.KeyOf(hazard: Hazard, index: number): string
	return hazard.Group or tostring(index)
end

-- The key a throw is kept under: once per KnockGroup, else once per attack.
function Hazards.KnockKeyOf(hazard: Hazard): string
	return hazard.KnockGroup or ""
end

-- Whether a hit from it throws the player (Knock false: it only hurts).
function Hazards.Throws(hazard: Hazard): boolean
	return hazard.Knock ~= false
end

-- Every attack of an enemy whose hazards can still hit, on either side: the
-- one it's in (Attack), ones that kept going after it moved on (Background,
-- like a volcano), and finished ones whose hazards outlast them (Lingering,
-- like a strip that keeps burning). Each table is keyed by StartAt.
function Hazards.AttacksOf(enemy): { any }
	local list = {}
	if enemy.Attack then
		table.insert(list, enemy.Attack)
	end
	for _, attack in enemy.Background or {} do
		table.insert(list, attack)
	end
	for _, attack in enemy.Lingering or {} do
		table.insert(list, attack)
	end
	return list
end

-- The attack of `enemy` that started at `startAt`, wherever it is now.
function Hazards.AttackAt(enemy, startAt: number): any?
	for _, attack in Hazards.AttacksOf(enemy) do
		if attack.StartAt == startAt then
			return attack
		end
	end
	return nil
end

-- Whether it can hit a player again `now`, given when it last did (nil:
-- never).
function Hazards.CanHit(hazard: Hazard, lastHit: number?, now: number): boolean
	if lastHit == nil then
		return true
	end
	return hazard.Rehit ~= nil and now - lastHit >= hazard.Rehit
end

-- Server time the last of a list of hazards stops being dangerous.
function Hazards.LastTo(hazards: { [number]: Hazard }): number
	local last = -math.huge
	for _, hazard in hazards do
		last = math.max(last, hazard.To)
	end
	return last
end

return Hazards
