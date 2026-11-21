--[[
	ClaimShowcaseController

	The client half of ClaimShowcase: a card pops up in ClaimShowcase.Row for
	every Cash payout or animal the server says the player just got. The row is its own ScreenGui rather than part of HUD, so it still shows
	while a popup has the HUD hidden - which is exactly when daily, playtime and
	index rewards are claimed.

	Each card is a clone of its kind's template under Assets.ClaimShowcase,
	grows in from nothing to the template's size, stays DISPLAY_TIME and shrinks
	back out. Cards line up in arrival order; past MAX_VISIBLE the oldest leaves
	early to make room.

	ClaimShowcaseController.Show lets client reveals pop the card at their own
	moment: the cage reveal shows its animal's card as it lands on the player
	(its server grant is quiet, so there's no second card).
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local ClaimShowcaseConfig = require(ReplicatedStorage.Shared.Configs.ClaimShowcaseConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local InstanceUtils = require(ReplicatedStorage.Shared.Packages.InstanceUtils)
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

--//Modules
local UIRef = require(script.Parent.UIRef)

local Kinds = ClaimShowcaseConfig.Kinds

local ClaimShowcaseController = {}

local row: Frame
local templates: Instance
local rarityGradients: Instance

-- Cards on screen and not yet leaving, oldest first.
local shown: { GuiObject } = {}
local nextLayoutOrder = 0

-- Fills in the card's label and icon. False for a value the card can't show
-- (an unknown animal name), so nothing half-filled goes up.
local function Fill(card: GuiObject, kind: string, value: any, size: any): boolean
	local label = card:FindFirstChild("Label")
	local icon = card:FindFirstChild("Icon")
	if not (label and label:IsA("TextLabel")) then
		return false
	end

	local rarity: string?
	if kind == Kinds.Cash and typeof(value) == "number" then
		label.Text = `+${NumberFormat.Format(value)}`
	elseif kind == Kinds.Animal and typeof(value) == "string" and AnimalsConfig.Pets[value] then
		label.Text = AnimalsConfig.GetDisplayName(value, if typeof(size) == "string" then size else nil)
		rarity = AnimalsConfig.GetRarity(value)
		if icon and icon:IsA("ImageLabel") then
			icon.Image = AnimalsConfig.Pets[value].Image
		end
	else
		return false
	end

	-- Same rarity tint the Index and the backpack give a name.
	local gradient = rarity and rarityGradients:FindFirstChild(rarity)
	if gradient then
		gradient:Clone().Parent = label
	end
	return true
end

local function PopOut(card: GuiObject)
	local index = table.find(shown, card)
	if not index then
		return -- already leaving
	end
	table.remove(shown, index)

	local tween = TweenService:Create(card, ClaimShowcaseConfig.POP_OUT_TWEEN, { Size = UDim2.new() })
	tween.Completed:Once(function()
		card:Destroy()
	end)
	tween:Play()
end

local function Show(kind: string, value: any, size: any)
	local template = templates:FindFirstChild(kind)
	if not (template and template:IsA("GuiObject")) then
		return
	end

	local card = template:Clone()
	if not Fill(card, kind, value, size) then
		card:Destroy()
		return
	end

	local fullSize = card.Size
	card.Size = UDim2.new()
	nextLayoutOrder += 1
	card.LayoutOrder = nextLayoutOrder
	card.Parent = row
	TweenService:Create(card, ClaimShowcaseConfig.POP_IN_TWEEN, { Size = fullSize }):Play()

	table.insert(shown, card)
	while #shown > ClaimShowcaseConfig.MAX_VISIBLE do
		PopOut(shown[1])
	end
	task.delay(ClaimShowcaseConfig.DISPLAY_TIME, PopOut, card)
end

-- Pops a card from this client (`kind` from ClaimShowcaseConfig.Kinds), for
-- a reveal that knows the moment better than the server does.
function ClaimShowcaseController.Show(kind: string, value: any, size: any)
	if row and templates then
		Show(kind, value, size)
	end
end

function ClaimShowcaseController.Start()
	row = UIRef.Await({ "ClaimShowcase", "Row" }) :: Frame
	templates = InstanceUtils.AwaitPath(ReplicatedStorage, { "Shared", "Assets", "ClaimShowcase" }, "ClaimShowcase")
	rarityGradients = InstanceUtils.AwaitPath(ReplicatedStorage, { "Shared", "Assets", "Gradients" }, "ClaimShowcase")

	Net:Connect(RemoteConfig.Notifications.ClaimShowcase.Name, Show)
end

return ClaimShowcaseController
