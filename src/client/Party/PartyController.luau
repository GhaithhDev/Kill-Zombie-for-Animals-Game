--[[
	PartyController

	Drives the party UI, which is authored in Studio:

	  HUD.LeftIcons.Party             opens and closes the panel
	  Main.Frames.Party
	    Header.Main { Count, X }
	    Members.List.MemberTemplate   { Avatar, PlayerName, Leader, KickFrame.Kick }
	    Players.List.PlayerTemplate   { Avatar, PlayerName, InviteFrame.Invite }
	    Players.Empty                 when nobody else is in the server
	    LeaveFrame.Leave, DisbandFrame.Disband
	  Main.Frames.PartyInvite         an invite to answer
	    Header.Main.SecondsLeft, TextLabel, YesFrame.Yes, NOFrame.No

	Every button is a raised one, its label in Main.TextLabel.

	The two row templates are cloned once per player. Parties are read from
	the PartyId / PartyLeader attributes the server puts on every Player.
	Invites that arrive while one is on screen wait their turn.
]]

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

--//Controllers
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local localPlayer = Players.LocalPlayer

local PARTY_ID_ATTRIBUTE = "PartyId"
local LEADER_ATTRIBUTE = "PartyLeader"
local REFRESH_INTERVAL = 1

local PartyController = {}

local function playSound(name: string)
	SoundController.PlayLocalSound(SoundService.SFX:FindFirstChild(name) :: Sound?)
end

local function fill(template: string, values: { [string]: any }): string
	return (string.gsub(template, "{(%w+)}", function(key)
		local value = values[key]
		return if value ~= nil then tostring(value) else nil
	end))
end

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
	local icon = UIRef.Await({ "HUD", "LeftIcons", "Party" }) :: GuiButton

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
	local leaveFrame = panel:WaitForChild("LeaveFrame") :: GuiObject
	local disbandFrame = panel:WaitForChild("DisbandFrame") :: GuiObject

	local inviteHeader = inviteFrame:WaitForChild("Header"):WaitForChild("Main")
	local inviteSeconds = inviteHeader:WaitForChild("SecondsLeft") :: TextLabel
	local inviteText = inviteFrame:WaitForChild("TextLabel") :: TextLabel
	local acceptButton = inviteFrame:WaitForChild("YesFrame"):WaitForChild("Yes") :: GuiButton
	local declineButton = inviteFrame:WaitForChild("NOFrame"):WaitForChild("No") :: GuiButton

	PopupController.Register(panel, closeButton, icon)
	PopupController.Register(inviteFrame, nil, nil, true, nil)

	------------------------------------------------------------------
	-- The panel
	------------------------------------------------------------------

	local rows: { Instance } = {}
	local outgoing: { [string]: number } = {} -- [tostring(userId)] = expiresAt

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

	local function refresh()
		clearRows()
		local party = members()
		local leading = isLeader(localPlayer)
		local full = #party >= PartyConfig.MAX_SIZE
		local now = Workspace:GetServerTimeNow()

		countLabel.Text = fill(PartyConfig.COUNT_TEXT, { count = #party, max = PartyConfig.MAX_SIZE })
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

	-- Invited buttons turn back into Invite when the invite runs out.
	local sinceRefresh = 0
	RunService.Heartbeat:Connect(function(dt)
		sinceRefresh += dt
		if sinceRefresh >= REFRESH_INTERVAL and panel.Visible then
			sinceRefresh = 0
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
