--!strict
--[[
	AnalyticsConfig

	Per-device funnels (FunnelAnalytics, DeviceReportController): every
	onboarding step is also logged to a funnel of the player's device, so a
	drop at one step can be traced to the device it mostly happened on. The
	client says what it plays on once a session (Analytics.Device); the server
	keeps it in the DEVICE_ATTRIBUTE Player attribute.

	Each device's funnel is "<FUNNEL_PREFIX><Device>" in Creator Hub >
	Analytics > Funnels, beside the plain Onboarding funnel, with the same
	step numbers and names.
]]

local AnalyticsConfig = {}

-- Every device a client may report, and the funnel suffix it logs under.
AnalyticsConfig.DEVICES = { "Phone", "Tablet", "Desktop", "Console", "VR" }
-- Logged for a player whose client never said (it left first, or took longer
-- than REPORT_TIMEOUT).
AnalyticsConfig.UNKNOWN_DEVICE = "Unknown"

AnalyticsConfig.FUNNEL_PREFIX = "Onboarding_"
AnalyticsConfig.DEVICE_ATTRIBUTE = "Device"

-- Seconds the server holds steps logged before the client's report arrives.
AnalyticsConfig.REPORT_TIMEOUT = 30

-- A touch-only screen whose shorter side is under this many points is a
-- phone; at or over it, a tablet (phones are about 360-430, the smallest
-- iPad 744).
AnalyticsConfig.TABLET_MIN_SHORT_SIDE = 600

return AnalyticsConfig
