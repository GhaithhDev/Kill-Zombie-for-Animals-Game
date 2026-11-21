--[[
	LockpickConfig

	The lockpicking minigame (Shared.Combat.Lockpick, LockpickService,
	LockpickController): an arrow runs round a ring, and each press stops it.
	Stopped inside the yellow zone is GOOD, inside its green middle PERFECT,
	anywhere else a MISS. Each result moves the lock's progress; at 100% it
	opens. Then a new zone appears somewhere else and the arrow runs again,
	a little faster the further the lock is along.

	Kinds are per lock (a rescue cage, a trapped player's cage); each one's
	fields override DEFAULT. Angles are degrees, times seconds, progress is a
	share of the whole (0 to 1).
]]

local LockpickConfig = {}

LockpickConfig.DEFAULT = {
	-- Shown over the ring ("Unlocking the cage").
	Title = "Pick the lock!",
	-- The arrow's speed round the ring, in degrees a second, at no progress;
	-- SpeedPerProgress more per whole of progress (so at 50% it's Speed +
	-- SpeedPerProgress / 2). Each round runs the other way round.
	Speed = 200,
	SpeedPerProgress = 160,
	-- The yellow zone's full width, and the green PERFECT middle's.
	GoodWidth = 46,
	PerfectWidth = 14,
	-- A new zone's middle is placed this many degrees ahead of where the
	-- arrow starts, picked at random between the two.
	MinAhead = 90,
	MaxAhead = 300,
	-- Progress each result adds (a miss takes MissLoss away, never below 0).
	-- At 1, one GOOD or PERFECT press opens the lock; a miss just runs the
	-- arrow again.
	PerfectGain = 1,
	GoodGain = 1,
	MissLoss = 0.08,
	-- Seconds the stopped arrow and its result show before the next round runs.
	ResultPause = 0.45,
}

LockpickConfig.Kinds = {
	-- A rescue cage in the world boss's arena (an animal inside).
	RescueCage = {
		Title = "Free the animal!",
	},
	-- A cage a player is trapped in (the Cagebreaker's cage shower).
	PlayerCage = {
		Title = "Break the lock!",
	},
}

-- The server's checks on a picker.
LockpickConfig.SERVER = {
	-- Studs from the lock a picker may stray before the session ends.
	MAX_DISTANCE = 14,
	-- A session with no press for this many seconds ends (so nobody holds a
	-- lock forever by walking off to make a sandwich).
	IDLE_TIMEOUT = 12,
	-- Seconds a press's reported time may be earlier than when the server
	-- hears it (its trip over the network): twice the player's ping plus
	-- PING_SLACK, never more than MAX_LATENCY. Older ones count from then.
	-- The next round runs from when the server heard the press, so dating
	-- presses back gains nothing.
	MAX_LATENCY = 0.6,
	PING_SLACK = 0.12,
	-- Seconds between the session starting and the arrow's first run, so
	-- the client has the round before it moves.
	START_LEAD = 0.35,
	-- How often (seconds) sessions are checked for distance and idling.
	CHECK_INTERVAL = 0.25,
	-- Presses closer together than this are dropped.
	MIN_PRESS_GAP = 0.15,
}

-- The minigame's look and feel (StarterGui.Lockpick, LockpickController).
LockpickConfig.UI = {
	-- Result words and colours, popped over the ring.
	RESULT_TEXT = { Perfect = "PERFECT!", Good = "GOOD!", Miss = "MISS!" },
	RESULT_COLOR = {
		Perfect = Color3.fromRGB(90, 230, 90),
		Good = Color3.fromRGB(255, 220, 60),
		Miss = Color3.fromRGB(255, 70, 60),
	},
	-- The "+14%" beside the progress number, in the result's colour; a miss
	-- shows "-8%".
	GAIN_TEXT = "+{amount}%",
	LOSS_TEXT = "-{amount}%",
	-- The hint under the bar, per input type.
	HINT_TEXT = {
		Keyboard = "Press SPACE to stop the arrow",
		Touch = "Tap to stop the arrow",
		Gamepad = "Press A to stop the arrow",
	},
	-- The panel pops in from this scale over POP_TIME (Back Out) and out
	-- over CLOSE_TIME (Back In).
	POP_FROM = 0.4,
	POP_TIME = 0.3,
	CLOSE_TIME = 0.2,
	-- The result word pops from RESULT_POP_FROM over RESULT_POP_TIME.
	RESULT_POP_FROM = 0.5,
	RESULT_POP_TIME = 0.25,
	-- The progress bar's fill eases to its new size over FILL_TIME.
	FILL_TIME = 0.25,
	-- On each press: the ring punches up to PRESS_PUNCH scale and back over
	-- PRESS_PUNCH_TIME; a camera shake per result.
	PRESS_PUNCH = 1.08,
	PRESS_PUNCH_TIME = 0.18,
	SHAKE = { Perfect = 0.25, Good = 0.12, Miss = 0.3 },
	-- Sounds under SoundService.SFX: the press, each result (Perfect's pitch
	-- rises with progress, from PERFECT_PITCH.Min at 0 to Max at 100%), the
	-- lock opening.
	PRESS_SOUND = "Click",
	RESULT_SOUND = { Perfect = "Cage/Unlock", Good = "Click", Miss = "Error" },
	PERFECT_PITCH = NumberRange.new(1, 1.35),
	UNLOCK_SOUND = "Cage/Burst",
	-- Seconds the full bar holds on screen before the panel closes.
	UNLOCKED_HOLD = 0.5,
	-- The ring: SEGMENTS segments (SegmentTemplate clones) round a circle
	-- RING_RADIUS of its size from the middle; segments outside the zone are
	-- IDLE_COLOR.
	SEGMENTS = 64,
	RING_RADIUS = 0.44,
	IDLE_COLOR = Color3.fromRGB(70, 70, 70),
	-- The phone/gamepad buzz on a hit and on a miss (HapticUtils).
	HAPTIC = { Hit = Enum.HapticEffectType.UIClick, Miss = Enum.HapticEffectType.UIHover },
}

-- Kind `kind`'s settings: DEFAULT with its own fields laid over.
function LockpickConfig.Get(kind: string)
	local settings = table.clone(LockpickConfig.DEFAULT)
	for field, value in LockpickConfig.Kinds[kind] or {} do
		settings[field] = value
	end
	return settings
end

return LockpickConfig
