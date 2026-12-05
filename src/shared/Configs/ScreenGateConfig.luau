--!strict
--[[
	ScreenGateConfig

	Tunables for ScreenGate: when popups that open on their own (playtime and
	daily rewards, offline earnings, the new-item popup, offers) hold back.
]]

local ScreenGateConfig = {}

-- Seconds between checks while a popup waits for the screen to clear.
ScreenGateConfig.POLL_INTERVAL = 0.5

-- The Player attribute holding the area the player stands in (AreaPresence).
-- A popup waits while that area's fight is live (not yet cleared).
ScreenGateConfig.AREA_ATTRIBUTE = "CombatArea"
-- The Player attribute set while the player is in the world boss fight.
ScreenGateConfig.WORLD_BOSS_ATTRIBUTE = "InWorldBoss"

-- Seconds after a fight ends (cleared, or the player leaves it) before
-- popups may open, so one doesn't land on the clear celebration.
ScreenGateConfig.AFTER_FIGHT_DELAY = 2

return ScreenGateConfig
