--[[
	WorldBossRewards

	What a world boss fight pays (WorldBossConfig.REWARDS), from what each
	player did in it: their share of all the damage players dealt the boss,
	the animals they freed and the enemies they killed, plus a flat amount
	for taking part, all scaled down when the boss escapes. Pays the tokens
	(BossTokenService) and returns the rows the results screen shows, best
	first.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local WorldBossConfig = require(ReplicatedStorage.Shared.Configs.WorldBossConfig)

--//Services
local BossTokenService = require(ServerScriptService.Server.Currency.BossTokenService)

local REWARDS = WorldBossConfig.REWARDS

export type Stats = { Damage: number, Rescued: number, Kills: number }
export type Row = { UserId: number, Name: string, Damage: number, Rescued: number, Kills: number, Tokens: number }

local WorldBossRewards = {}

-- Tokens for one player's `stats`, out of `totalDamage` dealt by everyone.
function WorldBossRewards.TokensFor(stats: Stats, totalDamage: number, result: string): number
	local share = if totalDamage > 0 then stats.Damage / totalDamage else 0
	local raw = REWARDS.PARTICIPATION
		+ REWARDS.DAMAGE_SHARE * share
		+ REWARDS.PER_RESCUE * stats.Rescued
		+ math.min(REWARDS.PER_KILL * stats.Kills, REWARDS.MAX_KILL_TOKENS)
	local scale = if result == "Defeated" then 1 else REWARDS.ESCAPED_SHARE
	return math.floor(raw * scale + 0.5)
end

-- Whether `player` earned anything: still in the fight at its end, or did
-- something before leaving (so joining and leaving at once pays nothing).
local function earned(player: Player, stats: Stats, stillIn: { [Player]: any }): boolean
	return stillIn[player] ~= nil or stats.Damage > 0 or stats.Rescued > 0 or stats.Kills > 0
end

-- Pays everyone in `statsBy` still in the game who earned it (`stillIn`:
-- the fight's participants at its end), and returns the rows.
function WorldBossRewards.Pay(statsBy: { [Player]: Stats }, stillIn: { [Player]: any }, result: string): { Row }
	local totalDamage = 0
	for _, stats in statsBy do
		totalDamage += stats.Damage
	end
	local rows = {}
	for player, stats in statsBy do
		if player.Parent == nil or not earned(player, stats, stillIn) then
			continue
		end
		local tokens = WorldBossRewards.TokensFor(stats, totalDamage, result)
		BossTokenService.Add(player, tokens)
		table.insert(rows, {
			UserId = player.UserId,
			Name = player.DisplayName,
			Damage = math.floor(stats.Damage),
			Rescued = stats.Rescued,
			Kills = stats.Kills,
			Tokens = tokens,
		})
	end
	table.sort(rows, function(a, b)
		return a.Tokens > b.Tokens
	end)
	return rows
end

return WorldBossRewards
