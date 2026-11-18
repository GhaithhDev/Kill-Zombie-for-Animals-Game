--[[
	SettingsConfig

	The player's settings, saved in the profile's Settings table
	(SettingsService) and applied on the client (SettingsClient). A value is
	only saved once the player changes it; until then it's the Default here.
]]

export type Item = {
	-- "boolean" or "number".
	Type: string,
	-- What a player who never changed it gets. nil = decided by the client (the
	-- auto-shoot follows the device until the player picks).
	Default: any,
	-- For numbers: the allowed range.
	Min: number?,
	Max: number?,
}

local SettingsConfig = {}

SettingsConfig.Items = {
	-- The SFX slider: a multiplier on every sound's volume.
	SFXVolume = { Type = "number", Default = 1, Min = 0, Max = 2 },
	-- Hide your own animals / everyone else's in the bases.
	HideOwnPets = { Type = "boolean", Default = false },
	HideOthersPets = { Type = "boolean", Default = false },
	-- The camera follows the reward cages as they fall; off, they just land.
	CageCutscene = { Type = "boolean", Default = true },
	-- The weapon fires on its own at the nearest enemy (the HUD's ON/OFF button).
	-- Keyboard and mouse only; touch and gamepads always auto-shoot.
	AutoShoot = { Type = "boolean", Default = nil },
} :: { [string]: Item }

-- Seconds the client waits after the last change before saving it, so a
-- slider drag sends one value, not one per frame.
SettingsConfig.SEND_DELAY = 0.5
-- The server ignores a player's changes past this many in WINDOW seconds.
SettingsConfig.MAX_CHANGES = 20
SettingsConfig.WINDOW = 10

-- Whether `value` can be stored for `key`.
function SettingsConfig.IsValid(key: any, value: any): boolean
	local item = typeof(key) == "string" and SettingsConfig.Items[key]
	if not item or typeof(value) ~= item.Type then
		return false
	end
	if item.Type == "number" then
		return value == value and value >= (item.Min :: number) and value <= (item.Max :: number)
	end
	return true
end

return SettingsConfig
