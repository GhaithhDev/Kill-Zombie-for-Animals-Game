--[[
	DeathOfferController

	After dying in an area, the death popup (RespawnService on the server):
	a big "REVIVE?" title, the seconds left counting down under it (with
	hundredths, beeping and popping through the last few), and three buttons:
	  Revive    back where you fell (a developer product, its Robux price in
	            the button's corner)
	  Revenge   back where you fell with every zombie in that fight dead
	  Give Up   respawn at home now
	The server says which paid buttons are on offer (Revenge only with
	something left to kill) and which are free (a saved credit). A paid
	button opens the purchase prompt; the countdown waits meanwhile. The
	server says when it's over (endsAt 0) and the popup closes; another popup
	that covered it meanwhile doesn't keep it shut.

	Reads from Studio: Main.Frames.DeathOffer: Timer (with a UIScale),
	ReviveFrame.Revive, RevengeFrame.Revenge, GiveUpFrame.GiveUp, each
	button's Main.TextLabel and (paid ones) Main.PriceTag.RobuxIcon /
	Main.PriceTag.Price. Tunables: ReviveConfig.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

--//Configs
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local ReviveConfig = require(ReplicatedStorage.Shared.Configs.ReviveConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local ProductPrice = require(ReplicatedStorage.Shared.Packages.ProductPrice)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Controllers
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local DeathOfferController = {}

local priceOf = ProductPrice.Get

-- The button's words, and its price tag: the Robux price, "FREE" for a
-- saved credit, or no tag while the price is unknown.
local function fillButton(key: string, button: GuiButton, offered: string?)
	local main = button:FindFirstChild("Main")
	if not main then
		return
	end
	local label = main:FindFirstChild("TextLabel")
	if label and label:IsA("TextLabel") then
		label.Text = ReviveConfig.BUTTON_NAMES[key] or ReviveConfig.NAMES[key]
	end
	local tag = main:FindFirstChild("PriceTag")
	if not (tag and tag:IsA("GuiObject")) then
		return
	end
	local icon = tag:FindFirstChild("RobuxIcon") :: GuiObject?
	local priceLabel = tag:FindFirstChild("Price") :: TextLabel?
	if offered == "Free" then
		tag.Visible = true
		if icon then
			icon.Visible = false
		end
		if priceLabel then
			priceLabel.Text = ReviveConfig.FREE_TEXT
			priceLabel.Size = UDim2.fromScale(1, 1)
			priceLabel.TextXAlignment = Enum.TextXAlignment.Right
		end
		return
	end
	-- Hidden while the price is looked up, so no stale price shows.
	tag.Visible = false
	local productId = (MonetizationConfig.DevProducts :: any)[key]
	local price = if typeof(productId) == "number" then priceOf(productId) else nil
	tag.Visible = price ~= nil
	if price then
		if icon then
			icon.Visible = true
		end
		if priceLabel then
			priceLabel.Text = TextTemplate.Fill(ReviveConfig.PRICE_TEXT, { price = price })
			priceLabel.Size = UDim2.fromScale(0.64, 1)
			priceLabel.TextXAlignment = Enum.TextXAlignment.Left
		end
	end
end

function DeathOfferController.Start(Controllers)
	local PopupController = Controllers.PopupController
	local frames = UIRef.Await({ "Main", "Frames" })
	local frame = frames:WaitForChild("DeathOffer") :: Frame
	local timer = frame:WaitForChild("Timer") :: TextLabel
	local timerScale = timer:FindFirstChildOfClass("UIScale")
	local buttons = {
		Revive = frame:WaitForChild("ReviveFrame"):WaitForChild("Revive") :: GuiButton,
		Revenge = frame:WaitForChild("RevengeFrame"):WaitForChild("Revenge") :: GuiButton,
		GiveUp = frame:WaitForChild("GiveUpFrame"):WaitForChild("GiveUp") :: GuiButton,
	}
	-- The frames that hold the paid buttons, hidden when not on offer.
	local holders = {
		Revive = frame:WaitForChild("ReviveFrame") :: GuiObject,
		Revenge = frame:WaitForChild("RevengeFrame") :: GuiObject,
	}
	local giveUpHolder = frame:WaitForChild("GiveUpFrame") :: GuiObject
	PopupController.Register(frame, nil, nil, true, nil)

	-- The buttons on show, in this order, spread evenly round the middle
	-- (BUTTON_SPACING apart), so a missing one leaves no gap.
	local function layOut()
		local shown = {}
		for _, key in { "Revive", "Revenge" } do
			if holders[key].Visible then
				table.insert(shown, holders[key])
			end
		end
		table.insert(shown, giveUpHolder)
		for index, holder in shown do
			local x = 0.5 + (index - (#shown + 1) / 2) * ReviveConfig.BUTTON_SPACING
			holder.Position = UDim2.new(x, 0, holder.Position.Y.Scale, holder.Position.Y.Offset)
		end
	end

	-- Bumped by every offer, so an old countdown stops.
	local generation = 0
	local open = false
	local format = "%." .. ReviveConfig.SECONDS_DECIMALS .. "f"

	for key, button in buttons do
		button.Activated:Connect(function()
			if not open then
				return
			end
			SoundController.PlayLocalSound(ReviveConfig.BUTTON_SOUND)
			Net:RemoteEvent(RemoteConfig.Revive.Choose.Name):FireServer(key)
		end)
	end

	local function pop()
		if not timerScale then
			return
		end
		timerScale.Scale = ReviveConfig.TICK_POP_SCALE
		TweenService:Create(
			timerScale,
			TweenInfo.new(ReviveConfig.TICK_POP_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Scale = 1 }
		):Play()
	end

	local function countDown(endsAt: number, mine: number)
		local lastWhole = -1
		while generation == mine do
			local remaining = math.max(endsAt - Workspace:GetServerTimeNow(), 0)
			timer.Text = TextTemplate.Fill(ReviveConfig.SECONDS_TEXT, { seconds = string.format(format, remaining) })
			local whole = math.ceil(remaining)
			if whole ~= lastWhole then
				lastWhole = whole
				if whole > 0 and whole <= ReviveConfig.TICK_FROM then
					SoundController.PlayLocalSound(ReviveConfig.TICK_SOUND)
					pop()
				end
			end
			-- Covered by another popup (an invite, a gift): the choice comes back.
			if open and not frame.Visible then
				PopupController.Open(frame)
			end
			task.wait(ReviveConfig.COUNTDOWN_INTERVAL)
		end
	end

	Net:Connect(RemoteConfig.Revive.Offer.Name, function(endsAt: number, offered: { [string]: string })
		generation += 1
		local mine = generation
		if typeof(endsAt) ~= "number" or endsAt <= 0 then
			open = false
			PopupController.Close(frame)
			return
		end
		if typeof(offered) ~= "table" then
			offered = {}
		end
		for key, holder in holders do
			holder.Visible = offered[key] ~= nil
		end
		layOut()
		if not open then
			SoundController.PlayLocalSound(ReviveConfig.OPEN_SOUND)
		end
		open = true
		-- Another popup may have taken its place meanwhile (an invite).
		if not frame.Visible then
			PopupController.Open(frame)
		end
		task.spawn(countDown, endsAt, mine)
		-- Prices can take a moment to look up; the names show meanwhile.
		task.spawn(function()
			for key, button in buttons do
				fillButton(key, button, offered[key])
			end
		end)
	end)
end

return DeathOfferController
