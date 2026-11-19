-- The fuse station: three of the same animal at the same size become one of
-- the next size up (FuseService, FuseController, FuseRevealController).
local FuseConfig = {}

-- How many animals one fuse takes.
FuseConfig.PETS_REQUIRED = 3

-- Name shared by the Main.Frames panel and the Workspace.Functional.OpenFrames
-- zone that opens it.
FuseConfig.STATION_NAME = "Fuse"

-- Studs of server-side slack past the station zone's own extent, so a remote
-- fired from across the map is refused but one fired while stepping off the
-- pad isn't.
FuseConfig.STATION_SLACK = 15

-- Seconds the server waits between one player's fuses (a fuse plays a reveal
-- this long anyway).
FuseConfig.COOLDOWN = 1

-- Texts on the panel and the server's toasts. {missing}, {name} are filled in.
FuseConfig.TEXT = {
	HINT_EMPTY = "Pick 3 of the same pet, same size",
	HINT_MORE = "Pick {missing} more {name}",
	HINT_READY = "Ready to fuse!",
	HINT_MAX = "Huge is the biggest size!",
	SELECTED_EMPTY = "Fusing: -",
	SELECTED = "Fusing: 3x {name}",
	RESULT_EMPTY = "Result: -",
	RESULT = "Result: {name}",
	MAX_TAG = "MAX",
	GONE = "Those pets aren't in your backpack anymore!",
	NOT_SAME = "All 3 pets must be the same animal and size!",
	MAX_SIZE = "Huge pets can't get any bigger!",
	TOO_FAR = "Get closer to the fuse station!",
	FUSING = "Fusing...",
	REVEAL = "{name}!",
}

-- Reveal phases, played locally by FuseRevealController once the server has
-- answered, in seconds.
FuseConfig.REVEAL_GATHER_TIME = 0.5 -- the animals pop in around the stage
FuseConfig.REVEAL_ORBIT_TIME = 2 -- they spiral into the middle
FuseConfig.REVEAL_ROLL_TIME = 1.5 -- the new animal spins while the size label flickers
FuseConfig.REVEAL_HOLD_TIME = 1.5 -- its name on show
FuseConfig.REVEAL_FLY_TIME = 0.6 -- it arcs into the player
FuseConfig.REVEAL_DURATION = FuseConfig.REVEAL_GATHER_TIME
	+ FuseConfig.REVEAL_ORBIT_TIME
	+ FuseConfig.REVEAL_ROLL_TIME
	+ FuseConfig.REVEAL_HOLD_TIME
	+ FuseConfig.REVEAL_FLY_TIME

-- Seconds past the reveal's length before the server hands over the Tool, so
-- it lands in the backpack just after the animal reaches the player rather
-- than a network trip before.
FuseConfig.REVEAL_GRANT_LAG = 0.25

-- Seconds between the size label's flickers while the new animal spins.
FuseConfig.REVEAL_ROLL_TICK = 0.08
-- Seconds the camera takes to move onto the stage.
FuseConfig.REVEAL_CAMERA_TWEEN_TIME = 0.5

-- The stage sits this many studs above the station's floor, out in front of
-- the machine towards the player; the camera backs off from it, looking at
-- the machine.
FuseConfig.REVEAL_STAGE_HEIGHT = 5
-- Studs from the station's centre. Has to clear the machine plus the orbit radius.
FuseConfig.REVEAL_STAGE_DISTANCE = 20
-- Studs the camera sits back from, and above, the stage.
FuseConfig.REVEAL_CAMERA_DISTANCE = 16
FuseConfig.REVEAL_CAMERA_HEIGHT = 3

-- Longest side in studs of the three animals going in, and of the one coming
-- out, so every species fits the shot. The new one shows a bit bigger.
FuseConfig.REVEAL_PET_SIZE = 4
FuseConfig.REVEAL_RESULT_SIZE = 6

-- The three animals' orbit: radius in studs and how many turns they make.
FuseConfig.REVEAL_ORBIT_RADIUS = 7
FuseConfig.REVEAL_ORBIT_TURNS = 3
-- Degrees per second the new animal spins.
FuseConfig.REVEAL_RESULT_SPIN_SPEED = 120

-- The smallest an animal is drawn as it pops in or flies off, as a share of
-- its full size (0 would make ScaleTo fail).
FuseConfig.REVEAL_MIN_SCALE = 0.05
-- The orbit: studs the three animals still keep from the middle at the end,
-- studs they bob up mid-way, and how much they shrink by the flash (share).
FuseConfig.REVEAL_ORBIT_END_RADIUS = 0.3
FuseConfig.REVEAL_ORBIT_BOB = 2
FuseConfig.REVEAL_ORBIT_SHRINK = 0.6
-- The orbit's ticking: seconds between ticks at the start, and at the end
-- (as shares of the orbit), so they speed up toward the flash.
FuseConfig.REVEAL_TICK_START = 0.12
FuseConfig.REVEAL_TICK_END = 0.03
-- The light in the middle: brightness and range (studs) it builds to through
-- the orbit, starting from REVEAL_LIGHT_RANGE_START, and what it settles to
-- over REVEAL_LIGHT_SETTLE_TIME seconds once the new animal is out.
FuseConfig.REVEAL_LIGHT_PEAK_BRIGHTNESS = 6
FuseConfig.REVEAL_LIGHT_RANGE_START = 4
FuseConfig.REVEAL_LIGHT_PEAK_RANGE = 20
FuseConfig.REVEAL_LIGHT_SETTLE_BRIGHTNESS = 1.5
FuseConfig.REVEAL_LIGHT_SETTLE_RANGE = 10
FuseConfig.REVEAL_LIGHT_SETTLE_TIME = 1
-- Seconds the new animal's white glow takes to fade, and the share of the
-- spin-up it grows in over (4 = the first quarter).
FuseConfig.REVEAL_GLOW_FADE_TIME = 0.8
FuseConfig.REVEAL_GROW_SPEED = 4
-- As it flies into the camera: how much it shrinks (share) and how many
-- times faster it spins.
FuseConfig.REVEAL_FLY_SHRINK = 0.8
FuseConfig.REVEAL_FLY_SPIN_MULTIPLIER = 3

-- Sizes whose reveal ends with confetti.
FuseConfig.REVEAL_CONFETTI_SIZES = { Huge = true }

-- The result board over the new animal: Shared.Assets.BillBoards.FuseResult
-- (Studio: a BillboardGui with Size and AnimalName TextLabels), raised this many
-- studs over the stage, and the colour the size turns once it lands.
FuseConfig.REVEAL_BOARD_NAME = "FuseResult"
FuseConfig.REVEAL_BOARD_HEIGHT = 5
FuseConfig.REVEAL_SIZE_COLOR = Color3.fromRGB(85, 255, 0)

-- SoundService.SFX names for each beat of the reveal.
FuseConfig.SOUNDS = {
	Gather = "PopupOpen",
	OrbitTick = "Click",
	Burst = "sparkles",
	Result = "Success",
	FlyAway = "PopupClose",
}

-- The FlashScreen mode for the burst.
FuseConfig.REVEAL_FLASH = "Burst"

return FuseConfig
