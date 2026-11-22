--[[
	AreaRunService

	A run: one trip out from the safe zone. It belongs to a party and remembers
	which areas that party has cleared since it set out. Cleared areas open the
	next one (AreaUnlockService), start no new fight (EncounterService) and
	grow a Go Home platform at their far end (GoHomeService).

	Nothing about a run is saved. It resets when every member of the party is
	back in the safe zone at once (alive, standing in a box under
	Workspace.Functional.SafeZone): Reset fires, the party's fights end, every
	wall comes back and the next trip starts from the first area. A fight is
	never reset by walking out of its area, only by this. A run that never
	left home has nothing to reset.

	Every player's AtHome attribute (AreasConfig.RUN.HOME_ATTRIBUTE) says
	whether they're home right now, for hub-only UI such as the Battle button.

	Party changes (connected in Init, so they run before any other service's
	handlers for the same signals):
	  joining     the party's run gains everything the joiner's run had cleared
	  leaving     the leaver's new party of one starts with a copy
	  disbanding  every member's new party starts with a copy

	Signals:
	  Cleared(partyId, areaName)   the party cleared an area on this run
	  Reset(partyId)               the run is over; its cleared areas are gone
	  Merged(partyId)              the party's run changed because someone joined

	Reads from Studio: Workspace.Functional.SafeZone (a part, or a folder or
	model of parts; each one's box counts as home).
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

--//Configs
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local EncounterConfig = require(ReplicatedStorage.Shared.Configs.EncounterConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Signal = require(ReplicatedStorage.Shared.Packages.Signal)

--//Modules
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Services
local PartyService = require(ServerScriptService.Server.Party.PartyService)

local RUN = AreasConfig.RUN

type Run = {
	Cleared: { [string]: true },
	-- Someone has been out of the safe zone (or the run holds a clear), so
	-- there is something to reset once everyone is home.
	Away: boolean,
}

type Box = { CFrame: CFrame, Size: Vector3 }

local AreaRunService = {}

AreaRunService.Cleared = Signal.new()
AreaRunService.Reset = Signal.new()
AreaRunService.Merged = Signal.new()

local runs: { [number]: Run } = {}
local safeBoxes: { Box } = {}

local NO_CLEARS: { [string]: true } = table.freeze({})

local function runOf(partyId: number): Run
	local run = runs[partyId]
	if not run then
		run = { Cleared = {}, Away = false }
		runs[partyId] = run
	end
	return run
end

local function copyOf(run: Run?): Run
	return {
		Cleared = if run then table.clone(run.Cleared) else {},
		Away = if run then run.Away else false,
	}
end

function AreaRunService.IsCleared(partyId: number, areaName: string): boolean
	local run = runs[partyId]
	return run ~= nil and run.Cleared[areaName] == true
end

-- The areas the party has cleared on this run. Read only.
function AreaRunService.GetCleared(partyId: number): { [string]: true }
	local run = runs[partyId]
	return if run then run.Cleared else NO_CLEARS
end

function AreaRunService.MarkCleared(partyId: number, areaName: string)
	local run = runOf(partyId)
	if run.Cleared[areaName] then
		return
	end
	run.Cleared[areaName] = true
	run.Away = true
	AreaRunService.Cleared:Fire(partyId, areaName)
end

-- Players being moved somewhere else on their way through the hub (a
-- revive spawns them there, then moves them back to where they fell), who
-- don't count as home meanwhile.
local heldAway: { [Player]: true } = {}

-- While `held`, `player` never counts as home (RespawnService's revives).
function AreaRunService.HoldAway(player: Player, held: boolean)
	heldAway[player] = if held then true else nil
end

-- Alive and standing in the safe zone.
function AreaRunService.IsHome(player: Player): boolean
	if heldAway[player] then
		return false
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
		return false
	end
	for _, box in safeBoxes do
		local offset = box.CFrame:PointToObjectSpace(root.Position)
		if math.abs(offset.X) <= box.Size.X / 2 and math.abs(offset.Y) <= box.Size.Y / 2 and math.abs(offset.Z) <= box.Size.Z / 2 then
			return true
		end
	end
	return false
end

local function resetRun(partyId: number, members: { Player })
	local hadClears = next(runOf(partyId).Cleared) ~= nil
	runs[partyId] = nil
	AreaRunService.Reset:Fire(partyId)
	if hadClears then
		for _, member in members do
			Notify.Send(member, RUN.RESET_KIND, RUN.RESET_TEXT)
		end
	end
end

-- Ends every run whose whole party is home, and forgets runs of parties that
-- no longer exist.
local function checkRuns()
	for partyId, run in runs do
		local members = PartyService.GetMembers(partyId)
		if #members == 0 then
			runs[partyId] = nil
			continue
		end
		if not run.Away then
			continue
		end
		local allHome = true
		for _, member in members do
			if not AreaRunService.IsHome(member) then
				allHome = false
				break
			end
		end
		if allHome then
			resetRun(partyId, members)
		end
	end
end

local function onMemberJoined(_player: Player, party, oldParty)
	local joining = runs[oldParty.Id]
	runs[oldParty.Id] = nil
	local run = runOf(party.Id)
	if joining then
		for areaName in joining.Cleared do
			run.Cleared[areaName] = true
		end
		run.Away = run.Away or joining.Away
	end
	AreaRunService.Merged:Fire(party.Id)
end

local function onMemberLeft(_player: Player, oldParty, newParty)
	if newParty then
		runs[newParty.Id] = copyOf(runs[oldParty.Id])
	end
end

local function onDisbanded(oldParty, members: { Player }, newParties)
	local run = runs[oldParty.Id]
	runs[oldParty.Id] = nil
	for _, member in members do
		runs[newParties[member].Id] = copyOf(run)
	end
end

local function loadSafeZone()
	local zone = Workspace:WaitForChild("Functional"):FindFirstChild(RUN.SAFE_ZONE_NAME)
	if not zone then
		warn(`AreaRunService: Workspace.Functional.{RUN.SAFE_ZONE_NAME} is missing, so runs never reset`)
		return
	end
	local parts = zone:GetDescendants()
	table.insert(parts, zone)
	for _, part in parts do
		if part:IsA("BasePart") then
			table.insert(safeBoxes, { CFrame = part.CFrame, Size = part.Size })
		end
	end
end

-- In Init, so these run before the handlers other services connect in Start:
-- by the time EncounterService reacts to a party change, the runs already
-- match the new parties.
function AreaRunService.Init()
	loadSafeZone()
	PartyService.MemberJoined:Connect(onMemberJoined)
	PartyService.MemberLeft:Connect(onMemberLeft)
	PartyService.Disbanded:Connect(onDisbanded)
end

-- Studio only (CombatDevController's U): every stage but each biome's last
-- counts as cleared on the player's party's run, so every boss can be fought
-- without playing the stages before it. Sent as a party change, so the walls
-- just go, without a toast for each.
local function devOpenBossFights(player: Player)
	local party = PartyService.GetParty(player)
	if not RunService:IsStudio() or not party then
		return
	end
	local cleared = {}
	for _, areaName in AreasConfig.Order do
		if AreasConfig.Items[areaName].Stage < AreasConfig.STAGE_COUNT then
			cleared[areaName] = true
		end
	end
	AreaRunService.SetClearedQuietly(party.Id, cleared, false)
end

-- Test tools (the U key, StageWarpService): the party's run counts
-- `cleared` as cleared, added to what it had, or in its place when
-- `replace`. Sent as a party change, so the walls just go, without a toast
-- or a fresh clear's show for each. A replace starts a new run: the old one
-- ends first, as a reset without its toast (Reset ends the party's fights and
-- opens their unopened cages), so no fight from it is left behind.
function AreaRunService.SetClearedQuietly(partyId: number, cleared: { [string]: true }, replace: boolean)
	if replace and runs[partyId] then
		runs[partyId] = nil
		AreaRunService.Reset:Fire(partyId)
	end
	local run = runOf(partyId)
	for areaName in cleared do
		run.Cleared[areaName] = true
	end
	run.Away = true
	AreaRunService.Merged:Fire(partyId)
end

function AreaRunService.Start(Services)
	Net:Connect(RemoteConfig.Areas.DevOpenBossFights.Name, devOpenBossFights)

	-- Walking into an area is what makes a run worth resetting.
	Services.AreaPresence.Entered:Connect(function(player: Player)
		local party = PartyService.GetParty(player)
		if party then
			runOf(party.Id).Away = true
		end
	end)

	local sinceCheck = 0
	RunService.Heartbeat:Connect(function(dt)
		sinceCheck += dt
		if sinceCheck >= EncounterConfig.PRESENCE_INTERVAL then
			sinceCheck = 0
			checkRuns()
			for _, player in Players:GetPlayers() do
				local home = AreaRunService.IsHome(player)
				if player:GetAttribute(RUN.HOME_ATTRIBUTE) ~= home then
					player:SetAttribute(RUN.HOME_ATTRIBUTE, home)
				end
			end
		end
	end)
end

return AreaRunService
