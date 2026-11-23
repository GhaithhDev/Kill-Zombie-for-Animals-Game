--!strict
--[[
	BattleService

	Biome checkpoints. A player who has ever reached a biome's first stage
	(by beating the boss before it; their saved best area,
	AreaUnlockService.GetBestArea) can start a run there instead of walking
	the whole way from Green Fields I. The party leader picks a biome in the
	Battle panel (BattleController, Battle.Start).

	A start is refused unless the player leads their party, every member is
	alive and home in the safe zone (so no one is pulled out of a fight; it's
	also the moment their run resets anyway), every member has reached that
	biome, and the leader's cooldown is over. Then:
	  1. each member's landing spot is streamed in (it can be thousands of
	     studs away), which yields, so everything is checked again;
	  2. the party's run starts there (AreaRunService.SetClearedQuietly with
	     replace): every stage before the biome's first counts as cleared, so
	     every wall up to it is open;
	  3. each member lands side by side inside its entrance (StageEntry), free
	     to move at once (BattleConfig.LAND_ANCHOR_TIME), and the fight starts
	     as if they walked in.

	Runs, walls, Go Home pads and resets work as before; this only changes
	where a trip can start.

	Tunables: BattleConfig, AreasConfig.STAGE_ENTRY.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local BattleConfig = require(ReplicatedStorage.Shared.Configs.BattleConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Modules
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Services
local AreaRunService = require(ServerScriptService.Server.Combat.AreaRunService)
local AreaUnlockService = require(ServerScriptService.Server.Combat.AreaUnlockService)
local PartyService = require(ServerScriptService.Server.Party.PartyService)
local StageEntry = require(ServerScriptService.Server.Combat.StageEntry)
local CharacterMover = require(ServerScriptService.Server.World.CharacterMover)

local TEXT = BattleConfig.TEXT
-- Set by WorldBossService while a player is in the sealed arena.
local IN_WORLD_BOSS_ATTRIBUTE = "InWorldBoss"

local BattleService = {}

-- [leader] = os.clock() of their last start that got past the checks.
local lastStartAt: { [Player]: number } = {}
-- Parties mid-start (streaming in), by id.
local starting: { [number]: true } = {}

local format = TextTemplate.Fill

local function bestBiomeOf(player: Player): string
	return AreasConfig.BiomeOf(AreaUnlockService.GetBestArea(player))
end

-- Whether `player` may start runs at `biomeName`.
function BattleService.IsOpenFor(player: Player, biomeName: string): boolean
	return AreasConfig.IsCheckpointOpen(bestBiomeOf(player), biomeName)
end

-- The reason the party can't start at `biomeName` now, or nil. The
-- cooldown is left out when rechecking a start already under way.
local function refusal(player: Player, party: any, biomeName: string, checkCooldown: boolean): string?
	local biome = AreasConfig.BiomeDisplayName(biomeName)
	if party.Leader ~= player then
		return TEXT.NOT_LEADER
	end
	if checkCooldown and (starting[party.Id] or os.clock() - (lastStartAt[player] or -math.huge) < BattleConfig.COOLDOWN) then
		return TEXT.BUSY
	end
	for _, member in party.Members do
		if member:GetAttribute(IN_WORLD_BOSS_ATTRIBUTE) then
			return TEXT.IN_WORLD_BOSS
		end
		if not AreaRunService.IsHome(member) then
			return TEXT.NOT_HOME
		end
		if not BattleService.IsOpenFor(member, biomeName) then
			if member == player then
				return format(TEXT.LOCKED, { biome = biome })
			end
			return format(TEXT.MEMBER_LOCKED, { name = member.DisplayName, biome = biome })
		end
	end
	return nil
end

-- Streams every member's landing spot in at once and waits for them all.
local function streamAll(destinations: { [Player]: CFrame })
	local waiting = 0
	local thread = coroutine.running()
	for member, destination in destinations do
		waiting += 1
		task.spawn(function()
			CharacterMover.StreamTo(member, destination.Position)
			waiting -= 1
			if waiting == 0 then
				task.spawn(thread)
			end
		end)
	end
	if waiting > 0 then
		coroutine.yield()
	end
end

local function onStart(player: Player, biomeName: any)
	if typeof(biomeName) ~= "string" or not AreasConfig.BiomeIndex(biomeName) then
		return
	end
	local party = PartyService.GetParty(player)
	if not party then
		return
	end
	local reason = refusal(player, party, biomeName, true)
	if reason then
		Notify.Send(player, "error", reason)
		return
	end
	local stage = AreasConfig.StageKey(biomeName, 1)
	local members = table.clone(party.Members)
	local destinations: { [Player]: CFrame } = {}
	local characters: { [Player]: Model } = {}
	for slot, member in members do
		local destination = StageEntry.ArrivalOf(stage, slot, #members)
		if not destination or not member.Character then
			return
		end
		destinations[member] = destination
		characters[member] = member.Character
	end
	lastStartAt[player] = os.clock()
	starting[party.Id] = true
	streamAll(destinations)
	starting[party.Id] = nil

	-- Streaming yields: anyone may have left, died, moved off or swapped party.
	if PartyService.GetParty(player) ~= party or #party.Members ~= #members or refusal(player, party, biomeName, false) then
		return
	end
	for _, member in members do
		if member.Parent ~= Players or member.Character ~= characters[member] or not AreaRunService.IsHome(member) then
			return
		end
	end
	AreaRunService.SetClearedQuietly(party.Id, StageEntry.StagesBefore(stage), true)
	local text = format(TEXT.DONE, { biome = AreasConfig.BiomeDisplayName(biomeName) })
	for _, member in members do
		CharacterMover.Land(member, characters[member], destinations[member], BattleConfig.LAND_ANCHOR_TIME)
		Notify.Send(member, "success", text)
	end
end

function BattleService.Start()
	Net:Connect(RemoteConfig.Battle.Start.Name, onStart)
	Players.PlayerRemoving:Connect(function(player)
		lastStartAt[player] = nil
	end)
end

return BattleService
