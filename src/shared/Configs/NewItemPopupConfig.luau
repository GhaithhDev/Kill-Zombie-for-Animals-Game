--[[
	NewItemPopupConfig

	The "New Weapon! / Base Upgrade! / New Trail! / New Aura!" popup
	(NewItemPopupController) that slides down from the top of the screen when a
	Cash gain makes something better a feature sells affordable. The frame is
	Main.Frames.NewItemPopup (copied from Throw Food for Animals).
]]

local NewItemPopupConfig = {}

-- Seconds a popup stays up before its timer bar runs out and it leaves.
NewItemPopupConfig.SHOW_TIME = 6

-- Sliding down from above the screen to where the frame rests, and back up.
NewItemPopupConfig.SLIDE_IN = TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
NewItemPopupConfig.SLIDE_OUT = TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.In)
-- How far above its resting place a popup starts and ends, in its own heights
-- (the header pokes out over the top edge, so a bit more than one).
NewItemPopupConfig.OFFSCREEN_HEIGHTS = 1.4

-- The item's price line. {price} is filled in.
NewItemPopupConfig.PRICE_TEXT = "${price}"

-- SoundService.SFX sound played as a popup comes in.
NewItemPopupConfig.SOUND = "Alert"

-- Seconds between checks while waiting for the HUD to come back (an open
-- panel, a cutscene) before showing the next popup.
NewItemPopupConfig.WAIT_FOR_HUD_INTERVAL = 0.25

-- Seconds the HUD has to stay up before a popup shows. Panels often open one
-- after another, and the HUD is up for an instant in between; without this a
-- popup flashed in and was cut short.
NewItemPopupConfig.HUD_SETTLE_TIME = 1

-- Degrees per second the item's model turns in the popup's picture.
NewItemPopupConfig.PREVIEW_SPIN_SPEED = 60

export type Kind = {
	Header: string,
	Subtitle: string,
	Button: string,
}

-- The order popups waiting together show in, whatever order they arrived in:
-- one Cash jump can unlock all four at once.
NewItemPopupConfig.ORDER = { "Weapon", "BaseUpgrade", "Trail", "Aura" }

-- One per AffordabilityService key.
NewItemPopupConfig.Kinds = {
	Weapon = { Header = "New Weapon!", Subtitle = "You can now buy", Button = "BUY" },
	BaseUpgrade = { Header = "Base Upgrade!", Subtitle = "You can now upgrade to", Button = "UPGRADE" },
	Trail = { Header = "New Trail!", Subtitle = "You can now buy", Button = "BUY" },
	Aura = { Header = "New Aura!", Subtitle = "You can now buy", Button = "BUY" },
} :: { [string]: Kind }

return NewItemPopupConfig
