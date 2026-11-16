--[[
	SettingsService

	Saves each player's settings (SettingsConfig.Items) in the profile's
	Settings table and sends them back on join (Settings.Sync), so the sound
	volume, the hidden animals, the cage cutscene and the auto-shoot stay as
	the player left them. The client applies them; nothing on the server reads
	them. Settings.Set saves one value after checking the key, its type and
	range, and that the player isn't flooding the remote.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local SettingsConfig = require(ReplicatedStorage.Shared.Configs.SettingsConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Services
local DataManager = require(ServerScriptService.Server.Data.Manager)

local DATA_KEY = "Settings"

local SettingsService = {}

-- Each player's change times within the last WINDOW seconds.
local recentChanges: { [Player]: { number } } = {}

local function allowChange(player: Player): boolean
	local now = os.clock()
	local times = recentChanges[player] or {}
	recentChanges[player] = times
	while times[1] and now - times[1] > SettingsConfig.WINDOW do
		table.remove(times, 1)
	end
	if #times >= SettingsConfig.MAX_CHANGES then
		return false
	end
	table.insert(times, now)
	return true
end

local function onSet(player: Player, key: any, value: any)
	if not SettingsConfig.IsValid(key, value) or not DataManager.GetData(player) or not allowChange(player) then
		return
	end
	DataManager.SetOwned(player, DATA_KEY, key, value)
end

local function setupPlayer(player: Player)
	DataManager.YieldUntilLoadedOrReleased(player)
	if not player:IsDescendantOf(Players) then
		return
	end
	-- Only known, valid values: a setting removed from the config, or one whose
	-- range changed, falls back to its default.
	local settings = {}
	for key, value in DataManager.Get(player, DATA_KEY) or {} do
		if SettingsConfig.IsValid(key, value) then
			settings[key] = value
		end
	end
	Net:RemoteEvent(RemoteConfig.Settings.Sync.Name):FireClient(player, settings)
end

function SettingsService.Start()
	Net:Connect(RemoteConfig.Settings.Set.Name, onSet)
	for _, player in Players:GetPlayers() do
		task.spawn(setupPlayer, player)
	end
	Players.PlayerAdded:Connect(function(player)
		task.spawn(setupPlayer, player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		recentChanges[player] = nil
	end)
end

return SettingsService
