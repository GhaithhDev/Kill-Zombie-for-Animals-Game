--[[
	PowerBoostConfig

	Everything that multiplies a player's damage (Combat/PowerBoost, applied
	in DamageMath.Boosted by both EncounterContext and EncounterService, before
	a crit doubles it). They stack:
	  - the timed x2 Power boost (the "PowerBoost" reward type, sold in the
	    Boss Shop): MULTIPLIER while it runs
	  - the 2x Power pass (BoostPassesConfig.Power2x): PASS_ATTRIBUTE
	  - the Server Power Boost (ServerBoostConfig.Kinds.Power): its Workspace
	    multiplier attribute
	PowerBoostService owns the first two on the server.
]]

local PowerBoostConfig = {}

PowerBoostConfig.MULTIPLIER = 2
-- Profile key: the os.time() it runs out at. Grants add to what's left.
PowerBoostConfig.EXPIRES_AT_KEY = "PowerBoostExpiresAt"
-- Player attribute holding the same time, read by both sides' damage math.
PowerBoostConfig.ENDS_AT_ATTRIBUTE = "PowerBoostEndsAt"
-- Player attribute set while the player owns the 2x Power pass.
PowerBoostConfig.PASS_ATTRIBUTE = "Power2xPass"
-- Synced to PlayerData for the HUD.ActiveEvents icon (ActiveBoostsConfig).
PowerBoostConfig.REMAINING_KEY = "PowerBoostRemainingSeconds"
-- Seconds between remaining-time syncs.
PowerBoostConfig.SYNC_INTERVAL = 1

return PowerBoostConfig
