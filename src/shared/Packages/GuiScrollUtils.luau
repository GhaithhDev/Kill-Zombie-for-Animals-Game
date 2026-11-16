--[[
	GuiScrollUtils

	Scrolling a ScrollingFrame to one of its children, sideways or up and down:
	the weapon shop's strip. Ported from Throw Food for Animals.
]]

local GuiScrollUtils = {}

-- Scrolls `list` so `child` sits at the start of its window - left edge for a
-- sideways list, top for an up-and-down one - as far as the canvas allows.
function GuiScrollUtils.ScrollTo(list: ScrollingFrame, child: GuiObject)
	local offset = child.AbsolutePosition - list.AbsolutePosition + list.CanvasPosition
	local furthest = (list.AbsoluteCanvasSize - list.AbsoluteWindowSize):Max(Vector2.zero)
	list.CanvasPosition = Vector2.new(math.clamp(offset.X, 0, furthest.X), math.clamp(offset.Y, 0, furthest.Y))
end

return GuiScrollUtils
