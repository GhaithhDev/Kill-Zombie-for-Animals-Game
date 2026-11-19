--!strict
--[[
	FeedbackConfig

	The feedback mailbox in the hub (FeedbackController, FeedbackService): its
	prompt, the Main.Frames.Feedback panel's texts, what a message may be, and
	where the server keeps them.
]]

local FeedbackConfig = {}

-- The mailbox's ProximityPrompt (authored on
-- Workspace.Functional.FeedbackMailbox.PromptPoint in Studio).
FeedbackConfig.PROMPT = {
	ACTION_TEXT = "Submit Feedback!",
	OBJECT_TEXT = "",
	-- Studs from the mailbox the prompt shows within.
	MAX_DISTANCE = 10,
	-- Seconds to hold E; 0 opens on a press.
	HOLD_DURATION = 0,
}

-- What a message may be, in characters (after trimming spaces).
FeedbackConfig.MIN_LENGTH = 5
FeedbackConfig.MAX_LENGTH = 500

-- Seconds a player waits between two messages, and the most one player can
-- send in a server session.
FeedbackConfig.COOLDOWN = 60
FeedbackConfig.MAX_PER_SESSION = 5

-- The DataStore every message is saved in, one key per message
-- (`<unix time>_<UserId>`). Read it from Creator Hub > Data Stores, or Open
-- Cloud. Studio tests write to it too while Studio API access is on.
FeedbackConfig.DATASTORE_NAME = "PlayerFeedback_v1"

-- The panel (Main.Frames.Feedback, Studio).
FeedbackConfig.TEXT = {
	PLACEHOLDER = "Tell us what you think: bugs, ideas, anything!",
	-- {count} and {max}: characters typed and allowed.
	COUNTER = "{count}/{max}",
	SEND = "SEND",
	SENDING = "SENDING...",
}

-- Toasts the server sends back (Notify kinds and texts).
FeedbackConfig.RESULT = {
	SENT = { Kind = "success", Text = "Thanks! Your feedback was sent." },
	TOO_SHORT = { Kind = "error", Text = "Write a little more first." },
	-- {seconds}: seconds left on the cooldown.
	COOLDOWN = { Kind = "error", Text = "You can send more feedback in {seconds}s." },
	LIMIT = { Kind = "error", Text = "That's all the feedback you can send for now. Thank you!" },
	FAILED = { Kind = "error", Text = "Couldn't send it right now. Try again in a moment." },
}

-- The counter turns this colour once the message is too short or too long.
FeedbackConfig.COUNTER_WARN_COLOR = Color3.fromRGB(255, 90, 90)

return FeedbackConfig
