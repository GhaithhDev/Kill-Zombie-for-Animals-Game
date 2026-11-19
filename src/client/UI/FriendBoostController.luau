--[[
	FriendBoostController

	HUD.FriendBoost: shows the Cash boost the local player's friends in this server
	are giving (PlayerData.FriendBoostPercent, owned by FriendBoostService), and its
	Invite button opens Roblox's invite-friends prompt so there are more of them.
	  Boost     "+<percent>%"
	  Invite    opens the invite prompt
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")

--//Configs
local FriendBoostConfig = require(ReplicatedStorage.Shared.Configs.FriendBoostConfig)

--//Controllers
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)
local UIRef = require(script.Parent.UIRef)

local localPlayer = Players.LocalPlayer

local FriendBoostController = {}

local label: TextLabel? = nil
local percent = 0

local function Refresh()
	if label then
		label.Text = FriendBoostConfig.FormatText(percent)
	end
end

-- Both calls can fail (a web hiccup, or invites unavailable for this account),
-- and a failed prompt should just do nothing rather than error the click.
local function PromptInvite()
	local ok, canInvite = pcall(SocialService.CanSendGameInviteAsync, SocialService, localPlayer)
	if ok and canInvite then
		pcall(SocialService.PromptGameInvite, SocialService, localPlayer)
	end
end

function FriendBoostController.Start()
	PlayerDataClient.Observe(FriendBoostConfig.PercentValueName, function(value)
		percent = if typeof(value) == "number" then value else 0
		Refresh()
	end)

	UIRef.OnReady({ "HUD", "FriendBoost" }, function(frame)
		label = frame:WaitForChild("Boost") :: TextLabel
		local invite = frame:WaitForChild("Invite") :: GuiButton
		invite.Activated:Connect(PromptInvite)
		Refresh()
	end)
end

return FriendBoostController
