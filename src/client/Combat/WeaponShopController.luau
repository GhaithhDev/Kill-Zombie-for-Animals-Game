--[[
	WeaponShopController

	Main.Frames.WeaponShop: every weapon on the ladder as a tall card in a
	sideways-scrolling strip, in WeaponsConfig.Order (weakest first). Built
	from Throw Food for Animals' Food Shop frame and controller. Opening it
	scrolls to the next weapon to buy (or the one in hand once everything is
	owned), or, through ShowWeapon (the "New Weapon!" popup's button), to that
	weapon.

	It opens from the HUD icon (the frame's ToggleButton ObjectValue points at
	HUD.LeftIcons.Weapons; CloseButton at its Header X, both wired by
	PopupController), or by walking into the stand at the weapon pads
	(Workspace.Functional.OpenFrames.WeaponShop).

	A card is a clone of the hidden List.WeaponCard template. What it shows
	sits in its Content frame (the List's UIListLayout owns the card's own
	layout):
	  WeaponName       TextLabel
	  Preview          ViewportFrame: the weapon, spinning while the shop is open
	  Icon             ImageLabel for the matching shop artwork
	  PowerPill.Power  its damage per second (WeaponStats.DamagePerSecond)
	  Buy              the raised two-look Cash button (RaisedButton): the price
	                   while not owned (green when affordable), EQUIP once owned;
	                   hidden on the one in hand
	  EquippedLabel    shown in Buy's place on the one in hand
	  Stroke,          the card's outline, swapped for the gold EquippedStroke
	  EquippedStroke   on the one in hand
	  UIGradient       the card's background, coloured by the weapon's Rarity
	                   (WeaponShopConfig.CARD.RARITIES); PowerPill darkens to match

	Buying goes through WeaponLadderClient.Buy, which plays the reveal, so the
	shop closes first; equipping goes through WeaponLadderClient.Equip.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local WeaponShopConfig = require(ReplicatedStorage.Shared.Configs.WeaponShopConfig)
local WeaponsConfig = require(ReplicatedStorage.Shared.Configs.WeaponsConfig)

--//Packages
local GuiScrollUtils = require(ReplicatedStorage.Shared.Packages.GuiScrollUtils)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)
local ViewportPreview = require(ReplicatedStorage.Shared.Packages.ViewportPreview)

--//Combat
local WeaponStats = require(ReplicatedStorage.Shared.Combat.WeaponStats)

--//Controllers
local PopupController = require(script.Parent.Parent.UI.PopupController)
local RaisedButton = require(script.Parent.Parent.UI.RaisedButton)
local UIRef = require(script.Parent.Parent.UI.UIRef)
local WeaponLadderClient = require(script.Parent.WeaponLadderClient)

local LocalPlayer = Players.LocalPlayer

local CARD = WeaponShopConfig.CARD

local WeaponShopController = {}

local frame: Frame? = nil
local list: ScrollingFrame
local layout: UIListLayout
local padding: UIPadding
local cards: { [string]: GuiObject } = {}
-- The cards' weapon models, and the stops for their spins while the shop is open.
local previewModels: { Model } = {}
local stopSpins: { () -> () } = {}
local busy = false
-- The weapon ShowWeapon asked the next opening to scroll to.
local focusWeapon: string? = nil

local function Content(card: Instance): Instance
	return card:FindFirstChild("Content") or card
end

local function SetText(card: Instance, name: string, text: string)
	local label = Content(card):FindFirstChild(name, true)
	if label and label:IsA("TextLabel") then
		label.Text = text
	end
end

local function GetBuyButton(card: Instance?): GuiButton?
	local button = card and Content(card):FindFirstChild("Buy")
	return if button and button:IsA("GuiButton") then button else nil
end

-- The gold outline and the "Equipped" label on the one in hand; the plain
-- outline and the button everywhere else.
local function SetEquippedLook(card: Instance, button: GuiButton, equipped: boolean)
	local plain = Content(card):FindFirstChild("Stroke")
	local gold = Content(card):FindFirstChild("EquippedStroke")
	if plain and plain:IsA("UIStroke") and gold and gold:IsA("UIStroke") then
		plain.Enabled = not equipped
		gold.Enabled = equipped
	end
	button.Visible = not equipped
	local label = Content(card):FindFirstChild("EquippedLabel")
	if label and label:IsA("GuiObject") then
		label.Visible = equipped
	end
end

local function RefreshCard(weaponId: string, card: GuiObject)
	local button = GetBuyButton(card)
	if not button then
		return
	end
	local equipped = weaponId == WeaponLadderClient.GetEquipped()
	SetEquippedLook(card, button, equipped)
	if equipped then
		return
	elseif WeaponLadderClient.Owns(weaponId) then
		RaisedButton.SetText(button, CARD.EQUIP_TEXT)
		RaisedButton.SetReady(button, true)
	else
		local price = WeaponsConfig.Items[weaponId].Price
		RaisedButton.SetText(button, if busy then CARD.BUYING_TEXT else TextTemplate.Fill(CARD.PRICE_TEXT, {
			price = NumberFormat.Format(price),
		}))
		RaisedButton.SetReady(button, RaisedButton.CanAfford(price))
	end
end

local function Refresh()
	for weaponId, card in cards do
		RefreshCard(weaponId, card)
	end
end

local function OnCardClicked(weaponId: string)
	if busy or weaponId == WeaponLadderClient.GetEquipped() then
		return
	end
	if WeaponLadderClient.Owns(weaponId) then
		WeaponLadderClient.Equip(weaponId)
		return
	end
	busy = true
	Refresh()
	-- The reveal takes the screen, so the shop gets out of its way first.
	if RaisedButton.CanAfford(WeaponsConfig.Items[weaponId].Price) and frame then
		PopupController.Close(frame)
	end
	-- A server error rethrown here mustn't leave every card stuck on "...".
	local ok, err = pcall(WeaponLadderClient.Buy, weaponId)
	busy = false
	Refresh()
	if not ok then
		warn(`WeaponShopController: buying {weaponId} failed: {err}`)
	end
end

-- Sizes the strip to its cards: gaps in pixels from the visible width, and the
-- canvas set to what the layout takes (AutomaticCanvasSize ignores the cards'
-- aspect-ratio width).
local function FitStrip()
	local window = list.AbsoluteWindowSize.X
	local edge = math.floor(window * CARD.STRIP_EDGE)
	layout.Padding = UDim.new(0, math.floor(window * CARD.CARD_GAP))
	padding.PaddingLeft = UDim.new(0, edge)
	padding.PaddingRight = UDim.new(0, edge)
	list.CanvasSize = UDim2.fromOffset(layout.AbsoluteContentSize.X + edge * 2, 0)
end

-- The weapon ShowWeapon asked for, else the next one to buy, else the one in hand.
local function WeaponToShow(): string
	local focused = focusWeapon
	focusWeapon = nil
	return focused or WeaponLadderClient.GetNext() or WeaponLadderClient.GetEquipped()
end

local function ScrollToShown()
	local card = cards[WeaponToShow()]
	if card then
		GuiScrollUtils.ScrollTo(list, card)
	end
end

-- Only while the shop is open: a hidden viewport still re-renders every model
-- that moves.
local function SetSpinning(spinning: boolean)
	for _, stop in stopSpins do
		stop()
	end
	table.clear(stopSpins)
	if spinning then
		for _, model in previewModels do
			table.insert(stopSpins, ViewportPreview.Spin(model, CARD.SPIN_SPEED))
		end
	end
end

-- The card's background gradient and DPS pill in the weapon's rarity colours.
local function PaintRarity(card: GuiObject, weaponId: string)
	local rarity = WeaponsConfig.Items[weaponId].Rarity
	local colors = CARD.RARITIES[rarity]
	if not colors then
		warn(`WeaponShopController: {weaponId}'s rarity "{rarity}" has no colours in WeaponShopConfig.CARD.RARITIES`)
		return
	end
	local content = Content(card)
	local gradient = content:FindFirstChildOfClass("UIGradient")
	if gradient then
		gradient.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, colors[1]),
			ColorSequenceKeypoint.new(0.82, colors[2]),
			ColorSequenceKeypoint.new(1, colors[3]),
		})
	end
	local pill = content:FindFirstChild("PowerPill")
	if pill and pill:IsA("GuiObject") then
		pill.BackgroundColor3 = colors[1]:Lerp(Color3.new(0, 0, 0), 1 - CARD.PILL_DARKEN)
	end
end

local function FillCard(card: GuiObject, weaponId: string)
	local config = WeaponsConfig.Items[weaponId]
	PaintRarity(card, weaponId)
	SetText(card, "WeaponName", config.Name)
	SetText(card, "Power", TextTemplate.Fill(CARD.POWER_TEXT, {
		dps = NumberFormat.Format(math.floor(WeaponStats.DamagePerSecond(config))),
	}))
	local icon = Content(card):FindFirstChild("Icon")
	local preview = Content(card):FindFirstChild("Preview")
	local artwork = WeaponShopController.ArtworkOf(weaponId)
	if icon and icon:IsA("ImageLabel") and artwork then
		icon.Image = artwork
		icon.ScaleType = Enum.ScaleType.Fit
		icon.BackgroundTransparency = 1
		icon.Visible = true
		if preview and preview:IsA("ViewportFrame") then
			preview.Visible = false
		end
		return
	end
	if icon and icon:IsA("ImageLabel") then
		icon.Visible = false
	end
	local template = ReplicatedStorage.Shared.Assets.Weapons:FindFirstChild(config.Model)
	if preview and preview:IsA("ViewportFrame") and template and template:IsA("Model") then
		table.insert(previewModels, ViewportPreview.Show(preview, template, CARD.MODEL_ROTATION))
	end
end

-- The template sits hidden in the List itself (a hidden child takes no room in
-- the UIListLayout), so each copy is shown.
local function BuildCards()
	local template = list:WaitForChild("WeaponCard") :: GuiObject
	template.Visible = false
	for index, weaponId in WeaponsConfig.Order do
		local card = template:Clone()
		card.Name = weaponId
		card.LayoutOrder = index
		card.Visible = true
		FillCard(card, weaponId)
		local button = GetBuyButton(card)
		if button then
			button.Activated:Connect(function()
				OnCardClicked(weaponId)
			end)
		end
		card.Parent = list
		cards[weaponId] = card
	end
end

-- The weapon's shop artwork (Assets.WeaponShopIcons.<weaponId>, a
-- StringValue holding an image id), or nil if it has none.
function WeaponShopController.ArtworkOf(weaponId: string): string?
	local artwork = ReplicatedStorage.Shared.Assets.WeaponShopIcons:FindFirstChild(weaponId)
	return if artwork and artwork:IsA("StringValue") and artwork.Value ~= "" then artwork.Value else nil
end

-- The weapon's card's raised Buy button, while it is for sale (the tutorial
-- spotlights it).
function WeaponShopController.GetBuyButton(weaponId: string): GuiButton?
	local button = GetBuyButton(cards[weaponId])
	return if button and button.Visible then button else nil
end

-- Opens the shop scrolled to `weaponId` (the "New Weapon!" popup's button).
function WeaponShopController.ShowWeapon(weaponId: string)
	if not frame then
		return
	end
	focusWeapon = weaponId
	if frame.Visible then
		ScrollToShown()
	else
		PopupController.Open(frame)
	end
end

function WeaponShopController.Start()
	UIRef.OnReady({ "Main", "Frames", "WeaponShop" }, function(resolved)
		local shopFrame = resolved :: Frame
		frame = shopFrame
		list = shopFrame:WaitForChild("List") :: ScrollingFrame
		layout = list:WaitForChild("UIListLayout") :: UIListLayout
		padding = list:WaitForChild("UIPadding") :: UIPadding
		BuildCards()
		list:GetPropertyChangedSignal("AbsoluteWindowSize"):Connect(FitStrip)
		layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(FitStrip)
		FitStrip()

		shopFrame:GetPropertyChangedSignal("Visible"):Connect(function()
			SetSpinning(shopFrame.Visible)
			if shopFrame.Visible then
				Refresh()
				ScrollToShown()
			end
		end)
		SetSpinning(shopFrame.Visible)
		Refresh()
	end)

	WeaponLadderClient.Changed:Connect(Refresh)
	LocalPlayer:GetAttributeChangedSignal("EquippedWeapon"):Connect(Refresh)
	-- Cash changing only moves the can-afford colour.
	LocalPlayer:GetAttributeChangedSignal("CashMantissa"):Connect(Refresh)
	LocalPlayer:GetAttributeChangedSignal("CashExponent"):Connect(Refresh)
end

return WeaponShopController
