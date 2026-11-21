--[[
	BossShopService

	The Boss Shop's purchases (BossShopConfig): a player asks for an item by
	its Id (BossShop.Buy); the server checks it exists and that they aren't
	asking faster than BUY_COOLDOWN, takes its Price in Boss Tokens
	(BossTokenService) and pays its Reward through RewardsService. A mystery
	animal is rolled before the tokens are taken, so a sale either pays or
	takes nothing. Every item's Reward is checked at load.
	Returns (ok, message) to the client, and toasts the result.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local BossShopConfig = require(ReplicatedStorage.Shared.Configs.BossShopConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Modules
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Services
local BossTokenService = require(ServerScriptService.Server.Currency.BossTokenService)
local RewardsService = require(ServerScriptService.Server.Rewards.RewardsService)

local TEXT = BossShopConfig.TEXT

local BossShopService = {}

local lastBuyAt: { [Player]: number } = {}

local function onBuy(player: Player, itemId: any): (boolean, string?)
	if typeof(itemId) ~= "string" then
		return false
	end
	local item = BossShopConfig.ById[itemId]
	if not item then
		return false
	end
	local clock = os.clock()
	if clock - (lastBuyAt[player] or -math.huge) < BossShopConfig.BUY_COOLDOWN then
		return false
	end
	lastBuyAt[player] = clock

	-- Settled before any tokens move: a mystery animal is rolled now, so a
	-- roll that finds nothing refuses the sale instead of taking the tokens.
	local reward = RewardsService.RollReward(item.Reward, RewardsService.GetProgress(player))
	if not RewardsService.IsValid(reward) then
		Notify.Send(player, "error", TEXT.FAILED)
		return false, TEXT.FAILED
	end
	if not BossTokenService.TrySpend(player, item.Price) then
		Notify.Send(player, "error", TEXT.TOO_POOR)
		return false, TEXT.TOO_POOR
	end
	-- No refund on an error: part of the reward may already be paid, and
	-- refunding that would hand out the item for free.
	local ok, problem = pcall(RewardsService.Grant, player, reward)
	if not ok then
		warn(`[BossShop] {player.Name} paid for {item.Id} but the grant errored: {problem}`)
	end
	local message = TextTemplate.Fill(TEXT.BOUGHT, { name = item.Name })
	Notify.Send(player, "success", message)
	return true, message
end

function BossShopService.Start()
	-- A typo'd item is a config bug: stop at load rather than sell it.
	for id, item in BossShopConfig.ById do
		assert(RewardsService.IsValid(item.Reward), `BossShopConfig item {id} has an invalid Reward`)
	end
	Net:Handle(RemoteConfig.BossShop.Buy.Name, onBuy)
	Players.PlayerRemoving:Connect(function(player)
		lastBuyAt[player] = nil
	end)
end

return BossShopService
