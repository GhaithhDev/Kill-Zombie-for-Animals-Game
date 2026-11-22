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

	A player with guaranteed crits left (the CritGuaranteed attribute, set by
	CritService.Guarantee) crits on every hit until they're spent, whatever the
	roll. The server spends them as it decides; the client counts the ones it
	has shown but the server hasn't spent yet, so it shows the same crits.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local CritConfig = require(ReplicatedStorage.Shared.Configs.CritConfig)

local Crit = {}

-- Client: the guaranteed crits shown but not yet spent by the server, by
-- "seq:target", and the attribute's value when last read.
local shownGuaranteed: { [string]: boolean } = {}
local unspentShown = 0
local lastGuaranteed = 0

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

-- `player`'s guaranteed crits left, from the attribute the server keeps.
function Crit.GuaranteedOf(player: Player): number
	local left = player:GetAttribute(CritConfig.ATTRIBUTES.GUARANTEED)
	return if typeof(left) == "number" then left else 0
end

-- Client: guaranteed crits the local player can still show, after the ones
-- shown that the server hasn't spent yet.
local function guaranteedToShow(player: Player): number
	local left = Crit.GuaranteedOf(player)
	if left < lastGuaranteed then
		unspentShown = math.max(0, unspentShown - (lastGuaranteed - left))
	elseif left > lastGuaranteed then
		-- A fresh grant.
		unspentShown = 0
		table.clear(shownGuaranteed)
	end
	lastGuaranteed = left
	return left - unspentShown
end

-- Client: whether the local player's attack `seq` crits `targetKey`, as the
-- server will roll it. False until the server has sent the seed.
function Crit.ForLocal(seq: number?, targetKey: number): boolean
	local player = Players.LocalPlayer
	local seed = player and player:GetAttribute(CritConfig.ATTRIBUTES.SEED)
	if typeof(seed) ~= "number" or typeof(seq) ~= "number" then
		return false
	end
	local key = `{seq}:{targetKey}`
	if shownGuaranteed[key] then
		return true
	end
	if guaranteedToShow(player) > 0 then
		shownGuaranteed[key] = true
		unspentShown += 1
		return true
	end
	return Crit.Roll(seed, seq, targetKey, Crit.ChanceOf(player))
end

return Crit
