--[[
	CritConfig

	Critical hits: every hit a player lands has a chance to crit and deal
	DAMAGE_MULTIPLIER times its damage. Everyone starts at BASE_CHANCE; each
	step of LADDER is its own one-time purchase (MonetizationConfig.GamePasses
	.Crit[PassId]) that raises the chance, bought in order from HUD.PlusCritical.

	Read by Combat/Crit (the roll), CritService (who has which chance, the
	purchase order, the anti-cheat budget), Juice/Components/CritJuice and
	JuiceDirector's crit damage number (the look), and CritButtonController
	(the HUD button).
]]

local CritConfig = {}

-- Chance (0-1) every player crits with before buying anything.
CritConfig.BASE_CHANCE = 0.15

-- Hits that always crit in a new player's first fight (the tutorial's first
-- step, TutorialConfig GuaranteedCrits), so their first kill lands big and
-- loud. Counted per target an attack hits; they don't spend the crit budget.
CritConfig.FIRST_FIGHT_CRITS = 5

-- A crit deals this many times the hit's damage (after a blast's falloff or a
-- chain's jumps), rounded to a whole number.
CritConfig.DAMAGE_MULTIPLIER = 2

-- The MonetizationConfig.GamePasses category the ladder's passes live in.
CritConfig.PASS_CATEGORY = "Crit"

-- The upgrade ladder, in buying order. Each step's PassId names its pass in
-- MonetizationConfig.GamePasses.Crit; Chance (0-1) is the crit chance it gives.
-- A step only counts once every step before it is owned too, so the chance is
-- the last step of the unbroken run from the first (buying out of order, say
-- straight from a prompt, adds nothing until the gap is filled).
CritConfig.LADDER = {
	{ PassId = "Crit25", Chance = 0.25 },
	{ PassId = "Crit30", Chance = 0.30 },
	{ PassId = "Crit35", Chance = 0.35 },
	{ PassId = "Crit40", Chance = 0.40 },
	{ PassId = "Crit45", Chance = 0.45 },
	{ PassId = "Crit50", Chance = 0.50 },
	{ PassId = "Crit55", Chance = 0.55 },
	{ PassId = "Crit60", Chance = 0.60 },
	{ PassId = "Crit65", Chance = 0.65 },
	{ PassId = "Crit70", Chance = 0.70 },
	{ PassId = "Crit75", Chance = 0.75 },
	{ PassId = "Crit80", Chance = 0.80 },
	{ PassId = "Crit85", Chance = 0.85 },
	{ PassId = "Crit90", Chance = 0.90 },
	{ PassId = "Crit95", Chance = 0.95 },
	{ PassId = "Crit100", Chance = 1.00 },
}

-- Player attributes the server sets and the client reads.
CritConfig.ATTRIBUTES = {
	-- The player's crit chance (0-1).
	CHANCE = "CritChance",
	-- How many ladder steps count (0 = none bought, #LADDER = maxed).
	STEP = "CritStep",
	-- The seed the crit roll mixes with each shot's Seq, so the client can show
	-- a crit the moment it hits and the server reaches the same answer.
	SEED = "CritSeed",
	-- Hits left that crit whatever the roll (CritService.Guarantee).
	GUARANTEED = "CritGuaranteed",
}

-- The server's check that a client isn't skipping shot Seqs to land only
-- crits (the roll is known to the client, and Seqs may skip). Every roll adds
-- the player's chance times SLACK to a budget and every crit spends 1; a crit
-- the budget can't pay for is refused (dealt as a normal hit). An honest
-- player's budget only grows, so a refusal is very rare. A cheater gets at
-- most SLACK times their chance overall (every hit once SLACK x chance
-- reaches 1, from the 70% step), and can bank up to CAP crits to spend on
-- the hits they pick (a boss hit, a special): a small gain, bounded.
CritConfig.BUDGET = {
	-- Each roll adds chance x this to the budget (1 = exactly the chance).
	SLACK = 1.5,
	-- Most crits the budget can hold, and what it starts at. With SLACK 1.5,
	-- 10 refuses about 1 honest crit in 3,500 at a 15% chance (6 refused 1 in
	-- 170), measured over 500,000 simulated rolls.
	CAP = 10,
}

------------------------------------------------------------------------
-- The look (client)
------------------------------------------------------------------------

CritConfig.JUICE = {
	-- Colour the struck enemy flashes on a crit (instead of the white hit flash).
	FLASH_COLOR = Color3.fromRGB(255, 70, 30),
	-- Seconds that flash takes to fade.
	FLASH_DURATION = 0.28,
	-- Sparks burst from the hit point, in this colour.
	BURST_COLOR = Color3.fromRGB(255, 190, 40),
	-- How many sparks.
	BURST_COUNT = 22,
	-- Seconds of hit-stop on your own crit (the swing and enemies freeze).
	HIT_STOP = 0.07,
	-- Camera shake added on your own crit (trauma, 0-1).
	SHAKE = 0.28,
	-- Vibration on your own crit (phones and gamepads).
	HAPTIC = Enum.HapticEffectType.GameplayCollision,
	-- The crit sting, on top of the weapon's own hit sound: each layer plays at
	-- once. `Sound` is a SoundService.SFX path, or a list of them (one plays at
	-- random), `Speed` its playback speed (pitch). From the licensed Pro Sound
	-- Effects library (SFX.Crit, Studio): a sizzling, metallic, boomy "Tonal
	-- Impact" (two takes, about 0.8 s) and a sharp anvil ding over it, the
	-- bright "ting" that says crit. Loudness is each Sound's Volume in Studio.
	SOUNDS = {
		{ Sound = { "Crit/CritImpact1", "Crit/CritImpact2" }, Speed = 1 },
		{ Sound = "Crit/CritDing", Speed = 1.1 },
	},
	-- Random pitch spread on each layer (0.05 = up to 5% up or down).
	PITCH_VARIATION = 0.05,
	-- Seconds between two of your crit stings and shakes, so a shotgun blast
	-- or a Tesla chain that crits five enemies sells it once.
	GAP = 0.12,
	-- Seconds between two crit hit-stops. Longer than GAP: a fast gun that
	-- crits nearly every shot would otherwise be frozen so often that the
	-- fight's clock (EncounterContext, which catches up at 1.6x) falls behind
	-- the server's and hazards hit before their telegraphs finish.
	HIT_STOP_GAP = 0.5,
}

-- The crit damage number (JuiceDirector.DamageNumber with a crit): a clone of
-- ReplicatedStorage.Shared.Assets.BillBoards.CritDamageNumber (Studio), whose
-- `Number` label shows the total and `Tag` reads "CRIT!". Crits on one enemy
-- merge into one number, apart from its normal hits.
CritConfig.NUMBER = {
	-- The template's name under Shared.Assets.BillBoards.
	TEMPLATE = "CritDamageNumber",
	-- Seconds a crit number keeps merging further crits before it fades.
	MERGE_WINDOW = 0.7,
	-- Seconds it takes to float up and fade.
	FADE_TIME = 0.5,
	-- Studs it floats up while fading.
	FADE_RISE = 2.5,
	-- UIScale it pops from on each crit (it settles to 1), and on a kill.
	POP_SCALE = 2.3,
	KILL_POP_SCALE = 2.7,
	-- Seconds of the pop (Back Out).
	POP_TIME = 0.24,
	-- Degrees the number tilts as it pops, swinging back to 0 (alternating sides).
	POP_TILT = 14,
	-- Studs of random sideways offset where a new number appears.
	JITTER = 1.5,
	-- Studs above the hit point.
	HEIGHT = 2,
}

------------------------------------------------------------------------
-- The HUD button (HUD.PlusCritical)
------------------------------------------------------------------------

CritConfig.HUD = {
	-- The button's label: the chance the next step gives. {next} (and
	-- {current}, the chance now) are whole percents.
	LABEL = "{next}% Critical",
	-- The label once the ladder is maxed.
	MAX_LABEL = "{current}% MAX",
	-- The price line under it. {price} is the next step's Robux price.
	PRICE = "Only {price}",
	-- The price line while the price is still loading or unknown.
	PRICE_LOADING = "...",
	-- Seconds before looking a failed price up again (once).
	PRICE_RETRY_DELAY = 5,
	-- UIScale the label pops from when an upgrade this client asked for lands.
	UPGRADE_POP_SCALE = 1.25,
	-- Seconds of that pop (Back Out).
	UPGRADE_POP_TIME = 0.35,
	-- Sound played when an upgrade lands (SoundService.SFX path).
	UPGRADE_SOUND = "Cage/Shimmer",
}

-- The chance at `step` ladder steps owned (0 = none).
function CritConfig.ChanceAt(step: number): number
	local entry = CritConfig.LADDER[step]
	return if entry then entry.Chance else CritConfig.BASE_CHANCE
end

return CritConfig
