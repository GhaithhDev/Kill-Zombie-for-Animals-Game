local SellConfig = {}

-- A pet sells for this many seconds of its own passive income (size included).
SellConfig.PET_SECONDS_OF_INCOME = 60

-- Server-side proximity slack, deliberately looser than the client's own 8-stud
-- open range - it exists to reject a remote fired from across the map.
SellConfig.MAX_SELL_DISTANCE = 30

-- Upper bound on the ids one SellSelected call may carry, so a client can't
-- hand the server an arbitrarily large table to walk.
SellConfig.MAX_ITEMS_PER_SELL = 1000

-- Studs from a booth hitbox (Tags.SellAnimalsHitbox) at which the sell panel
-- opens on its own as the player walks up, and closes as they walk away.
SellConfig.OPEN_RANGE = 8

-- Words on the sell panel and its toasts. SOLD is a string.format pattern:
-- the count, "s" for a plural, then the formatted Cash total.
SellConfig.TEXT = {
	SELECT_ALL = "Select All",
	DESELECT_ALL = "Deselect All",
	PROMPT_OPEN = "Open",
	PROMPT_CLOSE = "Close",
	TOO_FAR = "Get closer to the sell booth!",
	NOTHING_SOLD = "Nothing to sell!",
	SOLD = "Sold %d animal%s for $%s!",
}

-- Sound (SoundService.SFX path) played when a sale goes through.
SellConfig.SELL_SOUND = "SellBrainrot"

return SellConfig
