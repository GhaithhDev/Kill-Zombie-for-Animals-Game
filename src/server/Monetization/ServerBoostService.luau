--[[
	ServerBoostService

	One server-wide, escalating, timed income multiplier - not per-player data,
	so its state (level/expiresAt) lives here, not in DataManager. Buying tier
	N (MonetizationConfig.DevProducts.ServerBoost is a MAX_LEVEL-entry array,
	index N = that tier's product) raises the level to at least N and restarts
	a fresh DURATION window. The multiplier lands in
	AnimalsService.GetAnimalMoneyPerSecond next to the Money2x pass and the
	timed x2, so it's what every base animal pays and shows.

	Synced to clients through Workspace attributes (ServerBoostConfig), which
	the Shop tile and HUD.ActiveEvents read (ActiveBoostsConfig "Server" scope).

	A tier whose product is still 0 (not created on the Creator Dashboard yet)
	is refused live; in Studio it's granted free, so the flow can be tested.
	(Ported from Throw Food for Animals, where it multiplies XP.)
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

--//Configs
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local ServerBoostConfig = require(ReplicatedStorage.Shared.Configs.ServerBoostConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Modules
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Services
local MonetizationService = require(ServerScriptService.Server.Monetization.MonetizationService)
-- Injected in Start(): AnimalsService reads GetMultiplier, so requiring it
-- back would cycle.
local AnimalsService

local TEXT = ServerBoostConfig.TEXT

local ServerBoostService = {}

local level = 0
local expiresAt = 0
local lastSyncedRemaining: number? = nil

function ServerBoostService.GetMultiplier(): number
	return if os.time() < expiresAt then ServerBoostConfig.MultiplierFor(level) else 1
end

-- Every placed animal caches its rate in a MoneyPerSecond attribute; bring
-- them in line whenever the multiplier changes.
local function RefreshEveryRate()
	if not AnimalsService then
		return
	end
	for _, player in Players:GetPlayers() do
		AnimalsService.RefreshMoneyPerSecond(player)
	end
end

local function Sync()
	local remaining = math.max(0, expiresAt - os.time())
	if remaining <= 0 and level ~= 0 then
		level = 0
		RefreshEveryRate()
	end
	if lastSyncedRemaining == remaining then
		return
	end
	lastSyncedRemaining = remaining
	Workspace:SetAttribute(ServerBoostConfig.REMAINING_ATTRIBUTE, remaining)
	Workspace:SetAttribute(ServerBoostConfig.MULTIPLIER_ATTRIBUTE, if remaining > 0 then ServerBoostConfig.MultiplierFor(level) else 1)
	Workspace:SetAttribute(
		ServerBoostConfig.NEXT_TIER_ATTRIBUTE,
		if level < ServerBoostConfig.MAX_LEVEL then ServerBoostConfig.MultiplierFor(level + 1) else nil
	)
end

local function OnPurchased(player: Player, tierLevel: number)
	level = math.max(level, tierLevel)
	expiresAt = os.time() + ServerBoostConfig.DURATION
	lastSyncedRemaining = nil
	Sync()
	RefreshEveryRate()

	local multiplier = ServerBoostConfig.MultiplierFor(level)
	Notify.Send(player, "success", TextTemplate.Fill(TEXT.BOUGHT, { multiplier = multiplier }))
	Notify.All("info", TextTemplate.Fill(TEXT.BOUGHT_ALL, { name = player.DisplayName, multiplier = multiplier }))
end

local function OnRequest(player: Player)
	local nextLevel = level + 1
	if nextLevel > ServerBoostConfig.MAX_LEVEL then
		Notify.Send(player, "error", TEXT.MAXED)
		return
	end

	local products = MonetizationConfig.DevProducts.ServerBoost
	local productId = products and products[nextLevel] or 0
	if productId > 0 then
		MonetizationService.PromptPurchaseById(player, productId)
	elseif RunService:IsStudio() then
		OnPurchased(player, nextLevel)
	else
		Notify.Send(player, "error", TEXT.UNAVAILABLE)
	end
end

function ServerBoostService.Start(Services)
	AnimalsService = Services.AnimalsService

	for tierLevel, productId in MonetizationConfig.DevProducts.ServerBoost or {} do
		if productId > 0 then
			MonetizationService.RegisterConsumable(productId, function(player: Player)
				OnPurchased(player, tierLevel)
			end)
		end
	end

	Net:Connect(RemoteConfig.Shop.RequestServerBoost.Name, OnRequest)

	Sync()
	task.spawn(function()
		while true do
			task.wait(ServerBoostConfig.SYNC_INTERVAL)
			Sync()
		end
	end)
end

return ServerBoostService
