--[[
	PartyController

	Drives the party UI, which is authored in Studio:

	  HUD.PartyBar { Count, Luck, SlotTemplate { Avatar, Plus } }
	                                  "1/4", the party's cage luck ("+30% Luck",
	                                  hidden alone) and one round slot per place
	                                  in the party: a member's headshot (you
	                                  first), or a + for a free place. Every slot
	                                  opens and closes the panel.
	  Main.Frames.Party
	    Header.Main { Count, X }
	    Members.List.MemberTemplate   { Avatar, PlayerName, Leader, KickFrame.Kick }
	    Members.List.OpenSlotTemplate { Invite, Hovered }  a free place (tagged
	                                  HoverButton): its see-through Invite button
	                                  opens Roblox's invite-friends prompt
	                                  (GameInvite; only to the game, not the
	                                  party), or says why it can't
	    Players.List.PlayerTemplate   { Avatar, PlayerName, InviteFrame.Invite }
	    Players.Empty                 when nobody else is in the server
	    Players.InviteFriendsFrame.InviteFriends  "Invite your friends", the same
	                                  prompt as an open slot
	    LeaveFrame.Leave, DisbandFrame.Disband
	  Main.Frames.PartyInvite         an invite to answer
	    Header.Main.SecondsLeft, TextLabel, YesFrame.Yes, NOFrame.No

	Every button is a raised one, its label in Main.TextLabel.

	The two row templates are cloned once per player. Parties are read from
	the PartyId / PartyLeader attributes the server puts on every Player.
	Invites that arrive while one is on screen wait their turn.
]]

--// Need to review to make sure it uses best practices and works as intended
--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

--//Configs
local PartyConfig = require(ReplicatedStorage.Shared.Configs.PartyConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Signal = require(ReplicatedStorage.Shared.Packages.Signal)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Controllers
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local GameInvite = require(script.Parent.Parent.UI.GameInvite)
local NotificationController = require(script.Parent.Parent.UI.NotificationController)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local localPlayer = Players.LocalPlayer

local PARTY_ID_ATTRIBUTE = "PartyId"
local LEADER_ATTRIBUTE = "PartyLeader"

local PartyController = {}

local function playSound(name: string)
	SoundController.PlayLocalSound(SoundService.SFX:FindFirstChild(name) :: Sound?)
end

-- Roblox's invite-friends prompt (only to the game, not the party), or a
-- toast saying why it can't open.
local function inviteFriends()
	playSound(PartyConfig.BUTTON_SOUND)
	if not GameInvite.Prompt() then
		NotificationController.Show("error", PartyConfig.CANT_INVITE_TEXT)
	end
end

local fill = TextTemplate.Fill

local function headshot(player: Player): string
	return `rbxthumb://type=AvatarHeadShot&id={player.UserId}&w=150&h=150`
end

local function partyOf(player: Player): number?
	return player:GetAttribute(PARTY_ID_ATTRIBUTE)
end

local function isLeader(player: Player): boolean
	return player:GetAttribute(LEADER_ATTRIBUTE) == true
end

function PartyController.Start(Controllers)
	local PopupController = Controllers.PopupController

	local frames = UIRef.Await({ "Main", "Frames" })
	local panel = frames:WaitForChild("Party") :: Frame
	local inviteFrame = frames:WaitForChild("PartyInvite") :: Frame
	local bar = UIRef.Await({ "HUD", "PartyBar" }) :: Frame
	local barCount = bar:WaitForChild("Count") :: TextLabel
	local slotTemplate = bar:WaitForChild("SlotTemplate") :: GuiButton
	local luckLabel = bar:FindFirstChild("Luck") :: TextLabel?

	-- The raised headers and buttons keep their labels inside a Main frame.
	local header = panel:WaitForChild("Header"):WaitForChild("Main")
	local countLabel = header:WaitForChild("Count") :: TextLabel
	local closeButton = header:WaitForChild("X") :: GuiButton
	local memberList = panel:WaitForChild("Members"):WaitForChild("List")
	local memberTemplate = memberList:WaitForChild("MemberTemplate") :: Frame
	local playersColumn = panel:WaitForChild("Players")
	local playerList = playersColumn:WaitForChild("List")
	local playerTemplate = playerList:WaitForChild("PlayerTemplate") :: Frame
	local emptyLabel = playersColumn:WaitForChild("Empty") :: TextLabel
	local inviteFriendsButton = playersColumn:WaitForChild("InviteFriendsFrame"):WaitForChild("InviteFriends") :: GuiButton
	inviteFriendsButton.Activated:Connect(inviteFriends)
	local leaveFrame = panel:WaitForChild("LeaveFrame") :: GuiObject
	local disbandFrame = panel:WaitForChild("DisbandFrame") :: GuiObject

	local inviteHeader = inviteFrame:WaitForChild("Header"):WaitForChild("Main")
	local inviteSeconds = inviteHeader:WaitForChild("SecondsLeft") :: TextLabel
	local inviteText = inviteFrame:WaitForChild("TextLabel") :: TextLabel
	local acceptButton = inviteFrame:WaitForChild("YesFrame"):WaitForChild("Yes") :: GuiButton
	local declineButton = inviteFrame:WaitForChild("NOFrame"):WaitForChild("No") :: GuiButton

	-- Every slot toggles the panel, but PopupController takes one toggle per
	-- frame, so the slots share one signal.
	local toggleSignal = Signal.new()
	PopupController.Register(panel, closeButton, nil, nil, toggleSignal)

	local slots: { GuiButton } = {}
	for index = 1, PartyConfig.MAX_SIZE do
		local slot = slotTemplate:Clone()
		slot.Name = `Slot{index}`
		slot.LayoutOrder = index
		slot.Visible = true
		slot.Activated:Connect(function()
			toggleSignal:Fire()
		end)
		slot.Parent = bar
		slots[index] = slot
	end
	PopupController.Register(inviteFrame, nil, nil, true, nil)

	------------------------------------------------------------------
	-- The panel
	------------------------------------------------------------------

	local rows: { Instance } = {}
	local outgoing: { [string]: number } = {} -- [tostring(userId)] = expiresAt
	-- When the soonest outgoing invite runs out (server time), so its Invited
	-- button turns back into Invite then; math.huge with none out.
	local nextExpiry = math.huge

	local function clearRows()
		for _, row in rows do
			row:Destroy()
		end
		table.clear(rows)
	end

	local function members(): { Player }
		local partyId = partyOf(localPlayer)
		local list = {}
		for _, player in Players:GetPlayers() do
			if partyId and partyOf(player) == partyId then
				table.insert(list, player)
			end
		end
		table.sort(list, function(a, b)
			if isLeader(a) ~= isLeader(b) then
				return isLeader(a)
			end
			return a.DisplayName < b.DisplayName
		end)
		return list
	end

	-- You first, then the rest in the panel's order.
	local function refreshBar(party: { Player })
		-- Empty until PartyId replicates, so the slots agree with the count.
		local ordered = if #party > 0 then { localPlayer } else {}
		for _, member in party do
			if member ~= localPlayer then
				table.insert(ordered, member)
			end
		end
		for index, slot in slots do
			local member = ordered[index]
			local avatar = slot:FindFirstChild("Avatar") :: ImageLabel
			avatar.Image = if member then headshot(member) else ""
			local plus = slot:FindFirstChild("Plus") :: TextLabel
			avatar.Visible = member ~= nil
			plus.Visible = member == nil
		end
		if luckLabel then
			local percent = PartyConfig.LuckPercent(#ordered)
			luckLabel.Visible = percent > 0
			luckLabel.Text = fill(PartyConfig.LUCK_TEXT, { percent = percent })
		end
	end

	local function refresh()
		clearRows()
		local party = members()
		local leading = isLeader(localPlayer)
		local full = #party >= PartyConfig.MAX_SIZE
		local now = Workspace:GetServerTimeNow()

		nextExpiry = math.huge
		for _, expiresAt in outgoing do
			if expiresAt > now then
				nextExpiry = math.min(nextExpiry, expiresAt)
			end
		end

		local countText = fill(PartyConfig.COUNT_TEXT, { count = #party, max = PartyConfig.MAX_SIZE })
		countLabel.Text = countText
		barCount.Text = countText
		refreshBar(party)
		leaveFrame.Visible = #party > 1
		disbandFrame.Visible = leading and #party > 1

		for order, member in party do
			local row = memberTemplate:Clone()
			row.Name = `Member_{member.UserId}`
			row.LayoutOrder = order
			row.Visible = true
			row.Avatar.Image = headshot(member)
			row.PlayerName.Text = member.DisplayName
			row.Leader.Visible = isLeader(member)
			row.KickFrame.Visible = leading and member ~= localPlayer
			row.KickFrame.Kick.Activated:Connect(function()
				playSound(PartyConfig.BUTTON_SOUND)
				Net:RemoteEvent(RemoteConfig.Party.Kick.Name):FireServer(member)
			end)
			row.Parent = memberList
			table.insert(rows, row)
		end

		for order = #party + 1, PartyConfig.MAX_SIZE do
			local slot = memberList.OpenSlotTemplate:Clone()
			slot.LayoutOrder = order
			slot.Visible = true
			slot.Invite.Activated:Connect(inviteFriends)
			slot.Parent = memberList
			table.insert(rows, slot)
		end

		local others = 0
		for _, player in Players:GetPlayers() do
			if table.find(party, player) or player == localPlayer then
				continue
			end
			others += 1
			local invited = (outgoing[tostring(player.UserId)] or 0) > now

			local row = playerTemplate:Clone()
			row.Name = `Player_{player.UserId}`
			row.LayoutOrder = others
			row.Visible = true
			row.Avatar.Image = headshot(player)
			row.PlayerName.Text = player.DisplayName
			row.InviteFrame.Visible = leading and not full
			local button = row.InviteFrame.Invite
			button.Main.TextLabel.Text = if invited then PartyConfig.INVITED_TEXT else PartyConfig.INVITE_BUTTON_TEXT
			button.Activated:Connect(function()
				if invited then
					return
				end
				playSound(PartyConfig.BUTTON_SOUND)
				Net:RemoteEvent(RemoteConfig.Party.Invite.Name):FireServer(player)
			end)
			row.Parent = playerList
			table.insert(rows, row)
		end
		emptyLabel.Visible = others == 0
	end

	local function watch(player: Player)
		player:GetAttributeChangedSignal(PARTY_ID_ATTRIBUTE):Connect(refresh)
		player:GetAttributeChangedSignal(LEADER_ATTRIBUTE):Connect(refresh)
	end
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerAdded:Connect(function(player)
		watch(player)
		refresh()
	end)
	Players.PlayerRemoving:Connect(function()
		task.defer(refresh)
	end)

	Net:Connect(RemoteConfig.Party.OutgoingInvites.Name, function(list)
		outgoing = list
		refresh()
	end)

	leaveFrame:WaitForChild("Leave").Activated:Connect(function()
		playSound(PartyConfig.BUTTON_SOUND)
		Net:RemoteEvent(RemoteConfig.Party.Leave.Name):FireServer()
	end)
	disbandFrame:WaitForChild("Disband").Activated:Connect(function()
		playSound(PartyConfig.BUTTON_SOUND)
		Net:RemoteEvent(RemoteConfig.Party.Disband.Name):FireServer()
	end)

	-- Invited buttons turn back into Invite when the invite runs out. Only
	-- then: rebuilding the rows on a timer reset every row's hover.
	RunService.Heartbeat:Connect(function()
		if panel.Visible and Workspace:GetServerTimeNow() >= nextExpiry then
			refresh()
		end
	end)

	------------------------------------------------------------------
	-- Invites to answer
	------------------------------------------------------------------

	local queue: { { Leader: Player, ExpiresAt: number } } = {}
	local showing = nil

	local function removeFromQueue(leader: Player)
		for i, invite in queue do
			if invite.Leader == leader then
				table.remove(queue, i)
				return
			end
		end
	end

	local function showNext()
		local now = Workspace:GetServerTimeNow()
		while queue[1] and (queue[1].ExpiresAt <= now or queue[1].Leader.Parent ~= Players) do
			table.remove(queue, 1)
		end
		showing = queue[1]
		if not showing then
			PopupController.Close(inviteFrame)
			return
		end
		inviteText.Text = fill(PartyConfig.INVITE_TEXT, { name = showing.Leader.DisplayName })
		PopupController.Open(inviteFrame)
	end

	local function answer(accept: boolean)
		local invite = showing
		if not invite then
			return
		end
		playSound(PartyConfig.BUTTON_SOUND)
		removeFromQueue(invite.Leader)
		Net:RemoteEvent(RemoteConfig.Party.Respond.Name):FireServer(invite.Leader, accept)
		showNext()
	end

	acceptButton.Activated:Connect(function()
		answer(true)
	end)
	declineButton.Activated:Connect(function()
		answer(false)
	end)

	Net:Connect(RemoteConfig.Party.InviteReceived.Name, function(leader: Player, expiresAt: number)
		removeFromQueue(leader)
		table.insert(queue, { Leader = leader, ExpiresAt = expiresAt })
		playSound(PartyConfig.INVITE_SOUND)
		if not showing then
			showNext()
		end
	end)

	Net:Connect(RemoteConfig.Party.InviteCancelled.Name, function(leader: Player)
		removeFromQueue(leader)
		if showing and showing.Leader == leader then
			showNext()
		end
	end)

	RunService.Heartbeat:Connect(function()
		if not showing then
			return
		end
		local left = showing.ExpiresAt - Workspace:GetServerTimeNow()
		if left <= 0 then
			removeFromQueue(showing.Leader)
			showNext()
			return
		end
		inviteSeconds.Text = `[{math.ceil(left)}s]`
	end)

	refresh()
end

return PartyController
