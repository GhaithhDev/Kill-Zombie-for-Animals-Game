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
	  KnockFrom    Where a hit player is thrown away from (a Vector3 or a
	               function of their position); default the shape's middle.

	  Circle   Center (a Vector3, or a function of time for one that moves,
	           like a charging boss or the enemy itself) and Radius.
	  Box      Center, Direction (flat, its length's way), Length, Width.
	  Ring     Center, StartRadius, Speed (studs a second from From), MaxRadius:
	           a shockwave rolling out. It hits as its middle line crosses
	           you; Width is only how it's drawn.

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
	Rehit: number?,
	KnockFrom: (Vector3 | (Vector3) -> Vector3)?,
	Center: Vector3 | (number) -> Vector3,
	Radius: number?,
	Direction: Vector3?,
	Length: number?,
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
		local offset = point - Hazards.CenterAt(hazard, b)
		local direction = hazard.Direction :: Vector3
		local along = offset:Dot(direction)
		local across = (offset - direction * along).Magnitude
		return math.abs(along) <= (hazard.Length :: number) / 2 + margin and across <= (hazard.Width :: number) / 2 + margin
	elseif hazard.Shape == "Ring" then
		-- From the middle on the first check, so standing inside is no dodge.
		local inner = if t0 <= hazard.From then 0 else ringRadius(hazard, a)
		local outer = ringRadius(hazard, b)
		local distance = (point - Hazards.CenterAt(hazard, b)).Magnitude
		local slack = math.max(margin, 0)
		return distance >= inner - slack and distance <= outer + slack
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

-- The key a hit is kept under, so Groups share one.
function Hazards.KeyOf(hazard: Hazard, index: number): string
	return hazard.Group or tostring(index)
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
