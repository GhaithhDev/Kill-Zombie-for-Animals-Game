--[[
	WeaponShopConfig

	The weapon ladder's presentation (WeaponService, WeaponShopController,
	WeaponPadsController, WeaponRevealController). Prices and the ladder's
	order are WeaponsConfig's (Price, Order).
]]

local WeaponShopConfig = {}

-- Toasts.
WeaponShopConfig.TEXT = {
	NOT_ENOUGH = "Not enough Cash!",
}

-- Main.Frames.WeaponShop: every weapon as a card in a sideways-scrolling list
-- (WeaponShopController), built from Throw Food for Animals' Food Shop.
WeaponShopConfig.CARD = {
	-- The card's pill. {dps} is the weapon's damage per second on one target.
	POWER_TEXT = "{dps} DPS",
	-- The raised button: the price while not owned ({price} filled in), then
	-- EQUIP; hidden on the one in hand, where the "Equipped" label shows.
	PRICE_TEXT = "${price}",
	EQUIP_TEXT = "EQUIP",
	BUYING_TEXT = "...",
	-- The weapon in each card's ViewportFrame: turned so its barrel (the
	-- Handle's +Y) lies across the view, spinning while the shop is open.
	MODEL_ROTATION = CFrame.Angles(0, 0, math.pi / 2),
	SPIN_SPEED = 60, -- degrees per second
	-- Gap between cards and at the strip's ends, as a share of the strip's
	-- visible width.
	CARD_GAP = 0.017,
	STRIP_EDGE = 0.011,
}

-- Main.RecommendedWeapon: as a fight starts in the area the player stands in,
-- the weapon that stage is balanced for (AreasConfig, RecommendedWeapon)
-- pops in under the fight's HUD, then fades (RecommendedWeaponController).
-- {weapon} is its name. The line under it says where the player stands.
WeaponShopConfig.RECOMMEND = {
	TITLE = "{weapon} recommended",
	-- The weapon in hand is at least as strong (as far up WeaponsConfig.Order).
	READY_TEXT = "You're ready!",
	-- It's owned but something weaker is in hand.
	OWNED_TEXT = "Equip it at the weapon pads",
	-- It isn't owned.
	BUY_TEXT = "Buy it at the weapon shop",
	READY_COLOR = Color3.fromRGB(120, 255, 140),
	WARN_COLOR = Color3.fromRGB(255, 170, 70),
	-- Pops in from POP_FROM of its size over POP_TIME, stays HOLD_TIME, fades
	-- over FADE_TIME (seconds).
	POP_FROM = 0.5,
	POP_TIME = 0.35,
	HOLD_TIME = 3,
	FADE_TIME = 0.4,
	-- Played as it pops in, only when the player isn't ready.
	WARN_SOUND = "Alert",
}

-- The weapon pads (Workspace.Functional.WeaponPads, a part per weapon named by
-- its id): the weapon floats and spins above its pad, with a sign and a prompt.
WeaponShopConfig.PADS = {
	FLOAT_HEIGHT = 3.5,
	BOB_HEIGHT = 0.4,
	BOB_SPEED = 2,
	SPIN_SPEED = 70,
	-- The weapon's size on the pad: its longest side, in studs.
	DISPLAY_SIZE = 6,
	-- How the weapon floats over its pad while it spins: "Horizontal" lies it
	-- across (barrel sideways, top up); "Vertical" stands it up, barrel to the sky.
	ORIENTATION = "Vertical",
	PROMPT_DISTANCE = 10,
	PROMPT_HOLD = 0.3,
	PURCHASE_ACTION = "Purchase",
	EQUIP_ACTION = "Equip",
	-- Sign lines under the weapon's name, by state. {price} is filled in.
	SIGN = {
		Equipped = "EQUIPPED",
		Owned = "OWNED",
		ForSale = "${price}",
	},
	SIGN_COLORS = {
		Equipped = Color3.fromRGB(120, 255, 140),
		Owned = Color3.fromRGB(255, 255, 255),
		ForSale = Color3.fromRGB(255, 220, 80),
	},
	EQUIP_SOUND = "Click",
}

-- The cutscene after a purchase (WeaponRevealController), in four acts:
--   1. Charge: the world dims (ColorCorrection), the weapon appears in front
--      of the player as a dark silhouette, energy gets sucked into it, and it
--      spins faster and faster to a quickening, rising beat while the camera
--      creeps in and shakes harder.
--   2. Reveal: a white screen flash (Main.ClearFlash) and a boom; the weapon
--      bursts into its glowing colours with a shockwave ring, rotating light
--      rays and a beam behind it.
--   3. Showcase: the weapon spins in the middle of the screen, Main.
--      WeaponReveal ("NEW WEAPON!" and its name) slams in at the top, and
--      after CONTINUE_DELAY Main.WeaponRevealContinue asks for any input at
--      the bottom. It waits for it.
--   4. Finale: the weapon streaks into the player's hand, where the real one
--      appears, with a ring bursting at their feet and confetti.
-- The camera looks along world -Z throughout and doesn't turn; the weapon
-- shows on the player's +Z side, so the player stands behind it.
WeaponShopConfig.REVEAL = {
	-- Camera: this far from the weapon along +Z and this much higher, looking
	-- along -Z at the weapon; eased in and out over these times. It comes in
	-- short of a wall in the way.
	CAMERA_DISTANCE = 9,
	CAMERA_HEIGHT = 0.5,
	CAMERA_IN_TIME = 0.3,
	CAMERA_OUT_TIME = 0.35,
	CAMERA_WALL_GAP = 1,
	-- Where the weapon shows: this far from the player along +Z and this high,
	-- at DISPLAY_SIZE studs long.
	WEAPON_DISTANCE = 5,
	WEAPON_HEIGHT = 2.5,
	DISPLAY_SIZE = 4.5,

	-- 1. Charge.
	CHARGE_TIME = 1,
	-- The world while charging (a ColorCorrectionEffect in Lighting).
	DIM_BRIGHTNESS = -0.25,
	DIM_SATURATION = -0.7,
	DIM_TIME = 0.4,
	SILHOUETTE_COLOR = Color3.fromRGB(10, 10, 20),
	-- Spin speed (degrees per second) from the start of the charge to its end.
	CHARGE_SPIN_START = 90,
	CHARGE_SPIN_END = 1800,
	-- Energy pulled in from a sphere this big, this many particles a second.
	CHARGE_RADIUS = 7,
	CHARGE_PARTICLE_RATE = 60,
	CHARGE_COLOR = Color3.fromRGB(255, 220, 110),
	-- Beats: from BEAT_START to BEAT_END seconds apart, each a little higher.
	BEAT_SOUND = "ShakeTrophy",
	BEAT_START = 0.18,
	BEAT_END = 0.05,
	BEAT_PITCH_RISE = 0.8,
	CHARGE_SHAKE = 0.15,
	-- The camera creeps this many studs in over the charge.
	CHARGE_PUSH = 4,
	-- At the top of the charge the weapon freezes mid-spin in silence this
	-- long, then the boom lands.
	PEAK_HOLD = 0.12,

	-- 2. Reveal.
	-- The hit: the camera kicks back KICK_PUSH studs (negative is back) over
	-- KICK_TIME and recovers over KICK_RECOVER; the weapon punches up to
	-- POP_SCALE of its size and snaps back over POP_TIME.
	KICK_PUSH = -3,
	KICK_TIME = 0.06,
	KICK_RECOVER = 0.35,
	POP_SCALE = 1.45,
	POP_TIME = 0.3,
	FLASH_TRANSPARENCY = 0,
	FLASH_FADE = 0.6,
	REVEAL_SOUND = "Explosion",
	REVEAL_STING = "Levelup",
	REVEAL_SHAKE = 0.95,
	-- The world flashes this bright, then settles back.
	FLASH_BRIGHTNESS = 0.35,
	GLOW_COLOR = Color3.fromRGB(255, 220, 80),
	-- Light, so the weapon itself stays easy to see.
	GLOW_TRANSPARENCY = 0.8,
	BURST_COLOR = Color3.fromRGB(255, 230, 120),
	BURST_PARTICLES = 60,
	-- A flat ring that sweeps out from the weapon and fades.
	SHOCKWAVE_SIZE = 26,
	SHOCKWAVE_TIME = 0.5,
	-- Rays fanning out behind the weapon, turning slowly.
	RAY_COUNT = 10,
	RAY_LENGTH = 14,
	RAY_WIDTH = 0.6,
	RAY_SPIN_SPEED = 25,
	RAY_TRANSPARENCY = 0.8,
	RAY_COLOR = Color3.fromRGB(255, 235, 150),
	BEAM_HEIGHT = 40,
	BEAM_WIDTH = 2.5,
	BEAM_TRANSPARENCY = 0.4,
	FADE_TIME = 0.5,

	-- 3. Showcase.
	SHOW_SPIN_SPEED = 90,
	BANNER_TITLE = "NEW WEAPON!",
	BANNER_SLAM_SCALE = 2.6,
	BANNER_SLAM_TIME = 0.3,
	BANNER_FADE_TIME = 0.35,
	BANNER_SHAKE = 0.25,
	-- Seconds after the reveal before input continues (so the click that
	-- bought it can't skip it), when the prompt appears.
	CONTINUE_DELAY = 0.8,
	CONTINUE_TEXT = "Press anything to continue",
	CONTINUE_TEXT_TOUCH = "Tap anywhere to continue",
	-- The prompt fades in over this long, then pulses this many times a
	-- second, growing up to CONTINUE_PULSE_SIZE (a share of its size).
	CONTINUE_FADE_TIME = 0.3,
	CONTINUE_PULSE_SPEED = 1.2,
	CONTINUE_PULSE_SIZE = 0.06,
	-- Played on the press that continues (an SFX name).
	CONTINUE_SOUND = "Click",

	-- 4. Finale.
	FLY_TIME = 0.22,
	TRAIL_LIFETIME = 0.25,
	LAND_SOUND = "Sparkle",
	LAND_SHAKE = 0.5,
	LAND_PARTICLES = 24,
	LAND_RING_SIZE = 14,
	-- The player flashes this colour as the weapon lands.
	LAND_FLASH_COLOR = Color3.fromRGB(255, 255, 255),
	LAND_FLASH_TIME = 0.25,
	CONFETTI = true,
}


return WeaponShopConfig
