--[[
	Targeter

	Picks what auto-attack swings at: the nearest candidate in range. The
	current target is kept until it dies or leaves range, so the character
	doesn't flick between two enemies standing at about the same distance.
]]

local Targeter = {}

local function flatDistance(a: Vector3, b: Vector3): number
	return ((a - b) * Vector3.new(1, 0, 1)).Magnitude
end

-- Candidates are the active context's targets: anything with Alive and a
-- GetPosition method.
function Targeter.Pick(origin: Vector3, range: number, candidates: { any }, current: any?): any?
	if current and current.Alive and table.find(candidates, current) then
		if flatDistance(origin, current:GetPosition()) <= range then
			return current
		end
	end

	local best, bestDistance = nil, range
	for _, candidate in candidates do
		if not candidate.Alive then
			continue
		end
		local distance = flatDistance(origin, candidate:GetPosition())
		if distance <= bestDistance then
			best, bestDistance = candidate, distance
		end
	end
	return best
end

return Targeter
