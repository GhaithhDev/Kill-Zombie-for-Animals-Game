--[[
	ServerBoostService

	Server-wide, escalating, timed multipliers, one per ServerBoostConfig.Kinds
	entry - not per-player data, so each kind's state (level/expiresAt) lives
	here, not in DataManager. Buying tier N of a kind (its DevProducts list,
	index N = that tier's product) raises its level to at least N and restarts
	a fresh DURATION window.
	  Cash   lands in AnimalsService.GetAnimalMoneyPerSecond next to the Money2x
	         pass and the timed x2 (GetMultiplier()).
	  Power  is read from its Workspace attribute by Combat/PowerBoost on both
	         sides, doubling (and more) every player's damage.

	Synced to clients through each kind's Workspace attributes, which the Shop
	tiles and HUD.ActiveEvents read (ActiveBoostsConfig "Server" scope).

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

type State = { Level: number, ExpiresAt: number, LastSyncedRemaining: number? }

local states: { [string]: State } = {}
for kindName in ServerBoostConfig.Kinds do
	states[kindName] = { Level = 0, ExpiresAt = 0, LastSyncedRemaining = nil }
end

-- The running multiplier of a kind ("Cash" when none is given).
function ServerBoostService.GetMultiplier(kindName: string?): number
	local state = states[kindName or "Cash"]
	if not state or os.time() >= state.ExpiresAt then
		return 1
	end
	return ServerBoostConfig.MultiplierFor(state.Level)
end

-- Every placed animal caches its rate in a MoneyPerSecond attribute; bring
-- them in line whenever the cash multiplier changes.
local function RefreshEveryRate(kindName: string)
	if kindName ~= "Cash" or not AnimalsService then
		return
	end
	for _, player in Players:GetPlayers() do
		AnimalsService.RefreshMoneyPerSecond(player)
	end
end

local function Sync(kindName: string)
	local kind = ServerBoostConfig.Kinds[kindName]
	local state = states[kindName]
	local remaining = math.max(0, state.ExpiresAt - os.time())
	if remaining <= 0 and state.Level ~= 0 then
		state.Level = 0
		RefreshEveryRate(kindName)
	end
	if state.LastSyncedRemaining == remaining then
		return
	end
	state.LastSyncedRemaining = remaining
	Workspace:SetAttribute(kind.RemainingAttribute, remaining)
	Workspace:SetAttribute(kind.MultiplierAttribute, if remaining > 0 then ServerBoostConfig.MultiplierFor(state.Level) else 1)
	Workspace:SetAttribute(
		kind.NextTierAttribute,
		if state.Level < ServerBoostConfig.MAX_LEVEL then ServerBoostConfig.MultiplierFor(state.Level + 1) else nil
	)
end

local function OnPurchased(player: Player, kindName: string, tierLevel: number)
	local kind = ServerBoostConfig.Kinds[kindName]
	local state = states[kindName]
	state.Level = math.max(state.Level, tierLevel)
	state.ExpiresAt = os.time() + ServerBoostConfig.DURATION
	state.LastSyncedRemaining = nil
	Sync(kindName)
	RefreshEveryRate(kindName)

	local multiplier = ServerBoostConfig.MultiplierFor(state.Level)
	Notify.Send(player, "success", TextTemplate.Fill(kind.BoughtText, { multiplier = multiplier }))
	Notify.All("info", TextTemplate.Fill(kind.BoughtAllText, { name = player.DisplayName, multiplier = multiplier }))
end

local function OnRequest(player: Player, kindName: any)
	if type(kindName) ~= "string" or not ServerBoostConfig.Kinds[kindName] then
		return
	end
	local kind = ServerBoostConfig.Kinds[kindName]
	local nextLevel = states[kindName].Level + 1
	if nextLevel > ServerBoostConfig.MAX_LEVEL then
		Notify.Send(player, "error", TEXT.MAXED)
		return
	end

	local products = MonetizationConfig.DevProducts[kind.Products]
	local productId = products and products[nextLevel] or 0
	if productId > 0 then
		MonetizationService.PromptPurchaseById(player, productId)
	elseif RunService:IsStudio() then
		OnPurchased(player, kindName, nextLevel)
	else
		Notify.Send(player, "error", TEXT.UNAVAILABLE)
	end
end

function ServerBoostService.Start(Services)
	AnimalsService = Services.AnimalsService

	for kindName, kind in ServerBoostConfig.Kinds do
		for tierLevel, productId in MonetizationConfig.DevProducts[kind.Products] or {} do
			if productId > 0 then
				MonetizationService.RegisterConsumable(productId, function(player: Player)
					OnPurchased(player, kindName, tierLevel)
				end)
			end
		end
		Sync(kindName)
	end

	Net:Connect(RemoteConfig.Shop.RequestServerBoost.Name, OnRequest)

	task.spawn(function()
		while true do
			task.wait(ServerBoostConfig.SYNC_INTERVAL)
			for kindName in ServerBoostConfig.Kinds do
				Sync(kindName)
			end
		end
	end)
end

return ServerBoostService
