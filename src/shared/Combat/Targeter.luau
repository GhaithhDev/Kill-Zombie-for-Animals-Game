--[[
	Targeter

	Picks what auto-attack swings at: the nearest candidate in range. The
	current target is kept until it dies or leaves range, so the character
	doesn't flick between two enemies standing at about the same distance.

	Distance is measured to a candidate's edge when it has a Radius (a big
	boss), otherwise to its position.
]]

local Targeter = {}

local function gapTo(origin: Vector3, candidate): number
	local distance = ((origin - candidate:GetPosition()) * Vector3.new(1, 0, 1)).Magnitude
	return distance - (candidate.Radius or 0)
end

-- Candidates are the active context's targets: anything with Alive, a
-- GetPosition method and optionally a Radius.
function Targeter.Pick(origin: Vector3, range: number, candidates: { any }, current: any?): any?
	if current and current.Alive and table.find(candidates, current) then
		if gapTo(origin, current) <= range then
			return current
		end
	end

	local best, bestGap = nil, range
	for _, candidate in candidates do
		if not candidate.Alive then
			continue
		end
		local gap = gapTo(origin, candidate)
		if gap <= bestGap then
			best, bestGap = candidate, gap
		end
	end
	return best
end

return Targeter
