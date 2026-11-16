--[[
	SettingsClient

	This client's settings (SettingsConfig.Items): the saved ones from
	Settings.Sync, the defaults for the rest. Get reads one, Set changes one
	and saves it (SEND_DELAY after the last change, so a slider drag sends one
	value), and Changed fires (key, value) whenever one changes, including when
	the saved values arrive on join. Whatever applies a setting (the volume,
	hidden animals, the cage cutscene, the auto-shoot) listens here.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local SettingsConfig = require(ReplicatedStorage.Shared.Configs.SettingsConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Signal = require(ReplicatedStorage.Shared.Packages.Signal)

local SettingsClient = {}

-- Fires (key, value).
SettingsClient.Changed = Signal.new()

local values: { [string]: any } = {}
for key, item in SettingsConfig.Items do
	values[key] = item.Default
end
-- Keys this player has set, saved or this session; a nil Default means the
-- client decides until then.
local chosen: { [string]: true } = {}
local pendingSend: { [string]: thread } = {}
-- Keys changed this session: the saved value arriving late doesn't undo them.
local touched: { [string]: true } = {}

function SettingsClient.Get(key: string): any
	return values[key]
end

-- Whether the player has ever picked this setting.
function SettingsClient.IsChosen(key: string): boolean
	return chosen[key] == true
end

local function apply(key: string, value: any)
	chosen[key] = true
	if values[key] == value then
		return
	end
	values[key] = value
	SettingsClient.Changed:Fire(key, value)
end

function SettingsClient.Set(key: string, value: any)
	if not SettingsConfig.IsValid(key, value) then
		warn(`SettingsClient: {key} can't be set to {value}`)
		return
	end
	touched[key] = true
	apply(key, value)
	local waiting = pendingSend[key]
	if waiting then
		task.cancel(waiting)
	end
	pendingSend[key] = task.delay(SettingsConfig.SEND_DELAY, function()
		pendingSend[key] = nil
		Net:RemoteEvent(RemoteConfig.Settings.Set.Name):FireServer(key, values[key])
	end)
end

function SettingsClient.Start()
	Net:Connect(RemoteConfig.Settings.Sync.Name, function(saved: { [string]: any })
		if typeof(saved) ~= "table" then
			return
		end
		for key, value in saved do
			-- A change made this session before the save arrived wins.
			if SettingsConfig.IsValid(key, value) and not touched[key] then
				apply(key, value)
			end
		end
	end)
end

return SettingsClient
