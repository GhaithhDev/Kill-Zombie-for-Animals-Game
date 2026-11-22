local CurrencyConfig = {}

CurrencyConfig.CASH_TICK_INTERVAL = 1 -- seconds between passive base-animal income ticks

-- The HUD Cash counter's pop as held-back Cash is shown (a kill's coins
-- landing, CashDisplayController.Release): its label's UIScale grows to
-- SCALE and settles back over TIME seconds.
CurrencyConfig.CASH_POP = {
	SCALE = 1.12,
	TIME = 0.18,
}

-- What the HUD Cash counter does when Cash flies into it (a kill's "+720"
-- landing, CashDisplayController.Kick).
CurrencyConfig.CASH_KICK = {
	-- How far the amount jolts side to side, in widths of the bill icon, how
	-- many swings it makes, and the seconds the whole shake takes, dying away.
	-- Each swing also dips it half as far.
	SHAKE_DISTANCE = 0.18,
	SHAKE_SWINGS = 3,
	SHAKE_TIME = 0.4,
	-- How much bigger the icon and amount punch on a landing, and how long they
	-- take to settle back (Back Out). Needs a UIScale on the icon (Studio).
	PUNCH_SCALE = 1.3,
	PUNCH_TIME = 0.3,
	-- Sparks out of the icon (GuiBurst; its hidden Spark template, Studio).
	SPARKS = { Count = 8, Distance = 1.2, Time = 0.45 },
	-- The landing sound and the fewest seconds between two, so a minigun's
	-- landings don't pile up. Placeholder: the start of the cash register.
	SOUND = { Path = "CashRegister", Duration = 0.45, FadeOut = 0.15 },
	SOUND_GAP = 0.12,
	-- A light buzz on gamepads and phones.
	HAPTIC = Enum.HapticEffectType.UIClick,
}

return CurrencyConfig
