--!strict
--[[
	KillCash

	Pays Cash for kills. EncounterService calls Pay as an enemy dies to a
	player's hit. In an area fight every party member standing in the area is
	paid the stage's amount (KillCashConfig.For; a boss pays its multiple), so
	nobody steals kills. In an event fight (the world boss) the minions pay
	each member standing in the arena what an ordinary zombie pays on their
	own best stage; the boss pays Boss Tokens, not Cash.

	The Cash lands at once, without a showcase card; each receiver's client is
	told (Combat.KillCash): coins fly to them and a "+720" flies into their
	Cash counter, which shows the Cash as it lands (KillCashController).

	Tunables: KillCashConfig.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local KillCashConfig = require(ReplicatedStorage.Shared.Configs.KillCashConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Services
local AreaUnlockService = require(ServerScriptService.Server.Combat.AreaUnlockService)
local CurrencyService = require(ServerScriptService.Server.Currency.CurrencyService)

local KillCash = {}

local function pay(player: Player, amount: number, position: Vector3, isBoss: boolean)
	if amount <= 0 then
		return
	end
	CurrencyService.AddQuietly(player, amount)
	Net:RemoteEvent(RemoteConfig.Combat.KillCash.Name):FireClient(player, position, amount, isBoss)
end

-- An enemy of an area fight in `stage` died to a hit; `receivers` are the
-- members standing in it. `position` is where it died (X/Z; Y is the floor).
function KillCash.PayStage(stage: string, isBoss: boolean, position: Vector3, receivers: { Player })
	local amount = KillCashConfig.For(stage, isBoss)
	for _, player in receivers do
		pay(player, amount, position, isBoss)
	end
end

-- A minion of an event fight died to a hit: each receiver is paid an
-- ordinary kill on their own best stage.
function KillCash.PayEvent(position: Vector3, receivers: { Player })
	for _, player in receivers do
		pay(player, KillCashConfig.For(AreaUnlockService.GetBestArea(player), false), position, false)
	end
end

return KillCash
