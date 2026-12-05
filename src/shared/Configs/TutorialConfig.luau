--[[
	TutorialConfig

	The guided first run (TutorialService, Tutorial/TutorialController). A new
	player is walked through Steps in order: clear the first stage, open a cage,
	place the animal at home, buy the next weapon, then beat the biome's boss.
	The opening cutscene plays before it (CutsceneConfig.FinishesTutorial is off,
	so the last step is what sets TutorialCompleted).

	Every step has a Kind, which says what finishes it and how the player is
	guided to it. A kind is a server module in server/Tutorial/Kinds (what
	completes it, whether it is already done) and a client module in
	client/Tutorial/Kinds (the banner's hint and what the arrow, beam and
	spotlight point at). Adding a step of an existing kind is one entry here.

	Text: the banner's line. Hints: a second line by input device ("Keyboard",
	"Touch", "Gamepad"), or "Any" for every device; a kind may pick among
	several (Stage's InAreaHints, and its "AutoShoot" line for a keyboard player
	with auto-shoot on). Label: the text by the arrow.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CritConfig = require(ReplicatedStorage.Shared.Configs.CritConfig)

local TutorialConfig = {}

export type Hints = { Keyboard: string?, Touch: string?, Gamepad: string?, AutoShoot: string?, Any: string? }

export type Step = {
	Id: string, -- saved in the profile's TutorialSteps, so never rename one that has shipped
	Kind: "Stage" | "Cage" | "Place" | "Buy",
	Text: string,
	Hints: Hints?,
	Label: string?,
	-- Stage: the stage whose clear (on the player's run) finishes it.
	Stage: string?,
	-- Stage: where the arrow and beam point when the player isn't fighting:
	-- "Entrance" (default, the middle of the stage box's front side) or
	-- "Center" (the middle of the box, for a player who starts right outside it).
	PointAt: ("Entrance" | "Center")?,
	-- Stage: which stage the arrow leads to. "Next" (default): the first stage
	-- of the step's biome, up to its Stage, not cleared on this run, and only
	-- while not fighting. "Goal": the step's Stage itself, from anywhere,
	-- fighting on the way included (the boss step points at Green Fields III).
	LeadTo: ("Next" | "Goal")?,
	-- Stage: while the player is home in the hub (the AtHome Player attribute),
	-- this button (a path under PlayerGui) is spotlit instead of the arrow,
	-- with HomeHints under the banner.
	HomeButton: { string }?,
	HomeHints: Hints?,
	-- Any step: HUD pieces (paths under PlayerGui) it shows although
	-- TutorialConfig.HUD.HIDE hides them for the rest of the tutorial.
	ShowHUD: { { string } }?,
	-- Any step: while this is the player's current step, every character they
	-- spawn is moved to this part under Workspace.Functional (Studio: an
	-- invisible anchored part, its front face pointing the way to face). The
	-- first step uses it so a new player starts at the first fight, not the hub.
	SpawnAt: string?,
	-- Any step: as it starts, the player's next this-many hits crit whatever
	-- the roll (CritService.Guarantee), so the first fight's first kill lands.
	GuaranteedCrits: number?,
	-- Stage: shown instead of Hints while the player fights in the step's Stage.
	-- Place: shown at the base.
	InAreaHints: Hints?,
	-- Cage: luck for the cages this step drops. SkipRarities never roll (unless
	-- the stage has nothing else), and Size is every cage's size.
	Luck: { SkipRarities: { string }?, Size: string? }?,
	-- Buy: the weapon to buy. The server tops the player's Cash up to its price
	-- once, when the step starts (a toast says so: GrantText, a Notify kind
	-- GrantKind).
	Weapon: string?,
	GrantText: string?,
	GrantKind: string?,
	-- Cage: with no cage waiting (the player missed the drop), the arrow leads
	-- to the next stage of this one's biome not cleared on the run, up to it.
	CageStage: string?,
	-- Place / Buy: labels for the arrow's two targets.
	PadLabel: string?,
	-- Buy: the Main.Frames popup the step happens in. Once the step is done, its
	-- close button is spotlit while it stays open.
	Frame: string?,
}

TutorialConfig.Steps = {
	{
		Id = "Fight",
		Kind = "Stage",
		Stage = "GreenFields_1",
		Text = "Walk into Green Fields and defeat the zombies!",
		Label = "Fight here",
		PointAt = "Center",
		SpawnAt = "TutorialSpawn",
		GuaranteedCrits = CritConfig.FIRST_FIGHT_CRITS,
		InAreaHints = {
			Keyboard = "Click to attack! (or press T for Auto Shoot)",
			AutoShoot = "Your weapon attacks on its own!",
			Touch = "Your weapon attacks on its own!",
			Gamepad = "Your weapon attacks on its own!",
		},
	},
	{
		Id = "Rescue",
		Kind = "Cage",
		Text = "Open a cage to rescue an animal!",
		Hints = { Keyboard = "Walk up to a cage and press E", Touch = "Walk up to a cage and tap Open", Gamepad = "Walk up to a cage and press X" },
		Label = "Open me!",
		CageStage = "GreenFields_3",
		Luck = { SkipRarities = { "Common" }, Size = "Big" },
	},
	{
		Id = "PlaceAnimal",
		Kind = "Place",
		Text = "Take your animal home and place it in your base!",
		Hints = { Any = "It earns you Cash every second" },
		Label = "Your base",
		PadLabel = "Go Home",
		InAreaHints = {
			Keyboard = "Click inside your base to place it",
			Touch = "Tap inside your base to place it",
			Gamepad = "Press R2 to place it",
		},
	},
	{
		Id = "BuyWeapon",
		Kind = "Buy",
		Weapon = "Katana",
		Frame = "WeaponShop",
		Text = "Buy the Katana in the weapon shop!",
		Hints = { Any = "Better weapons beat tougher zombies" },
		GrantText = "Here's ${cash} for your first new weapon!",
		GrantKind = "success",
	},
	{
		Id = "Boss",
		Kind = "Stage",
		Stage = "GreenFields_3",
		Text = "Beat the Undead Scarecrow at the end of Green Fields!",
		Hints = { Any = "Clear every stage to reach it" },
		Label = "Boss here",
		PointAt = "Center",
		LeadTo = "Goal",
		HomeButton = { "HUD", "BattleBar", "Battle" },
		HomeHints = { Any = "Press Battle to head out!" },
		ShowHUD = { { "HUD", "BattleBar", "Battle" } },
		InAreaHints = { Any = "Dodge its attacks: get out of the red!" },
	},
} :: { Step }

-- Toast when the last step is done.
TutorialConfig.COMPLETE_TEXT = "Tutorial complete! Keep going: more areas await!"
TutorialConfig.COMPLETE_KIND = "success"
-- Sound when a step is done (a name or "Folder/Name" under SoundService.SFX).
TutorialConfig.STEP_SOUND = "Sparkle"

-- The banner (StarterGui.Tutorial.Banner, Studio: a CanvasGroup with a UIScale,
-- Title and Subtitle, in its own ScreenGui above the button spotlight). It pops
-- in from POP_FROM of its size over POP_TIME seconds whenever its text changes,
-- and fades over FADE_TIME when it goes.
TutorialConfig.BANNER = {
	-- UIScale it pops in from, seconds it pops in over, seconds it fades out over.
	POP_FROM = 0.6,
	POP_TIME = 0.3,
	FADE_TIME = 0.25,
	-- The step badge's counter ({index} of {count} steps).
	STEP_TEXT = "STEP {index}/{count}",
	-- The icon beside the title, by the step's Kind (a kind may pick its own:
	-- Buy shows the weapon's shop artwork).
	KIND_ICONS = {
		Stage = "rbxassetid://139602566020433",
		Cage = "rbxassetid://97165827243638",
		Place = "rbxassetid://88326368645311",
		Buy = "rbxassetid://81426247564096",
	},
	-- The title's place (scale of the banner): higher with a hint under it,
	-- centred and taller alone.
	TITLE_WITH_HINT = { Position = UDim2.fromScale(0.16, 0.35), Size = UDim2.fromScale(0.8, 0.32) },
	TITLE_ALONE = { Position = UDim2.fromScale(0.16, 0.4), Size = UDim2.fromScale(0.8, 0.4) },
	-- It steps aside (the arrow stays) while any popup in Main.Frames is open,
	-- and, outside a fight (in one it sits on the right, clear of them), while
	-- any of these shows (paths under PlayerGui; for a folder, any
	-- visible child): the walk-in area banners, the recommended weapon and the
	-- clear banner, which sit where it does.
	-- While the player fights, the banner slides to the right side of the
	-- screen and shrinks out of the fight's way, and slides back as the
	-- fight ends. AnchorPoint and Position are the banner's (scale of the
	-- screen; AnchorPoint 1 puts its right edge on Position), Scale its
	-- UIScale. The usual place is the one authored in Studio.
	FIGHT_LAYOUT = {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(0.985, 0.3),
		Scale = 0.62,
	},
	-- Seconds the banner takes to move between the two places.
	MOVE_TIME = 0.4,
	YIELD_TO = {
		{ "Main", "ClearedBanner" },
	},
}

-- The HUD during the tutorial: everything listed here is hidden (HUDGate,
-- hold "Tutorial") until the last step is done, so a new player only sees the
-- cash, the weapon shop icon, the special attack button and the fight's own
-- bar. A step's ShowHUD brings pieces back for that step. Paths are under
-- PlayerGui; list the piece itself, not a parent whose visibility some other
-- script sets (HUD.BattleBar shows only at home, so its buttons are listed).
TutorialConfig.HUD = {
	HIDE = {
		{ "HUD", "ActiveEvents" },
		{ "HUD", "AutoShoot" },
		{ "HUD", "BattleBar", "Battle" },
		{ "HUD", "BattleBar", "BattleBiomes" },
		{ "HUD", "DailyRewards" },
		{ "HUD", "FriendBoost" },
		{ "HUD", "LeftIcons", "Index" },
		{ "HUD", "LeftIcons", "Pets" },
		{ "HUD", "LeftIcons", "Playtime" },
		{ "HUD", "LeftIcons", "Spin" },
		{ "HUD", "LeftIcons", "Store" },
		{ "HUD", "PartyBar" },
		{ "HUD", "PlusCritical" },
		{ "HUD", "RideButton" },
		{ "HUD", "Settings" },
		{ "HUD", "StarterPack" },
		{ "HUD", "Stats", "BossTokens" },
		{ "HUD", "TopCenter", "Invite" },
		{ "HUD", "TopCenter", "OfflineMoney" },
		{ "HUD", "TopCenter", "WorldBossTimer" },
		{ "HideGui", "HideGUI" },
	},
}

-- The arrow (ObjectiveIndicator), the trail of chevrons from the character to
-- the target (Shared.Assets.Tutorial.GuideChevron) and the button spotlight
-- (UIHighlight).
TutorialConfig.POINTER = {
	-- Seconds between re-picking what each step points at (targets stream in,
	-- cages land, the player moves between the hub and the areas).
	REFRESH_INTERVAL = 0.25,
	-- Dim the screen round the arrow while walking somewhere (never in a fight).
	FOCUS = false,
	-- Colour of the arrow and its box.
	COLOR = Color3.fromRGB(255, 220, 90),
	-- Studs above the floor where an area's entrance is pointed at.
	ENTRANCE_HEIGHT = 3,
	-- The trail of chevrons from the player to the target (TutorialPointer):
	-- COUNT copies of Shared.Assets.Tutorial.GuideChevron, SPACING studs
	-- apart, sliding toward the target at SPEED studs a second, along a line
	-- DROP studs below the character's root. The first sits START studs out;
	-- they stop END_GAP studs short of the target. Each is SIZE studs across,
	-- growing in and shrinking out over its first and last FADE studs.
	TRAIL = {
		COUNT = 12,
		SPACING = 4.5,
		SPEED = 2.8,
		DROP = 0.7,
		START = 2.2,
		END_GAP = 0.6,
		SIZE = 2.2,
		FADE = 1.3,
	},
}

-- Where a step's SpawnAt moves the player's character to.
TutorialConfig.SPAWN = {
	-- Studs above the spawn part's top the character's pivot lands at.
	LIFT = 3,
	-- Seconds the root stays anchored after the move, so the character can't
	-- fall through ground the client hasn't drawn yet.
	ANCHOR_TIME = 1,
}

-- Place step: how the player is led home and helped to place the animal.
TutorialConfig.PLACE = {
	-- The arrow leads to the Go Home pad instead of the base while the nearest
	-- pad is closer than the base by this share of the base's distance (a pad
	-- at the far end of a stage, the base back in the hub).
	PAD_PREFERENCE = 0.6,
	-- Within this many studs (flat) of the base's edge, the animal Tool in the
	-- backpack is taken out for them, ready to place.
	EQUIP_DISTANCE = 6,
}

-- Funnel step names (Creator Hub > Analytics > Funnels > Onboarding). Step 1 is
-- reaching the tutorial, step 2 the end of the opening cutscene, then one per
-- Steps entry (its Id).
TutorialConfig.FUNNEL = {
	STARTED = "TutorialStarted",
	CUTSCENE = "CutsceneFinished",
}

local KINDS = { Stage = true, Cage = true, Place = true, Buy = true }
local seen = {}
for index, step in TutorialConfig.Steps do
	assert(type(step.Id) == "string" and not seen[step.Id], `TutorialConfig: step {index} needs a unique Id`)
	assert(KINDS[step.Kind], `TutorialConfig: step {step.Id} has unknown Kind {tostring(step.Kind)}`)
	assert(type(step.Text) == "string", `TutorialConfig: step {step.Id} needs Text`)
	assert(step.Kind ~= "Stage" or type(step.Stage) == "string", `TutorialConfig: Stage step {step.Id} needs Stage`)
	assert(step.Kind ~= "Buy" or type(step.Weapon) == "string", `TutorialConfig: Buy step {step.Id} needs Weapon`)
	assert(step.PointAt == nil or step.PointAt == "Entrance" or step.PointAt == "Center", `TutorialConfig: step {step.Id} has unknown PointAt`)
	assert(step.LeadTo == nil or step.LeadTo == "Next" or step.LeadTo == "Goal", `TutorialConfig: step {step.Id} has unknown LeadTo`)
	seen[step.Id] = true
end

function TutorialConfig.Get(id: string): Step?
	for _, step in TutorialConfig.Steps do
		if step.Id == id then
			return step
		end
	end
	return nil
end

-- The step's hint for a device, from `hints` (a step's Hints or InAreaHints).
function TutorialConfig.HintFor(hints: Hints?, device: string): string?
	if not hints then
		return nil
	end
	return (hints :: any)[device] or hints.Any
end

return TutorialConfig
