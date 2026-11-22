--!strict
--[[
	OfferPopup

	Fills a Robux offer's popup (the starter pack's, the daily deal's) from a
	list of rewards, so every offer reads the same. The popup is built in
	Studio from the leave reward's shell:
	  Header.Main.Title   the offer's name
	  Message             its line
	  Rewards.RowTemplate a hidden row cloned per reward: Icon.Image, Label
	  Timer               "Ends in 23:59:59"
	  BuyButton           a raised button reading the product's Robux price

	Rewards are worded as the daily reward cards word them
	(DailyRewardsConfig.GetDisplay, after Resolve against the player's
	progress); an animal rolled at purchase reads "Big Mystery Animal" with its
	area's rarest animal pictured.

	Tunables: OffersConfig.TEXT.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local DailyRewardsConfig = require(ReplicatedStorage.Shared.Configs.DailyRewardsConfig)
local OffersConfig = require(ReplicatedStorage.Shared.Configs.OffersConfig)

--//Packages
local ProductPrice = require(ReplicatedStorage.Shared.Packages.ProductPrice)
local TimeFormat = require(ReplicatedStorage.Shared.Packages.TimeFormat)

--//Modules
local PlayerProgress = require(ReplicatedStorage.Shared.Modules.PlayerProgress)

--//Controllers
local RaisedButton = require(script.Parent.RaisedButton)

local TEXT = OffersConfig.TEXT

local OfferPopup = {}

-- "23:59:59" for a number of seconds.
function OfferPopup.FormatTime(seconds: number): string
	return TimeFormat.FormatClockLong(seconds)
end

local function describe(reward: DailyRewardsConfig.DailyReward, progress: PlayerProgress.Progress): (string, string)
	local resolved = DailyRewardsConfig.Resolve(reward, progress)
	local image, label = DailyRewardsConfig.GetDisplay(resolved)
	if resolved.Type == "AreaPet" then
		label = DailyRewardsConfig.MysteryLabel(resolved.Size)
	elseif resolved.Type == "Pet" and resolved.Name then
		label = AnimalsConfig.GetDisplayName(resolved.Name, resolved.Size)
	end
	return image, label
end

-- Fills `frame` with an offer: its title, line and a row per reward.
function OfferPopup.Fill(frame: Frame, title: string, message: string, rewards: { DailyRewardsConfig.DailyReward }, progress: PlayerProgress.Progress)
	local header = (frame:FindFirstChild("Header") :: Instance):FindFirstChild("Main") :: Instance
	;(header:FindFirstChild("Title") :: TextLabel).Text = title
	;(frame:FindFirstChild("Message") :: TextLabel).Text = message
	local list = frame:FindFirstChild("Rewards") :: Frame
	local template = list:FindFirstChild("RowTemplate") :: Frame
	template.Visible = false
	for _, child in list:GetChildren() do
		if child:IsA("Frame") and child ~= template then
			child:Destroy()
		end
	end
	for index, reward in rewards do
		local image, label = describe(reward, progress)
		local row = template:Clone()
		row.Name = `Reward{index}`
		row.LayoutOrder = index
		row.Visible = true
		;((row:FindFirstChild("Icon") :: Instance):FindFirstChild("Image") :: ImageLabel).Image = image
		;(row:FindFirstChild("Label") :: TextLabel).Text = label
		row.Parent = list
	end
end

-- Sets the popup's timer line.
function OfferPopup.SetTimer(frame: Frame, seconds: number)
	(frame:FindFirstChild("Timer") :: TextLabel).Text = (TEXT.TIMER:gsub("{time}", OfferPopup.FormatTime(seconds)))
end

-- Shows the product's live price on the Buy button (BUY until it loads, or
-- for a product still at 0), or BOUGHT, in its NotReady look.
function OfferPopup.SetBuyButton(frame: Frame, productId: number, bought: boolean)
	local button = frame:FindFirstChild("BuyButton") :: GuiButton
	RaisedButton.SetReady(button, not bought)
	if bought then
		RaisedButton.SetText(button, TEXT.BOUGHT)
		return
	end
	RaisedButton.SetText(button, TEXT.BUY_FALLBACK)
	if productId > 0 then
		task.spawn(function()
			local price = ProductPrice.Get(productId)
			if price then
				RaisedButton.SetText(button, `{price} R$`)
			end
		end)
	end
end

return OfferPopup
