--[[
	CagesConfig

	The reward for clearing an area: cages drop in the middle of the area for
	every party member inside at the clear, each with an animal standing in it,
	and the player opens one of them (CageService, CagesController). Every cage
	is the Assets.Cage model, scaled to fit its animal.
]]

local CagesConfig = {}

-- Cages dropped per player per clear.
CagesConfig.CAGE_COUNT = 3

-- A cage is scaled so its bounding box is this many times its animal's on
-- the animal's tightest axis, and never smaller than MIN_SCALE of the asset.
CagesConfig.FIT_MARGIN = 1.3
CagesConfig.MIN_SCALE = 0.75

-- Where they land: side by side across the middle of the area, facing the
-- player, with this many studs between them.
CagesConfig.SPACING = 4

-- The drop. The camera looks up at the sky above the cages, they fall in one
-- after another (bouncing on landing) while the camera follows them down,
-- then it eases back to the player. The player can't move until it's over.
CagesConfig.CUTSCENE = {
	-- Camera position: this far from the middle cage toward the player, and
	-- this high above the ground, wherever in the area the player is.
	CAMERA_DISTANCE = 30,
	CAMERA_UP = 12,
	LOOK_UP_TIME = 0.7,
	DROP_HEIGHT = 70,
	-- Seconds a cage takes to fall, and between one cage starting and the next.
	DROP_TIME = 1.1,
	DROP_STAGGER = 0.4,
	-- How quickly the camera's aim follows the falling cages (per second).
	FOLLOW_SPEED = 8,
	HOLD_TIME = 0.6,
	RETURN_TIME = 0.7,
	-- On each landing.
	LAND_SOUND = "GroundSmash",
	LAND_SHAKE = 0.45,
	DUST_COLOR = Color3.fromRGB(196, 178, 140),
	DUST_PARTICLES = 18,
}

-- Opening one. The cage's OpenPrompt (authored on Assets.Cage) uses
-- PROMPT_TEXT; its range is the cage's half-width plus PROMPT_RANGE.
CagesConfig.OPEN = {
	PROMPT_TEXT = "Open",
	PROMPT_RANGE = 8,
	-- The cages not picked shrink away.
	VANISH_TIME = 0.35,
	VANISH_COLOR = Color3.fromRGB(255, 255, 255),
	VANISH_PARTICLES = 12,
	VANISH_SOUND = "PopupClose",
	-- The picked cage pops up to POP_SCALE times its size over POP_TIME, holds
	-- there for POP_HOLD, then bursts.
	POP_SCALE = 1.2,
	POP_TIME = 0.25,
	POP_HOLD = 0.15,
	-- Its parts fly out on arcs and land around it, then fade. Distances and
	-- height grow with the cage's size.
	EXPLODE_SOUND = "EggExplosion",
	EXPLODE_SHAKE = 0.5,
	EXPLODE_MIN_DISTANCE = 4,
	EXPLODE_MAX_DISTANCE = 16,
	EXPLODE_PEAK_HEIGHT = 8,
	EXPLODE_TIME = 0.8,
	EXPLODE_FADE_TIME = 0.6,
	TRAIL_LIFETIME = 0.35,
	-- The animal glows, spins in place, then flies into the player.
	HIGHLIGHT_FILL_TRANSPARENCY = 0.5,
	SPIN_TIME = 2.4,
	SPIN_SPEED = 220, -- degrees per second
	FLIGHT_TIME = 0.6,
	FLIGHT_PEAK_HEIGHT = 5,
	-- Where it flies to, from the player's root.
	FLIGHT_TARGET_OFFSET = Vector3.new(0, 2, 0),
	-- Toast when it arrives. {animal} is its name with its size.
	GOT_TEXT = "You got a {animal}!",
	GOT_KIND = "success",
}

-- Seconds from opening a cage to its animal reaching the player: the pop, then
-- the spin and flight (the burst plays alongside the spin). The server grants
-- the animal after this long, so it lands in the backpack as it arrives.
function CagesConfig.GetOpenTime(): number
	local open = CagesConfig.OPEN
	return open.POP_TIME + open.POP_HOLD + open.SPIN_TIME + open.FLIGHT_TIME
end

-- Toast for cages the player didn't finish opening (a new clear came first,
-- or they left): they get the one they picked, or a random one if they never
-- picked.
CagesConfig.AUTO_OPENED_TEXT = "Your cage had a {animal}!"
CagesConfig.AUTO_OPENED_KIND = "info"

return CagesConfig
