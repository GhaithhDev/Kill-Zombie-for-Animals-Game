--[[
	GuiScrollUtils

	Scrolling a ScrollingFrame to one of its children, sideways or up and down:
	the weapon shop's strip. Ported from Throw Food for Animals.

	Also keeps a scrolling list's spacing scaled to its window: inside a
	ScrollingFrame a UIListLayout's scale Padding is a share of the canvas, so
	with AutomaticCanvasSize the gaps grow with the list and the canvas never
	catches up, cutting off the last rows (the stage warp's list).
]]

local GuiScrollUtils = {}

-- Scrolls `list` so `child` sits at the start of its window - left edge for a
-- sideways list, top for an up-and-down one - as far as the canvas allows.
function GuiScrollUtils.ScrollTo(list: ScrollingFrame, child: GuiObject)
	local offset = child.AbsolutePosition - list.AbsolutePosition + list.CanvasPosition
	local furthest = (list.AbsoluteCanvasSize - list.AbsoluteWindowSize):Max(Vector2.zero)
	list.CanvasPosition = Vector2.new(math.clamp(offset.X, 0, furthest.X), math.clamp(offset.Y, 0, furthest.Y))
end

-- Turns `layout`'s Padding, authored as a scale in Studio, into the same share
-- of `list`'s window height (or width, for a sideways list) in pixels, and
-- keeps it so as the window resizes. Returns the connection.
function GuiScrollUtils.PadByWindow(list: ScrollingFrame, layout: UIListLayout): RBXScriptConnection
	local share = layout.Padding.Scale
	local sideways = layout.FillDirection == Enum.FillDirection.Horizontal
	local function fit()
		local window = list.AbsoluteWindowSize
		layout.Padding = UDim.new(0, share * (if sideways then window.X else window.Y))
	end
	fit()
	return list:GetPropertyChangedSignal("AbsoluteWindowSize"):Connect(fit)
end

return GuiScrollUtils
