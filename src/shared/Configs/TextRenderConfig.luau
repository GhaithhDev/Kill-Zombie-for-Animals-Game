--!strict
--[[
	TextRenderConfig

	Keeps text from flickering on phones. Every letter Roblox draws is a small
	image made at the exact pixel size it's shown at, and all of them share one
	texture (the font atlas), which is smaller on phones. Too many different
	sizes at once and it overflows: letters are thrown away and redrawn every
	frame, which is the flicker. So text sizes are kept to a short list:

	- BILLBOARD (BillboardTextScaler): a BillboardGui sized in studs grows and
	  shrinks with the camera's distance, so its auto-scaled text came out at a
	  new pixel size nearly every frame. It's resized in pixels instead, in steps
	  of STEP_RATIO, so it still grows as you walk up to it.
	- SNAP (TextSizeSnapper): a ScreenGui label with TextScaled gets a fixed
	  TextSize, the biggest of SIZES that fits, as TextScaled would have fitted it.

	Either can be turned off for one object with its opt-out attribute.
]]

local TextRenderConfig = {}

TextRenderConfig.BILLBOARD = {
	ENABLED = true,
	-- Each step is this many times the size of the one before. Smaller is
	-- smoother but makes more sizes; 1.1 jumps 10% at a time.
	STEP_RATIO = 1.1,
	-- How far (in steps) the distance must move past a step's middle before the
	-- size changes, so standing on a boundary doesn't flip between two sizes.
	HYSTERESIS = 0.2,
	-- The most pixels a stud may take up, so a sign the camera is right up
	-- against doesn't draw enormous letters.
	MAX_PIXELS_PER_STUD = 50,
	-- The tallest its letters may be drawn, in pixels: walking right up to a
	-- sign, it stops growing once they reach this. Big letters fill the font
	-- atlas fastest (a letter twice as tall takes four times the room).
	MAX_TEXT_PIXELS = 40,
	-- On the BillboardGui: true keeps it sized in studs, as authored.
	OPT_OUT_ATTRIBUTE = "KeepStudSize",
}

TextRenderConfig.SNAP = {
	ENABLED = true,
	-- The only sizes a snapped label may have (TextScaled's own range is 1-100).
	SIZES = { 6, 8, 10, 12, 14, 16, 18, 20, 22, 24, 28, 32, 36, 40, 44, 48, 54, 60, 68, 76, 86, 100 },
	-- Labels re-measured per frame at most, so a big panel opening spreads its
	-- work over a few frames (until a label is measured it stays TextScaled).
	PER_FRAME = 40,
	-- Set on each label it manages (so a copy of one is managed too).
	MANAGED_ATTRIBUTE = "TextSnap",
	-- On a label: true leaves it TextScaled.
	OPT_OUT_ATTRIBUTE = "KeepTextScaled",
}

return TextRenderConfig
