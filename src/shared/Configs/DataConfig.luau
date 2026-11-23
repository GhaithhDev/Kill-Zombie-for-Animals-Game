--[[
	DataConfig

	The contract between the server's profile sync and the client's boot barrier.
	Both sides read the attribute name from here so they can't drift apart.
]]

local DataConfig = {}

-- Set on the Player by Manager.SyncAllToClient, as its last act, once every
-- template value has been parented under PlayerData. This - not the PlayerData
-- folder appearing - is the signal that the folder's contents can be read:
-- SyncToClient parents the folder before adding a single child, and the folder
-- replicates independently of the values inside it.
DataConfig.DATA_LOADED_ATTRIBUTE = "DataLoaded"

-- How long the client bootstrap blocks on the attribute above before giving up
-- and starting the controllers anyway. A DataStore session-lock retry can take
-- tens of seconds, and a frozen client is worse than one whose numbers light up
-- late - every controller resolves its values reactively through
-- PlayerDataClient, so proceeding early costs nothing but a brief 0.
DataConfig.BOOT_WAIT_TIMEOUT = 10

-- Studio only: true plays every test as a brand-new player, on an in-memory
-- profile (ProfileStore's Mock) that starts from the template and is never
-- saved, so the saved Studio profile is untouched. For testing the first run
-- (the cutscene and the tutorial). Live servers ignore it.
DataConfig.FRESH_PROFILE_IN_STUDIO = false

return DataConfig
