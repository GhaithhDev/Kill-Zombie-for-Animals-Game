--[[
	Lean

	Poses an enemy that acts an attack out with its whole body (Lunge, Lob,
	Cone): pushed forward and tipped over its feet rather than its middle.
	Kinds return it from Draw.
]]

local Lean = {}

-- Pushed `shove` studs forward and tipped `lean` degrees forward (negative is
-- back).
function Lean.Pose(enemy, shove: number, lean: number): CFrame
	return CFrame.new(0, -enemy.HipHeight, -shove)
		* CFrame.Angles(-math.rad(lean), 0, 0)
		* CFrame.new(0, enemy.HipHeight, 0)
end

return Lean
