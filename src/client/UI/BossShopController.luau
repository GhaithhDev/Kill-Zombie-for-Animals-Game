--[[
	BossShopController

	The Boss Shop (Main.Frames.BossShop; it opens from the hub stand
	Workspace.Functional.OpenFrames.BossShop through PopupController). Builds
	a section per BossShopConfig section, a card per item: its name, the
	animal spinning (ViewportPreview) or the item's picture, its info line,
	and a raised Buy button with its price in Boss Tokens, green while the
	player can afford it (RaisedButton). Featured items are outlined in gold.
	The header shows the player's tokens. Buying asks the server
	(BossShop.Buy), which takes the tokens and pays the reward.

	Reads from StarterGui.Main.Frames.BossShop (Studio):
	  Header.Main.Balance.Amount
	  List { BossShopSection { Title, Cards }, BossShopEntry { Content {
	         ItemName, Preview, Icon, InfoPill.Info, Buy, Stroke,
	         FeaturedStroke, OwnedLabel } } }
	BossShopSection and BossShopEntry are hidden templates, cloned per
	section and item.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local BossShopConfig = require(ReplicatedStorage.Shared.Configs.BossShopConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local ViewportPreview = require(ReplicatedStorage.Shared.Packages.ViewportPreview)

--//Controllers
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)
local RaisedButton = require(script.Parent.RaisedButton)
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local UIRef = require(script.Parent.UIRef)

local AnimalModels = ReplicatedStorage.Shared.Assets.Animals

local BossShopController = {}

type Card = { Item: BossShopConfig.Item, Buy: GuiButton }

local cards: { Card } = {}
local tokens = 0
local buying = false

local function refreshAffordable()
	for _, card in cards do
		RaisedButton.SetReady(card.Buy, tokens >= card.Item.Price)
	end
end

local function buy(item: BossShopConfig.Item)
	if buying then
		return
	end
	-- Asked even when short, so the server's toast says why.
	buying = true
	local called, ok = pcall(Net.Invoke, Net, RemoteConfig.BossShop.Buy.Name, item.Id)
	buying = false
	SoundController.PlayLocalSound(if called and ok then BossShopConfig.BUY_SOUND else BossShopConfig.DENIED_SOUND)
end

-- The card's picture: the animal (a set one) spinning, else the item's image.
local function showPicture(content: Instance, item: BossShopConfig.Item)
	local preview = content:FindFirstChild("Preview") :: ViewportFrame?
	local icon = content:FindFirstChild("Icon") :: ImageLabel?
	local reward = item.Reward
	local model = reward.Type == "Pet" and AnimalModels:FindFirstChild(reward.Name) :: Model?
	if model and preview then
		preview.Visible = true
		if icon then
			icon.Visible = false
		end
		ViewportPreview.Show(preview, model)
		return
	end
	if preview then
		preview.Visible = false
	end
	if icon then
		icon.Visible = true
		icon.Image = item.Image or BossShopConfig.CURRENCY_ICON
	end
end

local function buildCard(template: Frame, parent: Instance, item: BossShopConfig.Item, order: number)
	local card = template:Clone()
	card.Name = item.Id
	card.LayoutOrder = order
	card.Visible = true
	local content = card:WaitForChild("Content")
	;(content:WaitForChild("ItemName") :: TextLabel).Text = item.Name
	local info = content:FindFirstChild("InfoPill")
	local infoLabel = info and info:FindFirstChild("Info") :: TextLabel?
	if infoLabel then
		infoLabel.Text = item.Info
	end
	local owned = content:FindFirstChild("OwnedLabel") :: GuiObject?
	if owned then
		owned.Visible = false
	end
	local featured = content:FindFirstChild("FeaturedStroke") :: UIStroke?
	if featured then
		featured.Enabled = item.Featured == true
	end
	local buyButton = content:WaitForChild("Buy") :: GuiButton
	buyButton.Visible = true
	RaisedButton.SetText(buyButton, NumberFormat.Format(item.Price))
	buyButton.Activated:Connect(function()
		buy(item)
	end)
	card.Parent = parent
	showPicture(content, item)
	table.insert(cards, { Item = item, Buy = buyButton })
end

local function build(shop: Frame)
	local list = shop:WaitForChild("List")
	local sectionTemplate = list:WaitForChild("BossShopSection") :: Frame
	local entryTemplate = list:WaitForChild("BossShopEntry") :: Frame
	sectionTemplate.Visible = false
	entryTemplate.Visible = false
	for index, section in BossShopConfig.Sections do
		local frame = sectionTemplate:Clone()
		frame.Name = `Section{index}`
		frame.LayoutOrder = index
		frame.Visible = true
		;(frame:WaitForChild("Title") :: TextLabel).Text = section.Title
		local cardsFrame = frame:WaitForChild("Cards")
		frame.Parent = list
		for order, item in section.Items do
			buildCard(entryTemplate, cardsFrame, item, order)
		end
	end
end

function BossShopController.Start()
	UIRef.OnReady({ "Main", "Frames", "BossShop" }, function(resolved)
		local shop = resolved :: Frame
		build(shop)
		local balance = shop:WaitForChild("Header"):WaitForChild("Main"):WaitForChild("Balance")
		local balanceAmount = balance:WaitForChild("Amount") :: TextLabel
		PlayerDataClient.Observe(BossShopConfig.DATA_KEY, function(value)
			tokens = tonumber(value) or 0
			balanceAmount.Text = NumberFormat.Format(tokens)
			refreshAffordable()
		end)
		refreshAffordable()
	end)
end

return BossShopController
