--[[
	WeaponValidator

	Decides whether one swing a client reports could really have happened. Every
	fight type (SoloEncounterService, WorldBossService) runs its records through
	here, so a player has one seq counter and one fire budget no matter where
	they're fighting. A record counts when:

	  - it's newer than the last one (no replays)
	  - its weapon is the one WeaponService says is in hand, usable, and has
	    been equipped for at least EQUIP_DELAY
	  - its chain step exists on that weapon
	  - the player's fire-rate budget covers that step's cooldown (see
	    CombatConfig), which is what keeps a client from claiming the strongest
	    chain step on every swing for free

	What the swing hit is each fight type's own business.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)
local WeaponsConfig = require(ReplicatedStorage.Shared.Configs.WeaponsConfig)

--//Modules
local WeaponStats = require(ReplicatedStorage.Shared.Combat.WeaponStats)

--//Services
local WeaponService = require(ServerScriptService.Server.Combat.WeaponService)

local WeaponValidator = {}

local lastSeq: { [Player]: number } = {}
local budgets: { [Player]: { Value: number, At: number } } = {}

-- Spends a swing's cooldown from the player's fire-rate budget, or refuses.
local function spendBudget(player: Player, cooldown: number): boolean
	local clock = os.clock()
	local budget = budgets[player]
	if not budget then
		budget = { Value = CombatConfig.FIRE_BUDGET_MAX, At = clock }
		budgets[player] = budget
	end

	local cost = cooldown * CombatConfig.COOLDOWN_TOLERANCE
	local cap = math.max(CombatConfig.FIRE_BUDGET_MAX, cost)
	budget.Value = math.min(cap, budget.Value + (clock - budget.At))
	budget.At = clock

	if budget.Value < cost then
		return false
	end
	budget.Value -= cost
	return true
end

-- The chain step a record claims, or nil if the weapon has no such step.
local function readStep(weaponConfig, record: any): number?
	local step = record.ChainStep
	if step == nil then
		return 1
	end
	if typeof(step) ~= "number" or step % 1 ~= 0 or step < 1 or step > WeaponStats.ChainLength(weaponConfig) then
		return nil
	end
	return step
end

-- The weapon config and chain step the record may use, or nil if the record
-- doesn't count.
function WeaponValidator.Accept(player: Player, record: any): (any?, number?)
	if typeof(record) ~= "table" or typeof(record.Seq) ~= "number" or typeof(record.WeaponId) ~= "string" then
		return nil, nil
	end
	if record.Seq <= (lastSeq[player] or 0) then
		return nil, nil
	end
	lastSeq[player] = record.Seq

	local weaponId, equippedAt = WeaponService.GetEquipped(player)
	if record.WeaponId ~= weaponId or not WeaponService.CanAttack(player) then
		return nil, nil
	end
	if os.clock() - equippedAt < CombatConfig.EQUIP_DELAY then
		return nil, nil
	end

	local weaponConfig = WeaponsConfig.Items[weaponId]
	local step = weaponConfig and readStep(weaponConfig, record)
	if not step or not spendBudget(player, WeaponStats.Get(weaponConfig, "Cooldown", step)) then
		return nil, nil
	end
	return weaponConfig, step
end

function WeaponValidator.Start()
	Players.PlayerRemoving:Connect(function(player)
		lastSeq[player] = nil
		budgets[player] = nil
	end)
end

return WeaponValidator
