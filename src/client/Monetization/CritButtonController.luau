--!strict
--[[
	CritButtonController

	The HUD's crit upgrade button: it reads the chance the next step gives
	("25% Critical") with that step's Robux price under it, and a click
	prompts that step's purchase. Once the ladder is maxed it reads "100% MAX"
	with no price and does nothing. When a purchase lands the label pops
	and a shimmer plays (only after this client asked to buy, so the saved
	step arriving on join doesn't look like a purchase). The server says which
	step counts (the CritStep and CritChance Player attributes, CritService)
	and refuses any step but the next, so the button only asks.

	Reads from StarterGui.HUD: PlusCritical (a raised TextButton:
	Main.TextLabel, FreePos.PriceLabel). Tunables: CritConfig.HUD and LADDER.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local CritConfig = require(ReplicatedStorage.Shared.Configs.CritConfig)
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local GuiScaleUtils = require(ReplicatedStorage.Shared.Packages.GuiScaleUtils)
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local ProductPrice = require(ReplicatedStorage.Shared.Packages.ProductPrice)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Controllers
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local HUD = CritConfig.HUD
local ATTRIBUTES = CritConfig.ATTRIBUTES

local CritButtonController = {}

local localPlayer = Players.LocalPlayer

local function percent(chance: number): number
	return math.floor(chance * 100 + 0.5)
end

local function currentStep(): number
	local step = localPlayer:GetAttribute(ATTRIBUTES.STEP)
	return if typeof(step) == "number" then step else 0
end

local function productIdOf(passId: string): number
	local passes = MonetizationConfig.GamePasses[CritConfig.PASS_CATEGORY]
	return (passes and passes[passId]) or 0
end

local function bind(button: TextButton)
	local label = button:FindFirstChild("TextLabel", true) :: TextLabel?
	local priceLabel = button:FindFirstChild("PriceLabel", true) :: TextLabel?
	-- Bumped on every redraw, so a price lookup that comes back after a newer
	-- redraw doesn't overwrite it.
	local drawn = 0
	local shownStep: number? = nil
	-- Set once the player clicks to buy, so only a purchase pops the label.
	local askedToBuy = false

	local function showPrice(passId: string, generation: number)
		local target = priceLabel :: TextLabel
		local price = ProductPrice.Get(productIdOf(passId))
		if not price then
			task.wait(HUD.PRICE_RETRY_DELAY)
			price = ProductPrice.Get(productIdOf(passId))
		end
		if price and generation == drawn then
			target.Text = TextTemplate.Fill(HUD.PRICE, { price = price })
		end
	end

	local function redraw()
		drawn += 1
		local generation = drawn
		local step = currentStep()
		local current = percent(CritConfig.ChanceAt(step))
		local nextEntry = CritConfig.LADDER[step + 1]

		if label then
			label.Text = if nextEntry
				then TextTemplate.Fill(HUD.LABEL, { current = current, next = percent(nextEntry.Chance) })
				else TextTemplate.Fill(HUD.MAX_LABEL, { current = current })
		end
		if priceLabel then
			priceLabel.Visible = nextEntry ~= nil
			if nextEntry then
				priceLabel.Text = HUD.PRICE_LOADING
				task.spawn(showPrice, nextEntry.PassId, generation)
			end
		end

		-- A step gained after a click to buy is a purchase landing.
		if askedToBuy and shownStep and step > shownStep and label then
			GuiScaleUtils.Pop(label, HUD.UPGRADE_POP_SCALE, HUD.UPGRADE_POP_TIME)
			SoundController.PlayLocalSound(HUD.UPGRADE_SOUND)
		end
		shownStep = step
	end

	button.Activated:Connect(function()
		local nextEntry = CritConfig.LADDER[currentStep() + 1]
		if nextEntry then
			askedToBuy = true
			Net:RemoteEvent(RemoteConfig.Shop.RequestGamePassPurchase.Name):FireServer(
				CritConfig.PASS_CATEGORY,
				nextEntry.PassId
			)
		end
	end)
	localPlayer:GetAttributeChangedSignal(ATTRIBUTES.STEP):Connect(redraw)
	redraw()
end

function CritButtonController.Start()
	UIRef.OnReady({ "HUD", "PlusCritical" }, function(resolved)
		bind(resolved :: TextButton)
	end)
end

return CritButtonController
