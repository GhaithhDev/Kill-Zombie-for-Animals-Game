--[[
	ReviveConfig

	Dying in an area (RespawnService, DeathOfferController): for OFFER_TIME
	seconds the player may buy a Revive (back where they fell) or a Revenge
	(back where they fell, with every enemy left in that fight dead), or Give
	Up (home, as a death always did). The developer products are
	MonetizationConfig.DevProducts.Revive and .Revenge.
]]

local ReviveConfig = {}

-- Seconds the choice stays open after dying; then it's a Give Up.
ReviveConfig.OFFER_TIME = 10
-- The countdown waits while a purchase prompt is open. Closed without
-- buying, at least this many seconds are left to choose again.
ReviveConfig.RESUME_TIME = 4
-- Bought, the receipt usually follows at once; the offer waits this many
-- seconds for it before running out.
ReviveConfig.RECEIPT_WAIT = 15
-- However the prompt goes (left open, never answered), the offer runs out
-- this many seconds after it opened, so nobody stays dead for good.
ReviveConfig.PROMPT_MAX_WAIT = 60
-- After a revive the player is kept from counting as home (which could end
-- the run under them) until the server sees them within HOLD_NEAR studs of
-- where they fell, or HOLD_TIMEOUT seconds pass.
ReviveConfig.HOLD_NEAR = 25
ReviveConfig.HOLD_TIMEOUT = 5
-- Seconds between the server's checks of an open offer (and of the revived
-- player's position), and between the popup's countdown updates (0 = every
-- frame, so the hundredths run smoothly).
ReviveConfig.CHECK_INTERVAL = 0.2
ReviveConfig.COUNTDOWN_INTERVAL = 0
-- A Revenge kills the fight's enemies once the revived player counts as
-- standing in its area again (so they earn the clear), waiting at most this
-- many seconds for it.
ReviveConfig.REVENGE_WAIT = 3
-- Studs above where they fell that a revived character is placed, so it
-- lands on the ground instead of in it.
ReviveConfig.SPAWN_LIFT = 3

-- The popup's words. {seconds} is the time left (with SECONDS_DECIMALS
-- decimals), {price} a product's price in Robux, shown next to the Robux
-- icon in the button's corner (PriceTag).
ReviveConfig.SECONDS_TEXT = "{seconds}"
ReviveConfig.SECONDS_DECIMALS = 2
ReviveConfig.PRICE_TEXT = "{price}"
-- In the price tag (without the Robux icon) when a paid one that couldn't be
-- used is waiting (ReviveCredits / RevengeCredits).
ReviveConfig.FREE_TEXT = "FREE"
-- The words on the popup's buttons (NAMES is the plain name, used in toasts).
ReviveConfig.BUTTON_NAMES = {
	Revive = "Revive!",
	Revenge = "Revenge!",
	GiveUp = "Give Up",
}
-- The countdown pops to this size on each beep, then settles back.
ReviveConfig.TICK_POP_SCALE = 1.18
ReviveConfig.TICK_POP_TIME = 0.25
-- Share of the popup's width between the centres of the buttons on show;
-- they're spread evenly round the middle, so a missing Revenge leaves no gap.
ReviveConfig.BUTTON_SPACING = 0.33

ReviveConfig.NAMES = {
	Revive = "Revive",
	Revenge = "Revenge",
	GiveUp = "Give Up",
}
-- Toasts after a bought revive lands (Notify kinds and texts), and when one
-- was bought after the offer had already ended.
ReviveConfig.REVIVED_TOAST = { Kind = "success", Text = "Revived!" }
ReviveConfig.REVENGE_TOAST = { Kind = "success", Text = "Revenge! The zombies here are wiped out." }
-- A paid one that couldn't be used is kept for the next death (a credit).
ReviveConfig.CREDIT_TOAST = { Kind = "info", Text = "Your {name} is saved: your next one is free." }

-- Sounds: as the popup opens, each second of the last TICK_FROM, and as a
-- button is pressed.
ReviveConfig.OPEN_SOUND = "SadTrombone"
ReviveConfig.TICK_SOUND = "CountdownBeep"
ReviveConfig.TICK_FROM = 3
ReviveConfig.BUTTON_SOUND = "Click"

return ReviveConfig
