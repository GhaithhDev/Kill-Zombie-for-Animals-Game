--!strict
--[[
	CritService

	The server's side of critical hits. Each player gets a random crit seed on
	join (the CritSeed Player attribute) and a crit chance from the ladder
	steps they own (CritChance and CritStep), so their client can roll each hit
	the way the server will (Combat/Crit) and show a crit at once.

	Decide is the server's word on a hit: EncounterService (area fights and
	the world boss's event fight) asks it for every target a shot claims. It rolls the same numbers as the
	client, keeps the answer on the shot so every pellet on that target agrees,
	and refuses a crit the player's budget can't pay for (CritConfig.BUDGET),
	because a client that knows its rolls could otherwise skip shot Seqs until
	one crits. Guaranteed crits (Guarantee: a new player's first fight) come
	first and skip the roll and the budget.

	The ladder (CritConfig.LADDER) is sold one step at a time: a step counts
	only once every step before it is owned, and the shop refuses to prompt
	any step but the next (ShopService.SetPurchaseCheck). Owned steps are
	saved by name like every pass (MonetizationService).
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local CritConfig = require(ReplicatedStorage.Shared.Configs.CritConfig)

--//Modules
local Crit = require(ReplicatedStorage.Shared.Combat.Crit)

--//Services
local DataManager = require(ServerScriptService.Server.Data.Manager)
local MonetizationService = require(ServerScriptService.Server.Monetization.MonetizationService)
local ShopService = require(ServerScriptService.Server.Monetization.ShopService)

local ATTRIBUTES = CritConfig.ATTRIBUTES
local CATEGORY = CritConfig.PASS_CATEGORY
local BUDGET = CritConfig.BUDGET
-- Seeds stay under 2^31 so Combat/Crit's mix stays an exact integer.
local MAX_SEED = 2 ^ 31 - 1

local CritService = {}

local seedRandom = Random.new()
-- Crits each player may still land (CritConfig.BUDGET).
local budgets: { [Player]: number } = {}

-- Ladder steps that count for `player`: the unbroken run from the first.
local function stepOf(player: Player): number
	local step = 0
	for index, entry in CritConfig.LADDER do
		if not MonetizationService.OwnsPass(player, CATEGORY, entry.PassId) then
			break
		end
		step = index
	end
	return step
end

local function refresh(player: Player)
	local step = stepOf(player)
	player:SetAttribute(ATTRIBUTES.STEP, step)
	player:SetAttribute(ATTRIBUTES.CHANCE, CritConfig.ChanceAt(step))
end

-- The pass `player` may buy next, or nil once the ladder is maxed.
function CritService.NextPassId(player: Player): string?
	local entry = CritConfig.LADDER[stepOf(player) + 1]
	return entry and entry.PassId
end

-- Whether `shot` (WeaponValidator) by `player` crits `targetKey` (the
-- enemy's id). Asked once the target is claimed; the
-- first answer for a target sticks for the rest of the shot.
function CritService.Decide(player: Player, shot: any, targetKey: number): boolean
	local decided = shot.Crits[targetKey]
	if decided ~= nil then
		return decided
	end
	local guaranteed = Crit.GuaranteedOf(player)
	if guaranteed > 0 then
		player:SetAttribute(ATTRIBUTES.GUARANTEED, guaranteed - 1)
		shot.Crits[targetKey] = true
		return true
	end
	local seed = player:GetAttribute(ATTRIBUTES.SEED)
	local chance = Crit.ChanceOf(player)
	local crit = typeof(seed) == "number" and Crit.Roll(seed, shot.Seq, targetKey, chance)
	if chance < 1 then
		local budget = math.min(BUDGET.CAP, (budgets[player] or BUDGET.CAP) + chance * BUDGET.SLACK)
		if crit and budget >= 1 then
			budget -= 1
		elseif crit then
			crit = false
		end
		budgets[player] = budget
	end
	shot.Crits[targetKey] = crit
	return crit
end

-- Makes `player`'s next `count` hits crit whatever the roll (a new player's
-- first fight). Never lowers what they have left.
function CritService.Guarantee(player: Player, count: number)
	if count > Crit.GuaranteedOf(player) then
		player:SetAttribute(ATTRIBUTES.GUARANTEED, count)
	end
end

local function setupPlayer(player: Player)
	player:SetAttribute(ATTRIBUTES.SEED, seedRandom:NextInteger(1, MAX_SEED))
	-- The base chance until the saved passes load.
	player:SetAttribute(ATTRIBUTES.STEP, 0)
	player:SetAttribute(ATTRIBUTES.CHANCE, CritConfig.BASE_CHANCE)
	DataManager.YieldUntilLoadedOrReleased(player)
	if player:IsDescendantOf(Players) then
		refresh(player)
	end
end

function CritService.Start()
	for _, entry in CritConfig.LADDER do
		MonetizationService.RegisterPassGrantedHandler(CATEGORY, entry.PassId, refresh)
	end
	-- Also refreshes the attributes: a grant whose save couldn't be confirmed
	-- fires no handler, and a click from the stale button heals it.
	ShopService.SetPurchaseCheck(CATEGORY, function(player: Player, passId: string): boolean
		refresh(player)
		return passId == CritService.NextPassId(player)
	end)

	for _, player in Players:GetPlayers() do
		task.spawn(setupPlayer, player)
	end
	Players.PlayerAdded:Connect(setupPlayer)
	Players.PlayerRemoving:Connect(function(player)
		budgets[player] = nil
	end)
end

return CritService
