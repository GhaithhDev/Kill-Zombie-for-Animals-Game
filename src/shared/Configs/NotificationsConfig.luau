--[[
	NotificationsConfig

	Experience Notifications: the one message a day Roblox lets a game send to a
	player's Roblox notification feed (app and website), only to players aged
	13+ who said yes to the game's opt-in prompt.

	- The opt-in (NotificationOptInController): Roblox's own standard prompt,
	  shown once the guided first run ends (their first big win), at most once
	  every 30 days by Roblox's rule.
	- The reminder (DailyReminderService): when a player leaves, the server
	  books "your daily reward is ready" for the moment their next one can be
	  claimed, in a MemoryStore sorted map every server reads. Whichever server
	  is running when it's due sends it through Open Cloud. Coming back first
	  cancels it.

	Setup the game needs (Creator Hub), without which nothing is sent:
	  1. Engagement > Notifications > Create a Notification String, with the
	     text in TEMPLATE_TEXT below; copy its asset id into DAILY_TEMPLATE_ID.
	  2. An Open Cloud API key with user notification write access for this
	     game, stored in the game's Secrets (Game Settings > Security >
	     Secrets) as SECRET_NAME.
	  3. Game Settings > Security > Allow HTTP Requests on (the send is an
	     HttpService request to Open Cloud).
	  4. Roblox only delivers once the game has 100+ visits.
]]

local NotificationsConfig = {}

-- Off: nothing is booked or sent (the opt-in prompt still shows).
NotificationsConfig.ENABLED = true

-- The Notification String's asset id (Creator Hub). Empty: nothing is sent.
NotificationsConfig.DAILY_TEMPLATE_ID = ""

-- What that string should say (paste into Creator Hub; at most 99
-- characters). {reward} and {cash} are filled in per player.
NotificationsConfig.TEMPLATE_TEXT = "Your {reward} is ready! {cash} is waiting in your base."

-- The game Secret holding the Open Cloud API key.
NotificationsConfig.SECRET_NAME = "OpenCloudNotifications"

-- Seconds after the tutorial is completed before the opt-in prompt shows
-- (after the confetti and toast).
NotificationsConfig.OPT_IN_DELAY = 4

-- A player who leaves with a reward already claimable is reminded this many
-- seconds later instead.
NotificationsConfig.CLAIMABLE_REMIND_AFTER = 20 * 60 * 60

-- Reminders older than this are dropped unsent (and MemoryStore expires
-- every entry after it anyway).
NotificationsConfig.MAX_AGE = 3 * 24 * 60 * 60

-- Seconds between each server's looks for due reminders, and how many it
-- takes per look.
NotificationsConfig.POLL_INTERVAL = 30
NotificationsConfig.BATCH_SIZE = 20

-- The MemoryStore sorted map the reminders are booked in.
NotificationsConfig.QUEUE_NAME = "DailyRewardReminders_v1"

-- Sent with the notification: what the game reads when a player joins from
-- it, and the category it's grouped under in Creator Hub analytics.
NotificationsConfig.LAUNCH_DATA = "DailyReward"
NotificationsConfig.ANALYTICS_CATEGORY = "DailyReward"

return NotificationsConfig
