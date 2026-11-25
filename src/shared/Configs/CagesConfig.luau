--[[
	CagesConfig

	The reward for clearing an area: cages drop in the middle of the area for
	every party member inside at the clear, each with an animal standing in it,
	and the player opens one of them (CageService, CagesController). Every cage
	is the Assets.Cage model, scaled to fit its animal.
]]

local AnimalsConfig = require(script.Parent.AnimalsConfig)

local CagesConfig = {}

-- Cages dropped per player per clear.
CagesConfig.CAGE_COUNT = 3

-- A cage is scaled so its bounding box is this many times its animal's on
-- the animal's tightest axis, and never smaller than MIN_SCALE of the asset.
CagesConfig.FIT_MARGIN = 1.3
CagesConfig.MIN_SCALE = 0.75

-- The animal's name / rarity / income label in its cage (CagesController's
-- placeLabel): it sits this many studs above the animal's head, or this far
-- above the cage's roof when it wouldn't fit under it, so it's never cut by
-- the roof.
CagesConfig.LABEL = {
	GAP = 0.3,
	-- The label's size (the StatsGui billboard, in studs) times this, by the
	-- animal's size (AnimalsConfig.SIZES), so a Huge animal's label grows with
	-- it. Missing sizes use 1.
	SIZE_SCALES = { Small = 1, Normal = 1, Big = 1.25, Huge = 1.5 },
}

-- Where they land: side by side across the middle of the area, facing the
-- player, with this many studs between them.
CagesConfig.SPACING = 4

-- Studs the row of CAGE_COUNT cages may span: the narrowest stage box (80
-- wide) less 3 studs at each wall. Three Huge cages of any animal must fit,
-- so an animal too big for it is shrunk with its NormalScale (AnimalsConfig);
-- in Studio, CagesController warns about any that don't fit.
CagesConfig.ROW_MAX_WIDTH = 74

-- How many times its asset's scale a cage is drawn at, for an animal whose
-- bounding box is `animalSize` and a cage asset whose box is `cageSize`
-- (FIT_MARGIN, MIN_SCALE).
function CagesConfig.CageScaleFor(animalSize: Vector3, cageSize: Vector3): number
	local fit = math.max(animalSize.X / cageSize.X, animalSize.Y / cageSize.Y, animalSize.Z / cageSize.Z)
	return math.max(CagesConfig.MIN_SCALE, fit * CagesConfig.FIT_MARGIN)
end

-- The width of a row of CAGE_COUNT cages each `cageWidth` across.
function CagesConfig.RowWidth(cageWidth: number): number
	return cageWidth * CagesConfig.CAGE_COUNT + CagesConfig.SPACING * (CagesConfig.CAGE_COUNT - 1)
end

-- The drop. The camera looks up at the sky above the cages, they fall in one
-- after another (bouncing on landing) while the camera follows them down,
-- then it eases back to the player. The player can't move until it's over.
CagesConfig.CUTSCENE = {
	-- Seconds after the drop arrives before it starts, so the clear's slow
	-- motion and banner (EncounterConfig.JUICE.CLEAR) play first.
	START_DELAY = 1.6,
	-- Camera position: on the player's side of the cages, at least
	-- CAMERA_MIN_DISTANCE from their middle and CAMERA_UP above the ground,
	-- wherever in the area the player is. Big cages push it further back: it
	-- stays CAMERA_CLEARANCE studs in front of the nearest cage, and far enough
	-- that the whole row and the tallest cage fit in view with FRAME_MARGIN to
	-- spare (1.25 fills 80% of the view). It rises as it backs off, keeping the
	-- same angle, and stops CAMERA_WALL_GAP studs short of a wall in the way.
	CAMERA_MIN_DISTANCE = 30,
	CAMERA_UP = 12,
	CAMERA_CLEARANCE = 6,
	FRAME_MARGIN = 1.25,
	CAMERA_WALL_GAP = 1,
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
	LAND_SOUND = "Cage/Land",
	LAND_SHAKE = 0.45,
	DUST_COLOR = Color3.fromRGB(196, 178, 140),
	DUST_PARTICLES = 18,

	-- Skipping: Main.CageSkip shows SKIP_DELAY seconds into the drop (0: as it
	-- starts, the user's call); a press lands every cage at once and the
	-- camera eases back over SKIP_RETURN_TIME. SKIP_SOUND plays on the press.
	SKIP_DELAY = 0,
	SKIP_SOUND = "Click",
	SKIP_TEXT = "Press anything to skip",
	SKIP_TEXT_TOUCH = "Tap anywhere to skip",
	SKIP_FADE_TIME = 0.2,
	SKIP_PULSE_SPEED = 1.2,
	SKIP_PULSE_SIZE = 0.06,
	SKIP_RETURN_TIME = 0.35,

	-- With the cutscene turned off in Settings (CageCutscene): no camera and no
	-- movement lock; the cages fall onto their spots from QUICK_DROP_HEIGHT studs, QUICK_DROP_TIME
	-- each, QUICK_DROP_STAGGER apart.
	QUICK_DROP_HEIGHT = 14,
	QUICK_DROP_TIME = 0.45,
	QUICK_DROP_STAGGER = 0.12,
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
	-- The picked cage's lock coming undone, as its prompt is pressed.
	PICK_SOUND = "Cage/Unlock",
	-- The picked cage pops up to POP_SCALE times its size over POP_TIME, holds
	-- there for POP_HOLD, then bursts.
	POP_SCALE = 1.2,
	POP_TIME = 0.25,
	POP_HOLD = 0.15,
	-- Its parts fly out on arcs and land around it, then fade. Distances and
	-- height grow with the cage's size.
	-- The burst plays both: the pop, and the bars breaking apart.
	EXPLODE_SOUND = "Cage/Burst",
	BREAK_SOUND = "Cage/Break",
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
	-- A shimmer while it spins, a whoosh as it flies, a ding as it arrives.
	SPIN_SOUND = "Cage/Shimmer",
	FLIGHT_SOUND = "Cage/Fly",
	ARRIVE_SOUND = "Cage/Arrive",
	-- Seconds the flight usually takes, start to pickup. Only the server's grant
	-- timing reads it (GetOpenTime); the flight itself homes like the kill orbs.
	FLIGHT_TIME = 0.9,
	-- Where it flies to, from the player's root.
	FLIGHT_TARGET_OFFSET = Vector3.new(0, 2, 0),
	-- The flight, the kill orbs' homing (Combat/Juice/Homing) at the animal's
	-- scale: it pops up and away from the player, hangs, then homes in faster
	-- and faster, following them if they move, shrinking as it closes in.
	FLIGHT = {
		-- The pop: studs per second up, and back away from the player.
		POP_UP_SPEED = 26,
		POP_BACK_SPEED = 6,
		-- Per second the pop slows by (drag) and studs/s² it sags (gravity).
		DRAG = 4,
		GRAVITY = 30,
		-- Seconds of pop before it starts homing.
		HANG_TIME = 0.3,
		-- Homing speed in studs per second, gaining HOME_ACCELERATION per second;
		-- TURN is how quickly it bends toward the player (per second).
		HOME_SPEED = 20,
		HOME_ACCELERATION = 140,
		TURN = 9,
		-- Picked up this close to the target, in studs.
		PICKUP_RADIUS = 2,
		-- Seconds before it gives up (the player died or left).
		MAX_LIFETIME = 4,
		-- Its scale at pickup, as a share of its size in the cage.
		SHRINK_TO = 0.15,
		-- How fast it spins in flight, in degrees per second.
		SPIN_SPEED = 720,
		-- Particles bursting where it's picked up.
		PICKUP_PARTICLES = 20,
	},
	-- Toast when it arrives. {animal} is its name with its size.
	GOT_TEXT = "You got a {animal}!",
	GOT_KIND = "success",
}

-- Before the picked cage pops, it builds up to the reveal for longer the rarer
-- its animal: it glows the rarity's Color (brighter as it builds) and shakes
-- harder and harder (Jitter, studs) to a quickening beat, each beat shaking
-- the camera (Shake) and playing BEAT_SOUND a little higher. Push moves the
-- camera in (studs) through it; Beam raises a pillar of light from the cage.
-- At the burst it plays Sound on top of OPEN.EXPLODE_SOUND and shakes
-- BurstShake. Sounds are names or "Folder/Name" paths under SoundService.SFX.
-- The animal then glows the rarity's Color as it spins. A rarity with no
-- BuildUp opens at once.
CagesConfig.REVEAL = {
	GLOW_TRANSPARENCY = 0.25,
	BEAT_SOUND = "Cage/Rattle",
	-- Seconds between beats at the start and at the end of the build-up.
	BEAT_START_INTERVAL = 0.32,
	BEAT_END_INTERVAL = 0.07,
	-- The last beat plays this much faster than the first.
	BEAT_PITCH_RISE = 0.6,
	BEAT_PARTICLES = 6,
	BEAM_HEIGHT = 70,
	BEAM_WIDTH = 3,
	BEAM_TRANSPARENCY = 0.35,
	BEAM_FADE_TIME = 0.8,
	-- After the build-up, the camera eases back over this long.
	PUSH_OUT_TIME = 0.8,
	-- Rarities missing here open like Common.
	Rarities = {
		Common = { Color = Color3.fromRGB(255, 255, 255), BuildUp = 0, BurstShake = 0 },
		UnCommon = { Color = Color3.fromRGB(47, 255, 0), BuildUp = 0.45, Jitter = 0.12, Shake = 0.04, BurstShake = 0.1 },
		Rare = { Color = Color3.fromRGB(0, 251, 255), BuildUp = 0.75, Jitter = 0.2, Shake = 0.06, BurstShake = 0.2 },
		Epic = {
			Color = Color3.fromRGB(219, 16, 255),
			BuildUp = 1.05,
			Jitter = 0.3,
			Shake = 0.09,
			Push = 3,
			BurstShake = 0.3,
			Sound = "Sparkle",
		},
		Legendary = {
			Color = Color3.fromRGB(255, 200, 0),
			BuildUp = 1.4,
			Jitter = 0.4,
			Shake = 0.12,
			Push = 4,
			Beam = true,
			BurstShake = 0.45,
			Sound = "Levelup",
		},
		Mythic = {
			Color = Color3.fromRGB(255, 85, 255),
			BuildUp = 1.7,
			Jitter = 0.45,
			Shake = 0.14,
			Push = 5,
			Beam = true,
			BurstShake = 0.55,
			Sound = "Secret/Eternal Spawning",
		},
		Secret = {
			Color = Color3.fromRGB(255, 255, 255),
			BuildUp = 2,
			Jitter = 0.5,
			Shake = 0.16,
			Push = 6,
			Beam = true,
			BurstShake = 0.65,
			Sound = "Secret/Eternal Spawning",
		},
		Cosmic = {
			Color = Color3.fromRGB(170, 85, 255),
			BuildUp = 2,
			Jitter = 0.5,
			Shake = 0.16,
			Push = 6,
			Beam = true,
			BurstShake = 0.65,
			Sound = "Secret/Eternal Spawning",
		},
		Eternal = {
			Color = Color3.fromRGB(255, 0, 221),
			BuildUp = 2.4,
			Jitter = 0.55,
			Shake = 0.18,
			Push = 7,
			Beam = true,
			BurstShake = 0.8,
			Sound = "Secret/Eternal Spawning",
		},
	},
}

export type Reveal = {
	Color: Color3,
	BuildUp: number,
	Jitter: number?,
	Shake: number?,
	Push: number?,
	Beam: boolean?,
	BurstShake: number,
	Sound: string?,
}

-- How the cage holding this animal builds up to its reveal.
function CagesConfig.GetReveal(animalName: string): Reveal
	local rarities = CagesConfig.REVEAL.Rarities
	local rarity = AnimalsConfig.GetRarity(animalName)
	return (rarity and rarities[rarity]) or rarities.Common
end

-- Seconds from opening a cage to its animal reaching the player: the build-up,
-- the pop, then the spin and flight (the burst plays alongside the spin). The
-- server grants the animal after this long, so it lands in the backpack as it
-- arrives.
function CagesConfig.GetOpenTime(animalName: string): number
	local open = CagesConfig.OPEN
	return CagesConfig.GetReveal(animalName).BuildUp + open.POP_TIME + open.POP_HOLD + open.SPIN_TIME + open.FLIGHT_TIME
end

-- Toast for cages the player didn't finish opening (a new clear came first,
-- or they left): they get the one they picked, or a random one if they never
-- picked.
-- "Open the rest": the cages the player didn't pick (CageService,
-- CagesController). After a pick, instead of shrinking away, the other cages
-- lock: a pulsing gold glow, a padlock over each and the RestCagesOffer
-- billboard (what's inside, a countdown bar), and their prompt sells them all at once (the developer product
-- MonetizationConfig.DevProducts.OpenRestCages) for OFFER_TIME seconds. Bought,
-- the padlocks snap and they open one after another (STAGGER apart), each
-- with its own reveal (BuildUp times BUILD_UP_SCALE) and flight. Not bought,
-- they shrink away as before. It's bought each time: there's no pass. No
-- offer on the guided first run's cage step.
CagesConfig.REST = {
	OFFER_TIME = 12,
	-- Seconds the client waits for the server's word (offer, pass or
	-- nothing) after a pick before letting the other cages go.
	ANSWER_TIMEOUT = 2,
	STAGGER = 0.7,
	BUILD_UP_SCALE = 0.5,
	-- The locked look: a gold glow (Tint, this transparency) that pulses.
	LOCK_COLOR = Color3.fromRGB(255, 196, 40),
	LOCK_GLOW = 0.55,
	LOCK_PULSE = 0.2,
	LOCK_PULSE_SPEED = 3,
	LOCK_SOUND = "Cage/Rattle",
	UNLOCK_SOUND = "Cage/Unlock",
	-- The prompt on each locked cage.
	PROMPT_ACTION = "Open the rest",
	PROMPT_OBJECT = "Get every animal!",
	-- The billboard over the locked cages (Assets.BillBoards.RestCagesOffer,
	-- Studio: a copy of the NewItemPopup's look, Holder{UIScale,
	-- Header.Main{Icon, Title}, Body{Subtitle, Animals, Timer.Fill}}).
	BILLBOARD = "RestCagesOffer",
	TITLE = "OPEN THE REST?",
	SUBTITLE = "Get these too:",
	ANIMALS = "{animals}",
	-- Server: whoever owns these cages is told the answer within this long of
	-- the offer ending, and a receipt landing that late still pays.
	BUY_GRACE = 3,
	BOUGHT_TEXT = "The other cages are yours!",
	PENDING_TEXT = "Your last purchase is still on its way.",
	EXPIRED_TEXT = "Those cages are gone.",
	UNAVAILABLE_TEXT = "That isn't for sale right now.",
	-- A rest paid for after its cages were already gone (or granted) pays
	-- this many animals rolled from the player's best biome instead.
	FALLBACK_COUNT = 2,
	FALLBACK_TEXT = "Your cages had a {animal}!",
}

-- When the server grants the i-th of the rest (1-based), counted from the
-- moment they start opening: its stagger, its shorter build-up and the rest
-- of the reveal and flight.
function CagesConfig.GetRestOpenTime(animalName: string, order: number): number
	local open = CagesConfig.OPEN
	local rest = CagesConfig.REST
	return rest.STAGGER * (order - 1)
		+ CagesConfig.GetReveal(animalName).BuildUp * rest.BUILD_UP_SCALE
		+ open.POP_TIME + open.POP_HOLD + open.SPIN_TIME + open.FLIGHT_TIME
end


return CagesConfig
