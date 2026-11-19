--!strict
--[[
	ShopGiftController

	The gift picker for the Robux shop. Each giftable shop tile has a Gift
	button (ShopController calls OpenFor with its gift id); the picker lists
	everyone else in the server with their headshot and a GIFT button.
	Pressing GIFT asks ShopGiftService, which checks they don't own it already
	and prompts the purchase; the picker closes once the server says the gift
	went through.

	Reads from Main.Frames.GiftShop (Studio): Header.Main{Title, X}, List (a
	ScrollingFrame) holding the hidden PlayerTemplate{Avatar, PlayerName,
	Send}, and Empty (shown when nobody else is here).
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local ShopGiftConfig = require(ReplicatedStorage.Shared.Configs.ShopGiftConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

--//Controllers
local PopupController = require(script.Parent.Parent.UI.PopupController)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local localPlayer = Players.LocalPlayer

local ShopGiftController = {}

type Ui = {
	Frame: Frame,
	Title: TextLabel,
	List: ScrollingFrame,
	Template: GuiObject,
	Empty: TextLabel,
}

local ui: Ui? = nil
local openGiftId: string? = nil
local rows = Trove.new()

local function buttonText(button: GuiButton, text: string)
	local main = button:FindFirstChild("Main")
	local label = main and main:FindFirstChildWhichIsA("TextLabel") or button:FindFirstChildWhichIsA("TextLabel")
	if label then
		(label :: TextLabel).Text = text
	end
end

local function addRow(current: Ui, player: Player, order: number)
	local row = rows:Add(current.Template:Clone())
	row.Name = `Player_{player.UserId}`
	row.LayoutOrder = order
	row.Visible = true
	local nameLabel = row:FindFirstChild("PlayerName", true)
	if nameLabel and nameLabel:IsA("TextLabel") then
		nameLabel.Text = player.DisplayName
	end
	local avatar = row:FindFirstChild("Avatar", true)
	if avatar and avatar:IsA("ImageLabel") then
		task.spawn(function()
			local ok, image = pcall(Players.GetUserThumbnailAsync, Players, player.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
			if ok and avatar.Parent then
				avatar.Image = image
			end
		end)
	end
	local send = row:FindFirstChild("Send", true)
	if send and send:IsA("GuiButton") then
		buttonText(send, ShopGiftConfig.TEXT.SEND)
		send.Activated:Connect(function()
			if openGiftId then
				Net:RemoteEvent(RemoteConfig.ShopGift.Send.Name):FireServer(openGiftId, player.UserId)
			end
		end)
	end
	row.Parent = current.List
end

local function refresh()
	local current = ui
	local giftId = openGiftId
	if not (current and giftId) then
		return
	end
	rows:Clean()
	local count = 0
	for _, player in Players:GetPlayers() do
		if player ~= localPlayer then
			count += 1
			addRow(current, player, count)
		end
	end
	current.Empty.Text = ShopGiftConfig.TEXT.EMPTY
	current.Empty.Visible = count == 0
end

-- Opens the picker for a gift id from ShopGiftConfig.Items.
function ShopGiftController.OpenFor(giftId: string)
	local current = ui
	local item = ShopGiftConfig.Items[giftId]
	if not (current and item) then
		return
	end
	openGiftId = giftId
	current.Title.Text = TextTemplate.Fill(ShopGiftConfig.TEXT.TITLE, { item = item.Name })
	refresh()
	PopupController.Open(current.Frame)
end

local function hook(frame: Instance)
	local headerMain = frame:WaitForChild("Header"):WaitForChild("Main")
	local list = frame:WaitForChild("List") :: ScrollingFrame
	local template = list:WaitForChild("PlayerTemplate") :: GuiObject
	template.Visible = false
	ui = {
		Frame = frame :: Frame,
		Title = headerMain:WaitForChild("Title") :: TextLabel,
		List = list,
		Template = template,
		Empty = frame:WaitForChild("Empty") :: TextLabel,
	}
	PopupController.Register(frame, headerMain:WaitForChild("X") :: GuiButton)
	;(frame :: Frame):GetPropertyChangedSignal("Visible"):Connect(function()
		if not (frame :: Frame).Visible then
			openGiftId = nil
			rows:Clean()
		end
	end)
end

function ShopGiftController.Start()
	UIRef.OnReady({ "Main", "Frames", "GiftShop" }, hook)
	-- Someone joining or leaving while it's open.
	Players.PlayerAdded:Connect(refresh)
	Players.PlayerRemoving:Connect(function()
		task.defer(refresh)
	end)
	Net:Connect(RemoteConfig.ShopGift.Sent.Name, function()
		if ui and ui.Frame.Visible then
			PopupController.Close(ui.Frame)
		end
	end)
end

return ShopGiftController
