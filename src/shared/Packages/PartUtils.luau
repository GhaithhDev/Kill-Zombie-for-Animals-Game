local PartUtils = {}

-- Creates an invisible, anchored part that nothing can collide with, query, or
-- touch. Use it as an attachment point / positional marker rather than building
-- the same set of property assignments at every call site.
function PartUtils.createInvisiblePart(): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.Transparency = 1
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Parent = workspace
	return part
end

-- A Tool's Handle: same invisible non-interacting part, but unanchored and
-- never routed through workspace. createInvisiblePart's anchored-in-workspace
-- shape is wrong for a Handle twice over - an anchored Handle welded into a
-- character on equip pins the character in place, and the brief stop at the
-- world origin puts the part somewhere a physics step can see it.
-- Parent is left to the caller so it is set last, after every property.
function PartUtils.createToolHandle(): Part
	local part = Instance.new("Part")
	part.Name = "Handle"
	part.Anchored = false
	part.Massless = true
	part.Transparency = 1
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	return part
end

return PartUtils
