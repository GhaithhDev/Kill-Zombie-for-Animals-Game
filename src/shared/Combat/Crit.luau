--!strict
--[[
	Crit

	The critical hit roll, the same on client and server. Whether a hit crits
	comes from the attacker's seed (a server-picked number on the
	CritConfig.ATTRIBUTES.SEED Player attribute), the attack's Seq and what was
	hit (an area enemy's id, 0 for the world boss), so the client shows a crit
	the moment it lands and the server, rolling the same numbers, agrees. The
	server has the last word (CritService.Decide: a budget stops a client from
	skipping Seqs to land only crits), and its health updates carry the result.

	Every pellet of one attack that strikes the same target shares its roll.
	The damage itself is DamageMath.Critical.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local CritConfig = require(ReplicatedStorage.Shared.Configs.CritConfig)

local Crit = {}

-- Spreads Seq and target apart in the seed. Kept small enough that the sum
-- stays an exact integer (seed < 2^31, Seq < 2^31).
local SEQ_SPREAD = 7919
local TARGET_SPREAD = 104729

-- Whether the hit on `targetKey` by attack `seq` crits, for a player with
-- `seed` and `chance` (0-1).
function Crit.Roll(seed: number, seq: number, targetKey: number, chance: number): boolean
	if chance <= 0 then
		return false
	end
	if chance >= 1 then
		return true
	end
	local mixed = math.floor(seed) + math.floor(seq) * SEQ_SPREAD + math.floor(targetKey) * TARGET_SPREAD
	return Random.new(mixed):NextNumber() < chance
end

-- `player`'s crit chance (0-1), from the attribute the server keeps.
function Crit.ChanceOf(player: Player): number
	local chance = player:GetAttribute(CritConfig.ATTRIBUTES.CHANCE)
	return if typeof(chance) == "number" then chance else CritConfig.BASE_CHANCE
end

-- Client: whether the local player's attack `seq` crits `targetKey`, as the
-- server will roll it. False until the server has sent the seed.
function Crit.ForLocal(seq: number?, targetKey: number): boolean
	local player = Players.LocalPlayer
	local seed = player and player:GetAttribute(CritConfig.ATTRIBUTES.SEED)
	if typeof(seed) ~= "number" or typeof(seq) ~= "number" then
		return false
	end
	return Crit.Roll(seed, seq, targetKey, Crit.ChanceOf(player))
end

return Crit
