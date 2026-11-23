--!strict
--[[
	StarterPackController

	The starter pack's popup and HUD tile (OffersConfig.STARTER_PACK). Its
	offer runs until PlayerData.StarterPackEndsAt (os.time, set by
	StarterPackService when the guided first run ends): the tile
	(HUD.StarterPack, its label counting down) shows only meanwhile and opens
	Main.Frames.StarterPack (its ToggleButton). The popup also opens by itself
	POPUP_DELAY after the offer starts in this session. Buy asks the server
	(Offers.BuyStarterPack), which prompts the product; once bought
	(StarterPackBought) the tile goes and the button reads BOUGHT.

	Reads from StarterGui: HUD.StarterPack (text, Button), Main.Frames.StarterPack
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
local HUDGate = require(script.Parent.Parent.UI.HUDGate)
local OfferPopup = require(script.Parent.Parent.UI.OfferPopup)
local ScreenGate = require(script.Parent.Parent.UI.ScreenGate)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local PACK = OffersConfig.STARTER_PACK

local StarterPackController = {}

local function productId(): number
	return MonetizationConfig.DevProducts.StarterPack or 0
end

local function build(popupController, tile: GuiObject, frame: Frame, playerData: Instance)
	local tileLabel = tile:FindFirstChild("text") :: TextLabel
	local endsAt = 0
	local bought = false

	local function secondsLeft(): number
		return endsAt - Workspace:GetServerTimeNow()
	end
	-- A product still at 0 is only sold in Studio (free there), so live the
	-- offer stays hidden until it exists.
	local function running(): boolean
		return not bought and secondsLeft() > 0 and (productId() > 0 or RunService:IsStudio())
	end
	local function refill()
		OfferPopup.Fill(frame, PACK.TITLE, PACK.MESSAGE, PACK.REWARDS, PlayerProgress.Read(playerData))
		OfferPopup.SetBuyButton(frame, productId(), bought)
	end

	PlayerDataClient.Observe("StarterPackBought", function(value)
		bought = value == true
		refill()
	end)
	-- The first value is what the player joined with; only a later change from
	-- 0 is the offer starting in this session (the tutorial just ended).
	local seenFirst = false
	PlayerDataClient.Observe("StarterPackEndsAt", function(value)
		local previous = endsAt
		endsAt = if typeof(value) == "number" then value else 0
		local startedNow = seenFirst and previous == 0
		seenFirst = true
		if startedNow and running() then
			task.delay(PACK.POPUP_DELAY, function()
				-- Not over the boss's cage drop, its reveal or another panel.
				ScreenGate.WaitUntilClear()
				if running() and not frame.Visible then
					popupController.Open(frame)
				end
			end)
		end
	end)
	PlayerProgress.OnChanged(playerData, refill)

	;(frame:FindFirstChild("BuyButton") :: GuiButton).Activated:Connect(function()
		if running() then
			Net:RemoteEvent(RemoteConfig.Offers.BuyStarterPack.Name):FireServer()
		end
	end)

	task.spawn(function()
		while true do
			local live = running()
			HUDGate.SetVisible(tile, live)
			if live then
				local text = OfferPopup.FormatTime(secondsLeft())
				tileLabel.Text = text
				OfferPopup.SetTimer(frame, secondsLeft())
			elseif frame.Visible and not bought then
				popupController.Close(frame)
			end
			task.wait(1)
		end
	end)
end

function StarterPackController.Start(Controllers)
	task.spawn(function()
		local tile = UIRef.Await({ "HUD", "StarterPack" }) :: GuiObject
		HUDGate.SetVisible(tile, false)
		local frame = UIRef.Await({ "Main", "Frames", "StarterPack" }) :: Frame
		build(Controllers.PopupController, tile, frame, PlayerDataClient.AwaitFolder())
	end)
end

return StarterPackController
