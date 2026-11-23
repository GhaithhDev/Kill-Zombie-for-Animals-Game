--!strict
--[[
	StarterPackService

	The starter pack, a one-time developer product (OffersConfig.STARTER_PACK,
	MonetizationConfig.DevProducts.StarterPack). Its offer starts when the
	player finishes the guided first run (TutorialService.Completed): the
	profile's StarterPackEndsAt is set OFFER_HOURS ahead, which replicates, so
	the client opens the popup and shows the HUD tile's countdown
	(StarterPackController). After that time, or once bought
	(StarterPackBought), it's gone for good.

	Buying (Offers.BuyStarterPack) is checked here before the prompt: the
	offer must be running and not bought. The receipt (save-confirmed, since
	it's real money) pays every reward through RewardsService.Grant and marks
	it bought; a receipt landing after the window closed still pays, since
	Roblox already charged. A product left at 0 is granted free in Studio.

	Tunables: OffersConfig.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local OffersConfig = require(ReplicatedStorage.Shared.Configs.OffersConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Modules
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Services
local DataManager = require(ServerScriptService.Server.Data.Manager)
local MonetizationService = require(ServerScriptService.Server.Monetization.MonetizationService)

local PACK = OffersConfig.STARTER_PACK
local TEXT = OffersConfig.TEXT
local ENDS_KEY = "StarterPackEndsAt"
local BOUGHT_KEY = "StarterPackBought"

local StarterPackService = {}

local RewardsService

local function productId(): number
	return MonetizationConfig.DevProducts.StarterPack or 0
end

local function isRunning(player: Player): boolean
	local endsAt = DataManager.Get(player, ENDS_KEY) or 0
	return endsAt > os.time() and DataManager.Get(player, BOUGHT_KEY) ~= true
end

local function startOffer(player: Player)
	if DataManager.Get(player, ENDS_KEY) == 0 and DataManager.Get(player, BOUGHT_KEY) ~= true then
		DataManager.Set(player, ENDS_KEY, os.time() + PACK.OFFER_HOURS * 3600)
	end
end

local function fulfil(player: Player)
	DataManager.Set(player, BOUGHT_KEY, true)
	for _, reward in PACK.REWARDS do
		RewardsService.Grant(player, reward)
	end
	Notify.Send(player, "success", (TEXT.THANKS:gsub("{offer}", PACK.TITLE)))
end

local function onBuy(player: Player)
	if not DataManager.GetData(player) then
		return
	end
	if DataManager.Get(player, BOUGHT_KEY) == true then
		Notify.Send(player, "error", TEXT.ALREADY_BOUGHT)
		return
	end
	if not isRunning(player) then
		Notify.Send(player, "error", TEXT.OFFER_OVER)
		return
	end
	if productId() > 0 and MonetizationService.IsPurchasePending(player, productId()) then
		Notify.Send(player, "info", TEXT.PURCHASE_PENDING)
		return
	end
	if productId() > 0 then
		MonetizationService.PromptPurchaseById(player, productId())
	elseif RunService:IsStudio() then
		fulfil(player)
	else
		Notify.Send(player, "error", TEXT.UNAVAILABLE)
	end
end

function StarterPackService.Start(Services)
	RewardsService = Services.RewardsService
	for index, reward in PACK.REWARDS do
		assert(RewardsService.IsValid(reward), `OffersConfig: starter pack reward {index} is invalid`)
	end
	if productId() > 0 then
		MonetizationService.RegisterConsumable(productId(), fulfil, true)
	end
	Services.TutorialService.Completed:Connect(function(player: Player)
		if player.Parent == Players and DataManager.GetData(player) then
			startOffer(player)
		end
	end)
	Net:Connect(RemoteConfig.Offers.BuyStarterPack.Name, onBuy)
end

return StarterPackService
