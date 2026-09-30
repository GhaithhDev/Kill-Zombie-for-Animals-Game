--[[
	SoloEncounterService

	The server half of a solo fight. The enemies exist only on the player's
	client (SoloContext); here they are just numbers: an id, a type, health and
	the moment they become hittable. The client sends batched hit records and
	this service decides which ones count:

	  - the record is newer than the last one (no replays)
	  - its weapon is the one WeaponService says is in hand, usable, and has
	    been equipped for at least EQUIP_DELAY
	  - its chain step exists on that weapon
	  - the player's fire-rate budget covers that step's cooldown (see
	    CombatConfig), which is what keeps a client from claiming the strongest
	    chain step on every swing for free
	  - each target exists, is alive, and is past its hittable-after time

	Damage is recalculated here with the same DamageMath the client used, so
	the client never sends a damage number, only the step. Any target the
	server disagrees about gets a resync. An encounter ends when its last enemy dies, or when
	the player dies or respawns.

	Only the Studio test spawn creates encounters for now.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

--//Configs
local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)
local EnemiesConfig = require(ReplicatedStorage.Shared.Configs.EnemiesConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local WeaponsConfig = require(ReplicatedStorage.Shared.Configs.WeaponsConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Modules
local DamageMath = require(ReplicatedStorage.Shared.Combat.DamageMath)
local WeaponStats = require(ReplicatedStorage.Shared.Combat.WeaponStats)

--//Services
local WeaponService = require(ServerScriptService.Server.Combat.WeaponService)

local MAX_RECORDS_PER_BATCH = 20

type EnemyState = {
	Type: string,
	Health: number,
	HittableAt: number,
}

type Encounter = {
	Id: number,
	NextEnemyId: number,
	Enemies: { [number]: EnemyState },
	Alive: number,
	Connections: { RBXScriptConnection },
}

local SoloEncounterService = {}

local encounters: { [Player]: Encounter } = {}
local lastSeq: { [Player]: number } = {}
local budgets: { [Player]: { Value: number, At: number } } = {}
local nextEncounterId = 0

local function endEncounter(player: Player, encounter: Encounter)
	if encounters[player] ~= encounter then
		return
	end
	encounters[player] = nil
	for _, connection in encounter.Connections do
		connection:Disconnect()
	end
	Net:RemoteEvent(RemoteConfig.Combat.EncounterEnded.Name):FireClient(player, encounter.Id)
end

local function getOrStartEncounter(player: Player, humanoid: Humanoid): Encounter
	local existing = encounters[player]
	if existing then
		return existing
	end

	nextEncounterId += 1
	local encounter: Encounter = {
		Id = nextEncounterId,
		NextEnemyId = 0,
		Enemies = {},
		Alive = 0,
		Connections = {},
	}
	encounters[player] = encounter

	table.insert(encounter.Connections, humanoid.Died:Connect(function()
		endEncounter(player, encounter)
	end))
	table.insert(encounter.Connections, player.CharacterRemoving:Connect(function()
		endEncounter(player, encounter)
	end))
	return encounter
end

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
local function acceptRecord(player: Player, record: any): (any?, number?)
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

local function readTargets(record: any, limit: number): { number }
	local targets = {}
	if typeof(record) ~= "table" or typeof(record.Targets) ~= "table" then
		return targets
	end
	for _, id in record.Targets do
		if #targets >= limit then
			break
		end
		if typeof(id) == "number" and not table.find(targets, id) then
			table.insert(targets, id)
		end
	end
	return targets
end

local function onSoloHits(player: Player, encounterId: any, records: any)
	if typeof(encounterId) ~= "number" or typeof(records) ~= "table" then
		return
	end
	local encounter = encounters[player]
	-- A batch from an encounter that already ended is expected (the last
	-- swing's flush can cross EncounterEnded) and is simply dropped.
	if not encounter or encounter.Id ~= encounterId then
		return
	end

	local now = Workspace:GetServerTimeNow()
	local resync: { [number]: true } = {}

	for index, record in records do
		if index > MAX_RECORDS_PER_BATCH then
			break
		end

		local weaponConfig, step = acceptRecord(player, record)
		if not weaponConfig or not step then
			for _, id in readTargets(record, MAX_RECORDS_PER_BATCH) do
				resync[id] = true
			end
			continue
		end

		local targets = readTargets(record, WeaponStats.Get(weaponConfig, "MaxTargets", step))
		local damage = DamageMath.Compute(weaponConfig, step)
		for _, id in targets do
			local enemy = encounter.Enemies[id]
			if not enemy or enemy.Health <= 0 then
				continue
			end
			if now < enemy.HittableAt then
				resync[id] = true
				continue
			end
			enemy.Health -= damage
			if enemy.Health <= 0 then
				encounter.Alive -= 1
			end
		end
	end

	local resyncRemote = Net:RemoteEvent(RemoteConfig.Combat.EnemyResync.Name)
	for id in resync do
		local enemy = encounter.Enemies[id]
		if enemy then
			resyncRemote:FireClient(player, encounter.Id, id, math.max(enemy.Health, 0))
		end
	end

	if encounter.Alive <= 0 then
		endEncounter(player, encounter)
	end
end

local function onSpawnTestEnemies(player: Player)
	if not RunService:IsStudio() then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health <= 0 then
		return
	end

	local test = CombatConfig.TEST_ENCOUNTER
	local enemyConfig = EnemiesConfig.Items[test.Enemy]
	local encounter = getOrStartEncounter(player, humanoid)
	local now = Workspace:GetServerTimeNow()

	local spawned = {}
	for i = 1, test.Count do
		encounter.NextEnemyId += 1
		local id = encounter.NextEnemyId
		local angle = math.random() * math.pi * 2
		local radius = test.MinRadius + math.random() * (test.MaxRadius - test.MinRadius)
		local spawnAt = now + (i - 1) * test.SpawnSpacing

		encounter.Enemies[id] = {
			Type = test.Enemy,
			Health = enemyConfig.MaxHealth,
			HittableAt = spawnAt + CombatConfig.HITTABLE_AFTER,
		}
		encounter.Alive += 1

		table.insert(spawned, {
			Id = id,
			Type = test.Enemy,
			Position = root.Position + Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius),
			SpawnAt = spawnAt,
		})
	end

	Net:RemoteEvent(RemoteConfig.Combat.EnemiesSpawned.Name):FireClient(player, encounter.Id, spawned)
end

function SoloEncounterService.Start()
	Net:Connect(RemoteConfig.Combat.SoloHits.Name, onSoloHits)
	Net:Connect(RemoteConfig.Combat.SpawnTestEnemies.Name, onSpawnTestEnemies)

	Players.PlayerRemoving:Connect(function(player)
		local encounter = encounters[player]
		if encounter then
			for _, connection in encounter.Connections do
				connection:Disconnect()
			end
		end
		encounters[player] = nil
		lastSeq[player] = nil
		budgets[player] = nil
	end)
end

return SoloEncounterService
