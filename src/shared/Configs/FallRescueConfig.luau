-- Putting a player who fell off the map back on solid ground (FallRescueService).
local FallRescueConfig = {}

-- Seconds between checks of every player.
FallRescueConfig.CHECK_INTERVAL = 0.25

-- Studs below WorldConfig.GroundHeight that count as fallen out of the map,
-- well above Workspace.FallenPartsDestroyHeight (-500), which would kill them.
FallRescueConfig.FALL_OUT_DEPTH = 50

-- Studs straight down from the root that count as standing on ground, for
-- remembering the last safe spot (a root stands about 3 studs up).
FallRescueConfig.GROUND_PROBE = 6

-- Studs above the remembered spot the player is put back, so they drop onto it.
FallRescueConfig.ARRIVE_LIFT = 2

-- Seconds the root stays anchored after the rescue, so it can't fall through
-- floor the client hasn't streamed in yet.
FallRescueConfig.ANCHOR_TIME = 0.6

-- The black circle transition (UIEffects/CircleTransition) that hides the snap
-- back: seconds to close over the screen, and seconds it stays shut while the
-- player is moved. The server moves them once it has closed.
FallRescueConfig.TRANSITION_TIME = 0.3
FallRescueConfig.TRANSITION_HOLD = 0.4

-- Seconds before the same player can be rescued again, so one fall is one rescue.
FallRescueConfig.COOLDOWN = 2

return FallRescueConfig
