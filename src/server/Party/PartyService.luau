--[[
	PartyService

	Every player is always in exactly one party: a party of one when they join
	the server, and again whenever they leave, are kicked from, or see the end
	of a bigger one. The leader invites players from the same server; an
	invitee who accepts leaves whatever party they're in and joins.

	Clients read parties from two Player attributes, PartyId and PartyLeader:
	everyone sharing a PartyId is in one party. Invites travel by remote.

	Other services follow membership through the signals below, which fire
	after the change is made (EncounterService moves fights between parties on
	them).
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local PartyConfig = require(ReplicatedStorage.Shared.Configs.PartyConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Signal = require(ReplicatedStorage.Shared.Packages.Signal)

--//Modules
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

local PARTY_ID_ATTRIBUTE = "PartyId"
local LEADER_ATTRIBUTE = "PartyLeader"

export type Party = {
	Id: number,
	Leader: Player,
	Members: { Player },
}

type Invite = {
	PartyId: number,
	ExpiresAt: number,
}

local PartyService = {}

-- (player, party, oldParty): player joined party, leaving oldParty (their
-- party of one, which no longer exists).
PartyService.MemberJoined = Signal.new()
-- (player, oldParty, newParty?): player left oldParty for a party of one of
-- their own, or left the server (newParty nil).
PartyService.MemberLeft = Signal.new()
-- (oldParty, members, newParties): oldParty no longer exists; each member is
-- in newParties[member], a party of one.
PartyService.Disbanded = Signal.new()

local parties: { [number]: Party } = {}
local partyOf: { [Player]: Party } = {}
local nextPartyId = 0

-- [invitee][leader]
local invites: { [Player]: { [Player]: Invite } } = {}
-- [leader][invitee] = os.clock() of the last invite
local lastInviteAt: { [Player]: { [Player]: number } } = {}

local function message(key: string, name: string?): string
	local text = PartyConfig.MESSAGES[key]
	if not name then
		return text
	end
	-- A function replacement, so a name is never read as a gsub pattern.
	return (string.gsub(text, "{name}", function()
		return name
	end))
end

local function notifyMembers(party: Party, kind: string, text: string, except: Player?)
	for _, member in party.Members do
		if member ~= except then
			Notify.Send(member, kind, text)
		end
	end
end

local function applyAttributes(party: Party)
	for _, member in party.Members do
		member:SetAttribute(PARTY_ID_ATTRIBUTE, party.Id)
		member:SetAttribute(LEADER_ATTRIBUTE, member == party.Leader)
	end
end

local function createParty(leader: Player): Party
	nextPartyId += 1
	local party: Party = { Id = nextPartyId, Leader = leader, Members = { leader } }
	parties[party.Id] = party
	partyOf[leader] = party
	applyAttributes(party)
	return party
end

------------------------------------------------------------------------
-- Invites
------------------------------------------------------------------------

-- Tells every member of the party who it has invited, for the Invite buttons.
local function sendOutgoing(party: Party)
	local outgoing = {}
	for invitee, byLeader in invites do
		for _, invite in byLeader do
			if invite.PartyId == party.Id then
				outgoing[tostring(invitee.UserId)] = invite.ExpiresAt
			end
		end
	end
	local remote = Net:RemoteEvent(RemoteConfig.Party.OutgoingInvites.Name)
	for _, member in party.Members do
		remote:FireClient(member, outgoing)
	end
end

local function removeInvite(invitee: Player, leader: Player)
	local byLeader = invites[invitee]
	local invite = byLeader and byLeader[leader]
	if not invite then
		return
	end
	byLeader[leader] = nil
	if next(byLeader) == nil then
		invites[invitee] = nil
	end
	Net:RemoteEvent(RemoteConfig.Party.InviteCancelled.Name):FireClient(invitee, leader)

	local party = parties[invite.PartyId]
	if party then
		sendOutgoing(party)
	end
end

-- Drops every invite a party sent, e.g. when its leader changes or it ends.
local function cancelInvitesOf(partyId: number)
	for invitee, byLeader in invites do
		for leader, invite in byLeader do
			if invite.PartyId == partyId then
				removeInvite(invitee, leader)
			end
		end
	end
end

local function onInvite(leader: Player, invitee: any)
	if typeof(invitee) ~= "Instance" or not invitee:IsA("Player") or invitee.Parent ~= Players or invitee == leader then
		return
	end
	local party = partyOf[leader]
	if not party then
		return
	end
	if party.Leader ~= leader then
		Notify.Send(leader, "error", message("NotLeader"))
		return
	end
	if partyOf[invitee] == party then
		Notify.Send(leader, "error", message("AlreadyInParty", invitee.DisplayName))
		return
	end
	if #party.Members >= PartyConfig.MAX_SIZE then
		Notify.Send(leader, "error", message("PartyFull"))
		return
	end

	local sent = lastInviteAt[leader]
	if not sent then
		sent = {}
		lastInviteAt[leader] = sent
	end
	if os.clock() - (sent[invitee] or -math.huge) < PartyConfig.INVITE_COOLDOWN then
		Notify.Send(leader, "error", message("InviteCooldown", invitee.DisplayName))
		return
	end
	sent[invitee] = os.clock()

	local invite: Invite = {
		PartyId = party.Id,
		ExpiresAt = Workspace:GetServerTimeNow() + PartyConfig.INVITE_TIMEOUT,
	}
	invites[invitee] = invites[invitee] or {}
	invites[invitee][leader] = invite

	Net:RemoteEvent(RemoteConfig.Party.InviteReceived.Name):FireClient(invitee, leader, invite.ExpiresAt)
	Notify.Send(leader, "success", message("InviteSent", invitee.DisplayName))
	sendOutgoing(party)

	task.delay(PartyConfig.INVITE_TIMEOUT, function()
		local byLeader = invites[invitee]
		if byLeader and byLeader[leader] == invite then
			removeInvite(invitee, leader)
		end
	end)
end

------------------------------------------------------------------------
-- Leaving and joining
------------------------------------------------------------------------

-- Takes the player out of their party. Unless they're leaving the server,
-- they get a new party of one, which is returned.
local function removeFromParty(player: Player, leavingServer: boolean): Party?
	local party = partyOf[player]
	if not party then
		return nil
	end

	local index = table.find(party.Members, player)
	if index then
		table.remove(party.Members, index)
	end
	partyOf[player] = nil

	if #party.Members == 0 then
		parties[party.Id] = nil
		cancelInvitesOf(party.Id)
	elseif party.Leader == player then
		party.Leader = party.Members[1]
		cancelInvitesOf(party.Id)
		notifyMembers(party, "info", message("NewLeader", party.Leader.DisplayName))
	end
	if parties[party.Id] then
		applyAttributes(party)
		sendOutgoing(party)
	end

	local newParty = if leavingServer then nil else createParty(player)
	PartyService.MemberLeft:Fire(player, party, newParty)
	return newParty
end

local function onRespond(invitee: Player, leader: any, accept: any)
	if typeof(leader) ~= "Instance" or not leader:IsA("Player") or typeof(accept) ~= "boolean" then
		return
	end
	local byLeader = invites[invitee]
	local invite = byLeader and byLeader[leader]
	if not invite then
		if accept then
			Notify.Send(invitee, "error", message("InviteExpired"))
		end
		return
	end
	removeInvite(invitee, leader)

	if not accept then
		if leader.Parent == Players then
			Notify.Send(leader, "info", message("Declined", invitee.DisplayName))
		end
		return
	end

	local party = parties[invite.PartyId]
	if not party or Workspace:GetServerTimeNow() > invite.ExpiresAt then
		Notify.Send(invitee, "error", message("InviteExpired"))
		return
	end
	if partyOf[invitee] == party then
		return
	end
	if #party.Members >= PartyConfig.MAX_SIZE then
		Notify.Send(invitee, "error", message("TargetPartyFull"))
		return
	end

	-- Leave a bigger party first, the same way the Leave button would.
	local current = partyOf[invitee]
	if current and #current.Members > 1 then
		notifyMembers(current, "info", message("Left", invitee.DisplayName), invitee)
		removeFromParty(invitee, false)
	end

	local oldParty = partyOf[invitee] :: Party
	parties[oldParty.Id] = nil
	cancelInvitesOf(oldParty.Id)

	table.insert(party.Members, invitee)
	partyOf[invitee] = party
	applyAttributes(party)
	sendOutgoing(party)

	Notify.Send(invitee, "success", message("YouJoined", party.Leader.DisplayName))
	notifyMembers(party, "success", message("Joined", invitee.DisplayName), invitee)
	PartyService.MemberJoined:Fire(invitee, party, oldParty)
end

local function onLeave(player: Player)
	local party = partyOf[player]
	if not party or #party.Members <= 1 then
		return
	end
	notifyMembers(party, "info", message("Left", player.DisplayName), player)
	removeFromParty(player, false)
	Notify.Send(player, "info", message("YouLeft"))
end

local function onKick(leader: Player, target: any)
	local party = partyOf[leader]
	if typeof(target) ~= "Instance" or not party or partyOf[target] ~= party or target == leader then
		return
	end
	if party.Leader ~= leader then
		Notify.Send(leader, "error", message("NotLeader"))
		return
	end
	removeFromParty(target, false)
	Notify.Send(target, "error", message("YouWereKicked"))
	notifyMembers(party, "info", message("Kicked", target.DisplayName))
end

local function onDisband(leader: Player)
	local party = partyOf[leader]
	if not party or #party.Members <= 1 then
		return
	end
	if party.Leader ~= leader then
		Notify.Send(leader, "error", message("NotLeader"))
		return
	end

	parties[party.Id] = nil
	cancelInvitesOf(party.Id)
	local members = table.clone(party.Members)
	local newParties = {}
	for _, member in members do
		partyOf[member] = nil
		newParties[member] = createParty(member)
		Notify.Send(member, "info", message("Disbanded"))
	end
	PartyService.Disbanded:Fire(party, members, newParties)
end

------------------------------------------------------------------------
-- Public
------------------------------------------------------------------------

function PartyService.GetParty(player: Player): Party?
	return partyOf[player]
end

function PartyService.GetById(partyId: number): Party?
	return parties[partyId]
end

-- The members of the party with this id, or none if it no longer exists.
function PartyService.GetMembers(partyId: number): { Player }
	local party = parties[partyId]
	return if party then party.Members else {}
end

function PartyService.Start()
	Net:Connect(RemoteConfig.Party.Invite.Name, onInvite)
	Net:Connect(RemoteConfig.Party.Respond.Name, onRespond)
	Net:Connect(RemoteConfig.Party.Leave.Name, onLeave)
	Net:Connect(RemoteConfig.Party.Kick.Name, onKick)
	Net:Connect(RemoteConfig.Party.Disband.Name, onDisband)

	Players.PlayerAdded:Connect(createParty)
	for _, player in Players:GetPlayers() do
		if not partyOf[player] then
			createParty(player)
		end
	end

	Players.PlayerRemoving:Connect(function(player)
		for leader in invites[player] or {} do
			removeInvite(player, leader)
		end
		invites[player] = nil
		lastInviteAt[player] = nil
		for _, sent in lastInviteAt do
			sent[player] = nil
		end

		local party = partyOf[player]
		if party and #party.Members > 1 then
			notifyMembers(party, "info", message("Left", player.DisplayName), player)
		end
		removeFromParty(player, true)
	end)
end

return PartyService
