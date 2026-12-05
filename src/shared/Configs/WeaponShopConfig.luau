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
	-- Each card's background (Content.UIGradient, bottom to top) by the
	-- weapon's Rarity (WeaponsConfig). Its DPS pill takes the bottom colour
	-- darkened by PILL_DARKEN. A rarity missing here keeps the template's blue.
	PILL_DARKEN = 0.35,
	RARITIES = {
		Common = { Color3.fromRGB(110, 118, 130), Color3.fromRGB(150, 158, 170), Color3.fromRGB(215, 220, 228) },
		UnCommon = { Color3.fromRGB(35, 160, 35), Color3.fromRGB(75, 210, 55), Color3.fromRGB(170, 255, 140) },
		Rare = { Color3.fromRGB(0, 170, 255), Color3.fromRGB(10, 198, 255), Color3.fromRGB(85, 255, 255) },
		Epic = { Color3.fromRGB(115, 30, 205), Color3.fromRGB(165, 70, 255), Color3.fromRGB(220, 160, 255) },
		Legendary = { Color3.fromRGB(225, 120, 0), Color3.fromRGB(255, 185, 20), Color3.fromRGB(255, 240, 120) },
		Mythic = { Color3.fromRGB(190, 15, 40), Color3.fromRGB(255, 55, 70), Color3.fromRGB(255, 160, 150) },
		Cosmic = { Color3.fromRGB(55, 20, 165), Color3.fromRGB(185, 55, 255), Color3.fromRGB(255, 140, 230) },
		Secret = { Color3.fromRGB(20, 20, 30), Color3.fromRGB(65, 55, 90), Color3.fromRGB(255, 215, 110) },
	},
}

-- The weapon pads (Workspace.Functional.WeaponPads, a part per weapon named by
-- its id): the weapon floats and spins above its pad, with a sign and a prompt.
WeaponShopConfig.PADS = {
	FLOAT_HEIGHT = 3.5,
	BOB_HEIGHT = 0.4,
	BOB_SPEED = 2,
	SPIN_SPEED = 70,
	-- Pads further than this from the camera stop spinning (their models are
	-- moved every frame, so a whole row of them costs even when out of sight).
	DRAW_DISTANCE = 200,
	-- The weapon's size on the pad: its longest side, in studs. A weapon's
	-- PadScale (WeaponsConfig) multiplies it for that weapon alone.
	DISPLAY_SIZE = 4.2,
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
--   2. Reveal: a screen flash (WeaponReveal.Flash) and a boom; the weapon
--      bursts into its glowing colours with a shockwave ring, rotating light
--      rays and a beam behind it, over a dark backdrop.
--   3. Showcase: the weapon sways in the middle of the screen,
--      WeaponReveal.Banner ("NEW WEAPON!" and its name) slams in at the top, and
--      after CONTINUE_DELAY WeaponReveal.Continue asks for any input at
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
	WEAPON_HEIGHT = 5.5,
	DISPLAY_SIZE = 5.4,
	-- A weapon bought at its pad (WeaponPadsController) is revealed at this part
	-- under Workspace.Functional instead (Studio: invisible, in the middle of
	-- the hub, at a standing player's root height, with the pads behind the
	-- camera), away from the floating weapons round the pads. The finale's
	-- weapon then streaks from there to the player over HUB_FLY_TIME while the
	-- camera flies back. Missing or not streamed in: the reveal plays at the player.
	HUB_SPOT = "WeaponRevealSpot",
	HUB_FLY_TIME = 0.6,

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
	CHARGE_PUSH = 1.6,
	-- At the top of the charge the weapon freezes mid-spin in silence this
	-- long, then the boom lands.
	PEAK_HOLD = 0.12,

	-- 2. Reveal.
	-- The hit: the camera kicks back KICK_PUSH studs (negative is back) over
	-- KICK_TIME and recovers over KICK_RECOVER; the weapon punches up to
	-- POP_SCALE of its size and snaps back over POP_TIME.
	KICK_PUSH = -1.2,
	KICK_TIME = 0.06,
	KICK_RECOVER = 0.35,
	POP_SCALE = 1.45,
	POP_TIME = 0.3,
	FLASH_TRANSPARENCY = 0.72,
	FLASH_FADE = 0.22,
	REVEAL_SOUND = "Explosion",
	REVEAL_STING = "Levelup",
	REVEAL_SHAKE = 0.4,
	-- The world flashes this bright, then settles back.
	FLASH_BRIGHTNESS = 0.05,
	GLOW_COLOR = Color3.fromRGB(255, 220, 80),
	-- Light, so the weapon itself stays easy to see.
	GLOW_TRANSPARENCY = 0.8,
	BURST_COLOR = Color3.fromRGB(255, 230, 120),
	BURST_PARTICLES = 60,
	-- A ring of light that swells out from the weapon and fades (a second,
	-- white one follows, LOOK.SECOND_RING_DELAY later, at 60%).
	SHOCKWAVE_SIZE = 10,
	SHOCKWAVE_TIME = 0.5,
	-- The sunburst behind the weapon turns this many degrees a second (each
	-- layer times its LOOK.SUNBURST Spin); twinkles take this colour.
	RAY_SPIN_SPEED = 25,
	RAY_COLOR = Color3.fromRGB(255, 235, 150),
	FADE_TIME = 0.5,
	-- The world while the weapon is on show (after the flash).
	SHOW_BRIGHTNESS = 0,
	SHOW_SATURATION = -0.06,

	-- 3. Showcase. The weapon sways SHOW_SWAY degrees either side of facing
	-- the camera (the sway's cycle advancing SHOW_SWAY_SPEED degrees a
	-- second), leaned SHOW_TILT degrees.
	SHOW_SWAY = 22,
	SHOW_SWAY_SPEED = 38,
	SHOW_TILT = 17,
	BANNER_TITLE = "NEW WEAPON!",
	BANNER_SLAM_SCALE = 0.84,
	BANNER_SLAM_TIME = 0.3,
	BANNER_FADE_TIME = 0.35,
	BANNER_SHAKE = 0.25,
	-- The banner sits at least this far (a share of the screen) below the
	-- top black bar.
	BANNER_BAR_GAP = 0.035,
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

	-- The screen during the reveal: the HUD is held hidden and black bars
	-- slide in; these core UIs and the backpack (Satchel's ScreenGui) go too.
	HIDDEN_CORE_GUI = {
		Enum.CoreGuiType.PlayerList,
		Enum.CoreGuiType.Chat,
		Enum.CoreGuiType.EmotesMenu,
		Enum.CoreGuiType.Health,
	},
	BACKPACK_GUI = "BackpackGui",

	-- The look: camera-facing images (BillboardGuis, studs across) and
	-- particles on VFX textures already in Shared.Assets.Effects.
	LOOK = {
		-- How bright the glowing images draw (BillboardGui.Brightness).
		BRIGHTNESS = 1,
		GLOW_IMAGE = "rbxasset://textures/particles/flare_main.dds",
		RING_IMAGE = "rbxassetid://12402878232",
		SPARK_TEXTURE = "rbxassetid://8030734851",
		TWINKLE_TEXTURE = "rbxassetid://114082716877453",
		CHARGE_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds",
		-- Charge streaks are stretched along their flight (ParticleEmitter.Squash).
		CHARGE_STRETCH = -1.5,
		-- The core glow swells to this size through the charge, then flares
		-- out to FLARE_SCALE times that as it bursts.
		CHARGE_GLOW_SIZE = 6,
		FLARE_SCALE = 1.45,
		SECOND_RING_DELAY = 0.12,
		LIGHT_RANGE = 16,
		LIGHT_BRIGHTNESS = 1,
		TWINKLE_RATE = 14,
		-- The sunburst sits this far behind the weapon, grows in over
		-- SUNBURST_GROW_TIME (Back easing), fades in over SUNBURST_FADE_IN and
		-- breathes by this share. Its layers, back to front: Size in studs,
		-- Spin (times RAY_SPIN_SPEED, negative turns the other way), Offset
		-- toward the camera, and Transparency once shown. A Glow is an Image;
		-- Rays are Count bars through the middle (2 rays each), Width a share
		-- of the layer, every other one ShortShare as long.
		-- The showcase's backdrop: a billboard BACKDROP_SIZE studs (wide, tall)
		-- BACKDROP_BEHIND studs behind the weapon, a gradient from BACKDROP_TOP
		-- to BACKDROP_BOTTOM, fading in to BACKDROP_TRANSPARENCY with the dim
		-- and out over FLY_TIME as the weapon flies home.
		BACKDROP_BEHIND = 3.5,
		BACKDROP_SIZE = Vector2.new(180, 110),
		BACKDROP_TOP = Color3.fromRGB(37, 44, 72),
		BACKDROP_BOTTOM = Color3.fromRGB(14, 11, 28),
		BACKDROP_TRANSPARENCY = 0.1,
		SUNBURST_BEHIND = 2,
		SUNBURST_GROW_TIME = 0.45,
		SUNBURST_FADE_IN = 0.3,
		SUNBURST_BREATHE = 0.04,
		SUNBURST = {
			{ Kind = "Glow", Image = "rbxasset://textures/particles/flare_main.dds", Size = 10, Spin = 0, Offset = -0.3, Transparency = 0.68, Color = Color3.fromRGB(255, 170, 40) },
			{ Kind = "Rays", Count = 9, Width = 0.028, ShortShare = 0.65, Size = 11, Spin = 0.55, Offset = -0.2, Transparency = 0.78, Color = Color3.fromRGB(255, 185, 50) },
			{ Kind = "Rays", Count = 7, Width = 0.018, ShortShare = 0.7, Size = 8, Spin = -0.7, Offset = -0.1, Transparency = 0.7, Color = Color3.fromRGB(255, 235, 150) },
			{ Kind = "Glow", Image = "rbxasset://textures/particles/flare_main.dds", Size = 5, Spin = 0, Offset = 0, Transparency = 0.63, Color = Color3.fromRGB(255, 240, 190) },
		},

	},

	-- Studio only: replays the reveal of the weapon in hand (CombatDevController).
	DEV_KEY = Enum.KeyCode.V,
}


return WeaponShopConfig
