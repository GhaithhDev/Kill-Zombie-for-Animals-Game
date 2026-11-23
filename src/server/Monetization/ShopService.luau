--[[
	ShopService

	Generic Shop-side Game Pass purchasing glue - kept separate from
	MonetizationService (which stays a reusable core, not Shop-specific).
	RequestGamePassPurchase/GetShopStatus are written generically over
	MonetizationConfig.GamePasses categories, not hardcoded to one.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local MonetizationService = require(ServerScriptService.Server.Monetization.MonetizationService)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local ShopService = {}

-- Per category, whether a player may buy a pass of it right now (a ladder
-- sold in order, like CritService's). Categories without one sell freely.
local purchaseChecks: { [string]: (Player, string) -> boolean } = {}

-- `check(player, passId)` must say yes before a pass of `category` is
-- prompted. One per category; a later call replaces it.
function ShopService.SetPurchaseCheck(category: string, check: (Player, string) -> boolean)
	purchaseChecks[category] = check
end

-- Returns { [categoryName] = { [passId] = owned } } across every
-- MonetizationConfig.GamePasses category, so a new category (e.g. Boosts) is
-- readable client-side with no change here.
local function getShopStatus(player: Player)
	local status = {}

	for categoryName, category in MonetizationConfig.GamePasses do
		local owned = {}
		for passId in category do
			owned[passId] = MonetizationService.OwnsPass(player, categoryName, passId)
		end
		status[categoryName] = owned
	end

	return status
end

local function onRequestGamePassPurchase(player: Player, category: string, passId: string)
	local categoryPasses = MonetizationConfig.GamePasses[category]
	local productId = categoryPasses and categoryPasses[passId]
	if not productId then
		Notify.Send(player, "error", "That item isn't purchasable yet.")
		return
	end
	-- A pass whose product isn't created yet is free in Studio, for testing.
	if productId == 0 then
		if RunService:IsStudio() and not MonetizationService.OwnsPass(player, category, passId) then
			MonetizationService.GrantPass(player, category, passId)
			Notify.Send(player, "success", `Unlocked {passId} (free in Studio)`)
		else
			Notify.Send(player, "error", "That item isn't purchasable yet.")
		end
		return
	end

	-- Before the owned check, so a ladder's check sees (and can heal) a
	-- request for a step the player's stale HUD still offers.
	local check = purchaseChecks[category]
	if check and not check(player, passId) then
		return
	end

	if MonetizationService.OwnsPass(player, category, passId) then
		Notify.Send(player, "error", `You already own {passId}!`)
		return
	end

	MonetizationService.PromptPurchaseById(player, productId)
end

function ShopService.Start()
	Net:Connect(RemoteConfig.Shop.RequestGamePassPurchase.Name, onRequestGamePassPurchase)
	Net:Handle(RemoteConfig.Shop.GetShopStatus.Name, getShopStatus)
end

return ShopService
