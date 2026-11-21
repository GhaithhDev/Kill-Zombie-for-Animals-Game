--[[
	BossTokenService

	Boss Tokens: the currency world boss fights pay (WorldBossService) and
	the Boss Shop spends (BossShopService). Saved in the profile under
	BossShopConfig.DATA_KEY; DataManager copies it to the player's PlayerData
	folder, which the HUD counter reads.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local BossShopConfig = require(ReplicatedStorage.Shared.Configs.BossShopConfig)

--//Services
local DataManager = require(ServerScriptService.Server.Data.Manager)

local KEY = BossShopConfig.DATA_KEY

local BossTokenService = {}

function BossTokenService.Get(player: Player): number
	return DataManager.Get(player, KEY) or 0
end

-- Adds `amount` (a whole number, at least 0). False if the profile isn't loaded.
function BossTokenService.Add(player: Player, amount: number): boolean
	amount = math.max(math.floor(amount), 0)
	if amount == 0 then
		return DataManager.GetData(player) ~= nil
	end
	return DataManager.Add(player, KEY, amount)
end

-- Takes `cost` if the player has it. False (and nothing taken) otherwise.
function BossTokenService.TrySpend(player: Player, cost: number): boolean
	if cost < 0 or BossTokenService.Get(player) < cost then
		return false
	end
	return DataManager.Add(player, KEY, -cost)
end

return BossTokenService
