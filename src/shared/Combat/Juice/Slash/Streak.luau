--[[
	Streak

	A camera-facing streak of light between two points: a coloured StreakGlow
	(VFX Studio's wispy energy strands) under a white StreakCore (a bright soft
	band), Effects.Slash templates hung on a Holder. A thrust's spear and the
	streak across a hit enemy are both streaks.
]]

--//Modules
local SlashAssets = require(script.Parent.SlashAssets)

export type Streak = {
	Holder: BasePart,
	Place: (self: Streak, from: Vector3, to: Vector3, glowWidth: number, coreWidth: number, transparency: number) -> (),
}

local Streak = {}
Streak.__index = Streak

-- A new streak, its glow tinted `color`; nil if the templates are missing.
-- Destroy it with its Holder.
function Streak.new(color: Color3): Streak?
	local holder = SlashAssets.Holder(CFrame.new())
	local glow = SlashAssets.Clone("StreakGlow") :: Beam?
	local core = SlashAssets.Clone("StreakCore") :: Beam?
	if not holder or not glow or not core then
		for _, item in { holder, glow, core } do
			if item then
				item:Destroy()
			end
		end
		return nil
	end
	local from = Instance.new("Attachment")
	from.Parent = holder
	local to = Instance.new("Attachment")
	to.Parent = holder
	for _, beam in { glow, core } do
		beam.Attachment0 = from
		beam.Attachment1 = to
		beam.Parent = holder
	end
	glow.Color = ColorSequence.new(color)
	return setmetatable({ Holder = holder, From = from, To = to, Glow = glow, Core = core }, Streak) :: any
end

-- Stretches it from `from` to `to` (world points), with the glow and core
-- that many studs across and `transparency` (0..1). `tip` (default 1) is the
-- share of that width left at `to`, so a spear comes to a point.
function Streak:Place(from: Vector3, to: Vector3, glowWidth: number, coreWidth: number, transparency: number, tip: number?)
	local share = tip or 1
	self.From.WorldPosition = from
	self.To.WorldPosition = to
	self.Glow.Width0, self.Glow.Width1 = glowWidth, glowWidth * share
	self.Core.Width0, self.Core.Width1 = coreWidth, coreWidth * share
	local fade = NumberSequence.new(transparency)
	self.Glow.Transparency = fade
	self.Core.Transparency = fade
end

return Streak
