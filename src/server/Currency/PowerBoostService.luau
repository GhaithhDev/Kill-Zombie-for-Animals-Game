--[[
	PowerBoostService

	The timed x2 Power boost (PowerBoostConfig), granted by the "PowerBoost"
	reward type (RewardsService.Grant; the Boss Shop sells it). Like
	MoneyBoostService it saves a wall-clock expiry in the profile, so it
	survives a rejoin, and a grant adds to whatever time is left.

	The expiry goes on the PowerBoostEndsAt Player attribute, which
	Combat/PowerBoost reads on both sides to double the player's damage. The
	remaining seconds are synced for the HUD.ActiveEvents icon
	(ActiveBoostsConfig).

	It also keeps the Power2xPass Player attribute (the 2x Power pass,
	BoostPassesConfig.Power2x) in line with ownership: on join and on a grant.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local BoostPassesConfig = require(ReplicatedStorage.Shared.Configs.BoostPassesConfig)
local PowerBoostConfig = require(ReplicatedStorage.Shared.Configs.PowerBoostConfig)

--//Services
local DataManager = require(ServerScriptService.Server.Data.Manager)
local MonetizationService = require(ServerScriptService.Server.Monetization.MonetizationService)

local PASS = BoostPassesConfig.Power2x

local PowerBoostService = {}

local lastSyncedRemaining: { [Player]: number } = {}

local function expiresAt(player: Player): number
	return DataManager.Get(player, PowerBoostConfig.EXPIRES_AT_KEY) or 0
end

local function publish(player: Player)
	local endsAt = expiresAt(player)
	player:SetAttribute(PowerBoostConfig.ENDS_AT_ATTRIBUTE, if endsAt > os.time() then endsAt else nil)
end

function PowerBoostService.HasActiveBoost(player: Player): boolean
	return os.time() < expiresAt(player)
end

-- Silent, like MoneyBoostService.Grant: every caller toasts the whole reward.
function PowerBoostService.Grant(player: Player, durationMinutes: number)
	if type(durationMinutes) ~= "number" or durationMinutes <= 0 then
		warn(`PowerBoostService: refusing a {tostring(durationMinutes)}-minute grant for {player.Name}`)
		return
	end
	local newExpiresAt = math.max(expiresAt(player), os.time()) + durationMinutes * 60
	DataManager.Set(player, PowerBoostConfig.EXPIRES_AT_KEY, newExpiresAt)
	publish(player)
end

local function publishPass(player: Player)
	local owns = MonetizationService.OwnsPass(player, "Boosts", PASS.PassId)
	player:SetAttribute(PowerBoostConfig.PASS_ATTRIBUTE, if owns then true else nil)
end

function PowerBoostService.Start()
	MonetizationService.RegisterPassGrantedHandler("Boosts", PASS.PassId, publishPass)
	task.spawn(function()
		while true do
			task.wait(PowerBoostConfig.SYNC_INTERVAL)
			for _, player in Players:GetPlayers() do
				if not DataManager.GetData(player) then
					continue
				end
				local remaining = math.max(0, math.floor(expiresAt(player) - os.time()))
				local previous = lastSyncedRemaining[player]
				if previous ~= remaining then
					lastSyncedRemaining[player] = remaining
					DataManager.SyncToClient(player, PowerBoostConfig.REMAINING_KEY, remaining)
					-- First sync after join, or the tick it ran out on.
					if previous == nil or remaining == 0 then
						publish(player)
					end
					if previous == nil then
						publishPass(player)
					end
				end
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		lastSyncedRemaining[player] = nil
	end)
end

return PowerBoostService
