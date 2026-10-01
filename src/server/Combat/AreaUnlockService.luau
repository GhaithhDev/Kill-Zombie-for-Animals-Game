--[[
	AreaUnlockService

	Which combat areas each player has unlocked. Areas open in AreasConfig.Order:
	the first is always open, and clearing an area (EncounterService.Cleared)
	unlocks the next one for every party member inside at the clear. Unlocks
	are saved in the profile's UnlockedAreas.

	AreaPresence asks IsUnlocked, so a player standing in an area they haven't
	unlocked counts as standing nowhere: no fight starts and nothing is earned,
	even if they got past the wall.

	Clients put up the walls (AreaWallsController). On join each player is sent
	the box of every area that can be locked, so every wall goes up at once;
	their saved unlocks follow once their data loads, and each new unlock is
	sent as it happens.

	AreaPresence requires this, so AreaPresence and EncounterService are taken
	from Start's Services rather than required, which would be a cycle.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Services
local DataManager = require(ServerScriptService.Server.Data.Manager)

local DATA_KEY = "UnlockedAreas"

local AreaUnlockService = {}

function AreaUnlockService.IsUnlocked(player: Player, areaName: string): boolean
	local index = table.find(AreasConfig.Order, areaName)
	if not index or index == 1 then
		return true
	end
	return DataManager.Owns(player, DATA_KEY, areaName)
end

-- The furthest area along AreasConfig.Order the player has unlocked: how far
-- they've got, which progress-scaled rewards and offers are sized from.
function AreaUnlockService.GetBestArea(player: Player): string
	for index = #AreasConfig.Order, 2, -1 do
		local areaName = AreasConfig.Order[index]
		if AreaUnlockService.IsUnlocked(player, areaName) then
			return areaName
		end
	end
	return AreasConfig.Order[1]
end

local function sendUnlocked(player: Player, areaNames: { string }, isNew: boolean)
	Net:RemoteEvent(RemoteConfig.Areas.Unlocked.Name):FireClient(player, areaNames, isNew)
end

local function onCleared(areaName: string, players: { Player })
	local index = table.find(AreasConfig.Order, areaName)
	local nextArea = index and AreasConfig.Order[index + 1]
	if not nextArea then
		return
	end
	for _, player in players do
		if player.Parent ~= Players or AreaUnlockService.IsUnlocked(player, nextArea) then
			continue
		end
		if DataManager.SetOwned(player, DATA_KEY, nextArea, true) then
			sendUnlocked(player, { nextArea }, true)
		end
	end
end

function AreaUnlockService.Start(Services)
	local AreaPresence = Services.AreaPresence
	local EncounterService = Services.EncounterService

	local walls = {}
	for index, areaName in AreasConfig.Order do
		local area = AreaPresence.GetArea(areaName)
		if index > 1 and area then
			table.insert(walls, { Area = areaName, CFrame = area.CFrame, Size = area.Size })
		end
	end
	for areaName in AreaPresence.GetAreas() do
		if not table.find(AreasConfig.Order, areaName) then
			warn(`AreaUnlockService: area "{areaName}" is not in AreasConfig.Order, so it is always open`)
		end
	end

	local function setupPlayer(player: Player)
		Net:RemoteEvent(RemoteConfig.Areas.Walls.Name):FireClient(player, walls)

		DataManager.YieldUntilLoadedOrReleased(player)
		if not player:IsDescendantOf(Players) then
			return
		end
		local unlocked = {}
		for areaName, isUnlocked in DataManager.Get(player, DATA_KEY) or {} do
			if isUnlocked then
				table.insert(unlocked, areaName)
			end
		end
		sendUnlocked(player, unlocked, false)
	end
	for _, player in Players:GetPlayers() do
		task.spawn(setupPlayer, player)
	end
	Players.PlayerAdded:Connect(function(player)
		task.spawn(setupPlayer, player)
	end)

	EncounterService.Cleared:Connect(onCleared)
end

return AreaUnlockService
