--[[
	AreaUnlockService

	Which combat areas each player can enter. Areas open in AreasConfig.Order:
	the first is always open, and each other one once the player's party has
	cleared the area before it on this run (AreaRunService). Nothing about that
	is saved: when the run resets, every area past the first locks again.

	AreaPresence asks IsUnlocked, so a player standing in an area that's locked
	for them counts as standing nowhere: no fight starts and nothing is earned,
	even if they got past the wall.

	Clients put up the walls and the Go Home pads (AreaRunClient,
	AreaWallsController, GoHomePadsController). On join each player is sent the
	box of every area, then the areas their party has cleared, and that list
	again whenever it changes: a clear, a reset, a party change.

	What is saved (the profile's UnlockedAreas) is every area the player has
	ever opened by being inside at a clear. Only GetBestArea reads it: how far
	they've got, which progress-scaled rewards and offers are sized from.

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
local AreaRunService = require(ServerScriptService.Server.Combat.AreaRunService)
local DataManager = require(ServerScriptService.Server.Data.Manager)
local PartyService = require(ServerScriptService.Server.Party.PartyService)

-- Every area the player has ever opened.
local DATA_KEY = "UnlockedAreas"

local AreaUnlockService = {}

-- Open for this player on their party's current run.
function AreaUnlockService.IsUnlocked(player: Player, areaName: string): boolean
	local party = PartyService.GetParty(player)
	local cleared = if party then AreaRunService.GetCleared(party.Id) else {}
	return AreasConfig.IsOpen(cleared, areaName)
end

-- The furthest area along AreasConfig.Order the player has ever opened: how
-- far they've got, which progress-scaled rewards and offers are sized from.
-- It outlasts runs.
function AreaUnlockService.GetBestArea(player: Player): string
	for index = #AreasConfig.Order, 2, -1 do
		local areaName = AreasConfig.Order[index]
		if DataManager.Owns(player, DATA_KEY, areaName) then
			return areaName
		end
	end
	return AreasConfig.Order[1]
end

-- Puts the furthest stage ever opened on the Player attribute
-- AreasConfig.RUN.BEST_STAGE_ATTRIBUTE, for the Battle button's progress
-- line (BattleController).
local function publishBest(player: Player)
	if DataManager.GetData(player) then
		player:SetAttribute(AreasConfig.RUN.BEST_STAGE_ATTRIBUTE, AreaUnlockService.GetBestArea(player))
	end
end

-- Tells the player every area their party has cleared on this run.
local function sendRun(player: Player, justCleared: string?)
	local party = PartyService.GetParty(player)
	local cleared = {}
	for areaName in if party then AreaRunService.GetCleared(party.Id) else {} do
		table.insert(cleared, areaName)
	end
	Net:RemoteEvent(RemoteConfig.Areas.Run.Name):FireClient(player, cleared, justCleared)
end

local function sendRunToParty(partyId: number, justCleared: string?)
	for _, member in PartyService.GetMembers(partyId) do
		sendRun(member, justCleared)
	end
end

-- The players inside at a clear have now opened the next area for good, as
-- far as their best area goes.
local function recordBest(areaName: string, players: { Player })
	local index = table.find(AreasConfig.Order, areaName)
	local nextArea = index and AreasConfig.Order[index + 1]
	if not nextArea then
		return
	end
	for _, player in players do
		if player.Parent == Players and not DataManager.Owns(player, DATA_KEY, nextArea) then
			DataManager.SetOwned(player, DATA_KEY, nextArea, true)
			publishBest(player)
		end
	end
end

function AreaUnlockService.Start(Services)
	local AreaPresence = Services.AreaPresence
	local EncounterService = Services.EncounterService

	local boxes = {}
	for _, areaName in AreasConfig.Order do
		local area = AreaPresence.GetArea(areaName)
		if area then
			table.insert(boxes, { Area = areaName, CFrame = area.CFrame, Size = area.Size })
		end
	end
	for areaName in AreaPresence.GetAreas() do
		if not table.find(AreasConfig.Order, areaName) then
			warn(`AreaUnlockService: area "{areaName}" is not in AreasConfig.Order, so it is always open`)
		end
	end

	local function setupPlayer(player: Player)
		Net:RemoteEvent(RemoteConfig.Areas.Boxes.Name):FireClient(player, boxes)
		sendRun(player)
		DataManager.YieldUntilLoadedOrReleased(player)
		if player.Parent == Players then
			publishBest(player)
		end
	end
	for _, player in Players:GetPlayers() do
		task.spawn(setupPlayer, player)
	end
	Players.PlayerAdded:Connect(setupPlayer)

	AreaRunService.Cleared:Connect(sendRunToParty)
	AreaRunService.Reset:Connect(sendRunToParty)
	AreaRunService.Merged:Connect(sendRunToParty)
	-- A leaver's new party starts with a copy of the run, so what they see
	-- doesn't change; a member who left the server needs nothing.

	EncounterService.Cleared:Connect(recordBest)
end

return AreaUnlockService
