local GiftConfig = {}

-- How long a sent offer stays valid. Shared by both halves so the recipient's
-- countdown can't claim time the server has already stopped honouring.
GiftConfig.ACCEPT_WINDOW = 10

GiftConfig.PROMPT_ACTION_TEXT = "Gift"
GiftConfig.PROMPT_HOLD_DURATION = 1
GiftConfig.PROMPT_MAX_DISTANCE = 15

-- Server-side proximity slack, deliberately looser than the prompt's own range -
-- it exists to reject a remote fired from across the map, not to re-litigate the
-- exact stud the sender was standing on.
GiftConfig.MAX_GIFT_DISTANCE = 30

return GiftConfig
