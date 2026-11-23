--!strict
--[[
	OfferPopup

	Fills a Robux offer's popup (the starter pack's) from a list of rewards,
	so every offer reads the same; its Buy button and clock format are shared
	with the Shop's Daily Deal section. The popup is built in
	Studio from the leave reward's shell:
	  Header.Main.Title   the offer's name
	  Message             its line
	  Rewards.RowTemplate a hidden row cloned per reward: Icon.Image, Label
	  Timer               "Ends in 23:59:59"
	  BuyButton           a raised two-look button: Main.RobuxText (the price
	                      beside the Robux icon) or Main.TextLabel (BUY, BOUGHT)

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

-- Bumped per button by each SetBuyButton, so a price that loads after the
-- button changed (to BOUGHT, say) is dropped.
local buttonGeneration: { [GuiButton]: number } = setmetatable({}, { __mode = "k" }) :: any

-- Shows the price (Main.RobuxText, a number beside the Robux icon, like the
-- gamepass buttons) or a word (Main.TextLabel: BUY, BOUGHT), never both.
local function showPrice(button: GuiButton, price: number?)
	local main = button:FindFirstChild("Main")
	local priceLabel = main and main:FindFirstChild("RobuxText")
	local wordLabel = RaisedButton.Label(button)
	if priceLabel and priceLabel:IsA("TextLabel") then
		priceLabel.Visible = price ~= nil
		if price then
			priceLabel.Text = tostring(price)
		end
		if wordLabel then
			wordLabel.Visible = price == nil
		end
	elseif price then
		-- A button without the icon reads the price as text.
		RaisedButton.SetText(button, `{price} R$`)
	end
end

-- Shows the product's live price on the Buy button (BUY until it loads, or
-- for a product still at 0), or BOUGHT, in its NotReady look.
function OfferPopup.SetBuyButton(frame: Frame, productId: number, bought: boolean)
	local button = frame:FindFirstChild("BuyButton") :: GuiButton
	local generation = (buttonGeneration[button] or 0) + 1
	buttonGeneration[button] = generation
	RaisedButton.SetReady(button, not bought)
	RaisedButton.SetText(button, if bought then TEXT.BOUGHT else TEXT.BUY_FALLBACK)
	showPrice(button, nil)
	if bought or productId <= 0 then
		return
	end
	task.spawn(function()
		local price = ProductPrice.Get(productId)
		if price and buttonGeneration[button] == generation then
			showPrice(button, price)
		end
	end)
end

return OfferPopup
