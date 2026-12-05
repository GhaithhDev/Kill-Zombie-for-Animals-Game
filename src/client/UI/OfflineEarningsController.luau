--[[
	OfflineEarningsController

	Shows Main.Frames.OfflineEarnings on join when the player's pets earned
	while they were away (OfflineEarningsService works out the amount). Waits
	for the intro and the tutorial to be finished and for any other open panel
	to close first. (Ported from Throw Food for Animals.)

	Closing with the X claims as well - there's nothing to gain by leaving
	earnings behind, so the popup never asks the player to choose.

	BoostButton (a raised button beside ClaimButton, Studio) buys the boosted
	claim (OfflineEarningsConfig.BOOST): its Main.TextLabel says "x5 CLAIM"
	and its Main.Price shows the Robux price; its Main.BoostedCash shows what
	the boosted claim pays (the waiting cash times BOOST.MULTIPLIER). The popup stays open through the
	purchase prompt and closes when the server says it paid (Boosted).
]]

--//Services
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

--//Configs
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local OfflineEarningsConfig = require(ReplicatedStorage.Shared.Configs.OfflineEarningsConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local ProductPrice = require(ReplicatedStorage.Shared.Packages.ProductPrice)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)
local TimeFormat = require(ReplicatedStorage.Shared.Packages.TimeFormat)

--//Modules
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)
local IntroGate = require(script.Parent.IntroGate)
local ScreenGate = require(script.Parent.ScreenGate)
local UIRef = require(script.Parent.UIRef)

local HOVER_BUTTON_TAG = "HoverButton"

local OfflineEarningsController = {}

local frame: Frame
local cashLabel: TextLabel?
local awayTimeLabel: TextLabel?
local boostedCashLabel: TextLabel?
local popupController

local checked = false
local pending = false
local claiming = false

local function anotherPopupIsOpen(): boolean
	for otherFrame in popupController.restingPositions do
		if otherFrame ~= frame and otherFrame.Visible then
			return true
		end
	end
	return false
end

local function claim()
	if not pending or claiming then
		return
	end
	claiming = true
	local ok, result = pcall(Net.Invoke, Net, RemoteConfig.OfflineEarnings.Claim.Name)
	claiming = false
	if not ok then
		warn(`OfflineEarningsController: claiming failed: {result}`)
		return
	end
	pending = false
end

local function showIfEarned()
	if checked then
		return
	end
	checked = true

	local ok, status = pcall(Net.Invoke, Net, RemoteConfig.OfflineEarnings.GetStatus.Name)
	if not ok then
		warn(`OfflineEarningsController: requesting the status failed: {status}`)
		return
	end
	if not status then
		return
	end

	if cashLabel then
		cashLabel.Text = `+{NumberFormat.Format(status.Cash)} Cash`
	end
	if boostedCashLabel then
		local boost = OfflineEarningsConfig.BOOST
		boostedCashLabel.Text = TextTemplate.Fill(boost.BOOSTED_CASH_TEXT, {
			cash = NumberFormat.Format(status.Cash * boost.MULTIPLIER),
		})
	end
	if awayTimeLabel then
		awayTimeLabel.Text = `Away for {TimeFormat.FormatDuration(status.Seconds)}`
	end
	pending = true

	-- Never over another panel or in a fight (ScreenGate).
	while anotherPopupIsOpen() or ScreenGate.IsInFight() do
		task.wait(OfflineEarningsConfig.POPUP_RETRY_INTERVAL)
	end
	popupController.Open(frame)
end

-- Labels the boost button and sends the purchase request on a press.
local function hookBoostButton(button: GuiButton)
	local boost = OfflineEarningsConfig.BOOST
	-- Hidden in a live game until its product exists (free in Studio).
	if MonetizationConfig.DevProducts.OfflineEarningsBoost <= 0 and not RunService:IsStudio() then
		button.Visible = false
		return
	end
	local main = button:FindFirstChild("Main")
	local label = main and main:FindFirstChild("TextLabel")
	if label and label:IsA("TextLabel") then
		label.Text = TextTemplate.Fill(boost.BUTTON_TEXT, { multiplier = boost.MULTIPLIER })
	end
	local cashLabelOnButton = main and main:FindFirstChild("BoostedCash")
	if cashLabelOnButton and cashLabelOnButton:IsA("TextLabel") then
		boostedCashLabel = cashLabelOnButton
	end
	local priceLabel = main and main:FindFirstChild("Price", true)
	if priceLabel and priceLabel:IsA("TextLabel") then
		task.spawn(function()
			local productId = MonetizationConfig.DevProducts.OfflineEarningsBoost
			if productId <= 0 then
				priceLabel.Text = boost.FREE_TEXT
				return
			end
			-- A failed lookup (throttled) is retried; the label waits meanwhile.
			for _ = 1, boost.PRICE_RETRIES do
				local price = ProductPrice.Get(productId)
				if price then
					priceLabel.Text = TextTemplate.Fill(boost.PRICE_TEXT, { price = price })
					return
				end
				task.wait(boost.PRICE_RETRY_DELAY)
			end
			priceLabel.Text = ""

		end)
	end
	if not CollectionService:HasTag(button, HOVER_BUTTON_TAG) then
		CollectionService:AddTag(button, HOVER_BUTTON_TAG)
	end
	button.Activated:Connect(function()
		if pending then
			Net:RemoteEvent(RemoteConfig.OfflineEarnings.Boost.Name):FireServer()
		end
	end)
end

function OfflineEarningsController.Start(Controllers)
	popupController = Controllers.PopupController
	frame = UIRef.Await({ "Main", "Frames", "OfflineEarnings" }) :: Frame

	local rewards = frame:WaitForChild("Rewards")
	local cashRow = rewards:WaitForChild("Cash")
	cashLabel = cashRow:FindFirstChild("Label") :: TextLabel?
	awayTimeLabel = frame:FindFirstChild("AwayTime") :: TextLabel?

	local button = frame:WaitForChild("ClaimButton")
	if button:IsA("GuiButton") then
		if not CollectionService:HasTag(button, HOVER_BUTTON_TAG) then
			CollectionService:AddTag(button, HOVER_BUTTON_TAG)
		end
		button.Activated:Connect(function()
			popupController.Close(frame)
		end)
	end

	local boostButton = frame:FindFirstChild("BoostButton")
	if boostButton and boostButton:IsA("GuiButton") then
		hookBoostButton(boostButton)
	end
	-- The boosted claim was paid: nothing is left to claim, so this just closes.
	Net:Connect(RemoteConfig.OfflineEarnings.Boosted.Name, function()
		pending = false
		if frame.Visible then
			popupController.Close(frame)
		end
	end)

	-- Every way the popup closes - CLAIM, the X - ends up here.
	frame:GetPropertyChangedSignal("Visible"):Connect(function()
		if not frame.Visible then
			claim()
		end
	end)

	-- Earnings carry over until claimed, so a player still in the tutorial
	-- gets them as soon as it's done.
	IntroGate.WhenFinished(function()
		PlayerDataClient.Observe("TutorialCompleted", function(completed)
			if completed == true then
				task.spawn(showIfEarned)
			end
		end)
	end)
end

return OfflineEarningsController
