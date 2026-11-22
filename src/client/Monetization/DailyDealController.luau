--!strict
--[[
	DailyDealController

	The daily deal's popup and HUD tile (OffersConfig.DAILY_DEAL). Today's deal
	is picked from the pool by the UTC date (OffersConfig.DealOn), so the client
	shows the same deal the server sells. HUD.DailyDeal counts down to
	midnight UTC, when the next deal comes in, and reads "Bought!" once
	today's is bought (PlayerData.DailyDealBoughtDay); it opens
	Main.Frames.DailyDeal (its ToggleButton). Buy asks the server
	(Offers.BuyDailyDeal), which prompts the product.

	Reads from StarterGui: HUD.DailyDeal (text, Button), Main.Frames.DailyDeal
	(OfferPopup's layout). Tunables: OffersConfig.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

--//Configs
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local OffersConfig = require(ReplicatedStorage.Shared.Configs.OffersConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Modules
local PlayerProgress = require(ReplicatedStorage.Shared.Modules.PlayerProgress)

--//Controllers
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)
local OfferPopup = require(script.Parent.Parent.UI.OfferPopup)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local DEAL = OffersConfig.DAILY_DEAL

local DailyDealController = {}

local function productId(): number
	return MonetizationConfig.DevProducts.DailyDeal or 0
end

local function build(tile: GuiObject, frame: Frame, playerData: Instance)
	local tileLabel = tile:FindFirstChild("text") :: TextLabel
	local boughtDay = 0
	local shownDay = -1

	local function today(): number
		return OffersConfig.DayOf(Workspace:GetServerTimeNow())
	end
	local function refill()
		local day = today()
		shownDay = day
		local deal = OffersConfig.DealOn(day)
		OfferPopup.Fill(frame, DEAL.TITLE, deal.Name, deal.Rewards, PlayerProgress.Read(playerData))
		OfferPopup.SetBuyButton(frame, productId(), boughtDay == day)
	end

	PlayerDataClient.Observe("DailyDealBoughtDay", function(value)
		boughtDay = if typeof(value) == "number" then value else 0
		refill()
	end)
	PlayerProgress.OnChanged(playerData, refill)

	;(frame:FindFirstChild("BuyButton") :: GuiButton).Activated:Connect(function()
		if boughtDay ~= today() then
			Net:RemoteEvent(RemoteConfig.Offers.BuyDailyDeal.Name):FireServer()
		end
	end)

	task.spawn(function()
		while true do
			-- Midnight UTC: the next deal.
			if today() ~= shownDay then
				refill()
			end
			local seconds = OffersConfig.SecondsToNextDeal(Workspace:GetServerTimeNow())
			tileLabel.Text = if boughtDay == today() then OffersConfig.TEXT.TILE_BOUGHT else OfferPopup.FormatTime(seconds)
			OfferPopup.SetTimer(frame, seconds)
			task.wait(1)
		end
	end)
end

function DailyDealController.Start()
	task.spawn(function()
		local tile = UIRef.Await({ "HUD", "DailyDeal" }) :: GuiObject
		-- A product still at 0 is only sold in Studio (free there).
		if productId() <= 0 and not RunService:IsStudio() then
			tile.Visible = false
			return
		end
		local frame = UIRef.Await({ "Main", "Frames", "DailyDeal" }) :: Frame
		build(tile, frame, PlayerDataClient.AwaitFolder())
	end)
end

return DailyDealController
