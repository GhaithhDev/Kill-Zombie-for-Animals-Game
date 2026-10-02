--[[
	EncounterContext

	The client half of area fights (EncounterService). It holds every fight
	the local player's party has running, wherever they are, builds a model
	for each enemy and draws it where the server says it is, a little in the
	past (INTERPOLATION_DELAY) so there's always a position on each side to
	blend between. Each enemy is stuck to the ground under it here; the server
	only knows X and Z.

	Hits are decided on what the player sees (the weapon's fire mode finds
	what it touched, through ContextRouter) and are trusted on the spot so
	every effect plays instantly. Each one is held as pending damage
	until the server answers: its health updates settle it, HitsRejected undoes
	it. An enemy's health is the server's health minus this player's pending
	damage, so a teammate's hits never make one of ours bounce back.

	Hits by other party members arrive as health updates and get the same
	flash, damage number and death pop.

	Enemy attacks on players are the server's (EncounterService); this only
	shows them. When one starts, its kind (Shared.Combat.EnemyAttacks) draws
	it every frame, on the same delayed clock as the enemy's movement. Each
	enemy plays its idle or walk animation as it stands or moves
	(EnemyAnimations).
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

--//Configs
local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)
local EncounterConfig = require(ReplicatedStorage.Shared.Configs.EncounterConfig)
local EnemiesConfig = require(ReplicatedStorage.Shared.Configs.EnemiesConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local WeaponsConfig = require(ReplicatedStorage.Shared.Configs.WeaponsConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Signal = require(ReplicatedStorage.Shared.Packages.Signal)
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

--//Modules
local DamageMath = require(script.Parent.DamageMath)
local EncounterSnapshot = require(script.Parent.EncounterSnapshot)
local EnemyAnimations = require(script.Parent.EnemyAnimations)
local EnemyAttacks = require(script.Parent.EnemyAttacks)
local EnemyBrain = require(script.Parent.EnemyBrain)
local Effects = require(script.Parent.Juice.Effects)
local JuiceDirector = require(script.Parent.Juice.JuiceDirector)

local EnemyModels = ReplicatedStorage.Shared.Assets.Enemies

local ENEMY_ID_ATTRIBUTE = "EnemyId"
local MAX_SAMPLES = 6
local GROUND_PROBE_EXTRA = 10
-- How quickly the speed that picks idle or walk follows the real one (per
-- second), so a nudge doesn't flicker the animation.
local SPEED_SMOOTHING = 10
local JUICE = EncounterConfig.JUICE

local localPlayer = Players.LocalPlayer

local function serverNow(): number
	return Workspace:GetServerTimeNow()
end

------------------------------------------------------------------------
-- Enemy: what targeting, hits and juice get handed
------------------------------------------------------------------------

local Enemy = {}
Enemy.__index = Enemy

function Enemy:GetPosition(): Vector3
	return self.RenderPosition
end

-- Knockback from the local player's hit, shown at once. The server applies
-- the same shove to its own copy, and this one fades as that arrives.
function Enemy:Push(velocity: Vector3)
	self.KnockVelocity += velocity * (self.Config.KnockbackTaken or 1)
	self.KnockHoldUntil = os.clock() + EncounterConfig.KNOCKBACK_PREDICTION_HOLD
end

-- The server's health minus this player's hits it hasn't answered yet.
function Enemy:GetHealth(): number
	return self.ServerHealth - self.PendingDamage
end

-- The ground height at a point of its area, for attacks' effects.
function Enemy:GroundAt(x: number, z: number): number
	local encounter = self.Context.Encounters[self.EncounterId]
	if not encounter then
		return self.RenderPosition.Y - self.HipHeight
	end
	return self.Context:_GroundY(encounter, x, z)
end

------------------------------------------------------------------------
-- EncounterContext
------------------------------------------------------------------------

local EncounterContext = {}
EncounterContext.__index = EncounterContext

function EncounterContext.new()
	local self = setmetatable({
		Trove = Trove.new(),
		Encounters = {}, -- [encounterId] = { Id, Area, Wave, Phase, FloorY, TopY }
		Enemies = {}, -- [enemyId] = Enemy
		PendingHits = {}, -- [seq] = { At, Entries = { { Enemy, Damage } } }
		Buffer = {}, -- hit records waiting for the next flush
		SinceFlush = 0,
		RenderClock = nil :: number?,
		HitsRemote = Net:RemoteEvent(RemoteConfig.Combat.Hits.Name),

		-- (encounter): it appeared, or its wave or phase changed.
		EncounterChanged = Signal.new(),
		-- (encounter, reason): it's gone ("Cleared", "Abandoned", "Removed").
		EncounterEnded = Signal.new(),
	}, EncounterContext)

	local folder = self.Trove:Add(Instance.new("Folder"))
	folder.Name = "EncounterEnemies"
	folder.Parent = Workspace
	self.Folder = folder

	-- RespectCanCollide keeps enemies off invisible trigger and zone parts.
	self.GroundParams = RaycastParams.new()
	self.GroundParams.FilterType = Enum.RaycastFilterType.Exclude
	self.GroundParams.RespectCanCollide = true

	self:_Listen()
	self.Trove:Connect(RunService.Heartbeat, function(dt)
		self:_Step(dt)
	end)
	return self
end

------------------------------------------------------------------------
-- Enemies
------------------------------------------------------------------------

function EncounterContext:_GroundY(encounter, x: number, z: number): number
	local exclude = { self.Folder }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	self.GroundParams.FilterDescendantsInstances = exclude

	local origin = Vector3.new(x, encounter.TopY, z)
	local result = Workspace:Raycast(origin, Vector3.new(0, encounter.FloorY - encounter.TopY - GROUND_PROBE_EXTRA, 0), self.GroundParams)
	return if result then result.Position.Y else encounter.FloorY
end

function EncounterContext:_AddSample(enemy, t: number, x: number, z: number, yaw: number)
	local encounter = self.Encounters[enemy.EncounterId]
	if not encounter then
		return
	end
	local samples = enemy.Samples
	local sample = { T = t, Position = Vector3.new(x, self:_GroundY(encounter, x, z), z), Yaw = yaw }

	local index = #samples + 1
	while index > 1 and samples[index - 1].T > t do
		index -= 1
	end
	table.insert(samples, index, sample)
	while #samples > MAX_SAMPLES do
		table.remove(samples, 1)
	end
end

-- `data` comes from the server: { Id, Type, X, Z, SpawnAt, Health, MaxHealth, IsBoss }.
function EncounterContext:_AddEnemy(encounterId: number, data)
	local existing = self.Enemies[data.Id]
	if existing then
		-- Moved here from another fight (a merge): same model, new owner.
		existing.EncounterId = encounterId
		existing.ServerHealth = data.Health
		existing.MaxHealth = data.MaxHealth
		return
	end

	local config = EnemiesConfig.Items[data.Type]
	local template = config and EnemyModels:FindFirstChild(config.Model)
	if not template then
		warn(`EncounterContext: no model for enemy type {data.Type}`)
		return
	end

	local enemy = setmetatable({
		Id = data.Id,
		EncounterId = encounterId,
		Type = data.Type,
		Config = config,
		Template = template,
		Radius = config.Radius,
		IsBoss = data.IsBoss == true,
		ServerHealth = data.Health,
		MaxHealth = data.MaxHealth,
		PendingDamage = 0,
		SpawnAt = data.SpawnAt,
		HittableAt = data.SpawnAt + CombatConfig.HITTABLE_AFTER,
		Alive = data.Health > 0,
		Samples = {},
		RenderPosition = Vector3.new(data.X, 0, data.Z),
		KnockOffset = Vector3.zero,
		KnockVelocity = Vector3.zero,
		KnockHoldUntil = 0,
		-- The attack being drawn: Name, Config, Kind, Plan, StartAt, LandsAt
		-- and State (the kind's own).
		Attack = nil,
		Model = nil,
		Root = nil,
		-- From the root's centre down to the model's lowest point.
		HipHeight = 0,
		Animations = nil :: EnemyAnimations.EnemyAnimations?,
		-- Smoothed ground speed and last drawn spot, for idle or walk.
		Speed = 0,
		LastPosition = nil :: Vector3?,
		CorpseThread = nil,
		Context = self,
	}, Enemy)
	self.Enemies[data.Id] = enemy
	self:_AddSample(enemy, data.SpawnAt, data.X, data.Z, 0)
end

function EncounterContext:_BuildModel(enemy)
	local model = enemy.Template:Clone()
	model:SetAttribute(ENEMY_ID_ATTRIBUTE, enemy.Id)
	local first = enemy.Samples[1]
	local position = if first then first.Position else enemy.RenderPosition
	model:PivotTo(CFrame.new(position))
	model.Parent = self.Folder
	enemy.Model = model
	enemy.Root = model.PrimaryPart
	-- To the lowest point, not the root's bottom, so a rig's legs reach the
	-- ground.
	local boxCFrame, boxSize = model:GetBoundingBox()
	enemy.HipHeight = enemy.Root.Position.Y - (boxCFrame.Position.Y - boxSize.Y / 2)
	enemy.RenderPosition = position + Vector3.new(0, enemy.HipHeight, 0)
	enemy.LastPosition = nil
	enemy.Animations = EnemyAnimations.new(model, enemy.Config)
end

-- Stops the attack being drawn: it finished, the enemy died or is going.
function EncounterContext:_EndAttack(enemy)
	local attack = enemy.Attack
	if not attack then
		return
	end
	enemy.Attack = nil
	if attack.Kind.Stop then
		attack.Kind.Stop(enemy, attack)
	end
end

function EncounterContext:_DestroyModel(enemy)
	self:_EndAttack(enemy)
	if enemy.CorpseThread then
		task.cancel(enemy.CorpseThread)
		enemy.CorpseThread = nil
	end
	if enemy.Model then
		enemy.Model:Destroy()
		enemy.Model = nil
		enemy.Root = nil
		enemy.Animations = nil
	end
end

-- Gone without a death (its fight ended or moved away from this player). One
-- already dying keeps its model until the death effects finish.
function EncounterContext:_Forget(enemy)
	self.Enemies[enemy.Id] = nil
	if not enemy.CorpseThread then
		self:_DestroyModel(enemy)
	end
end

-- `effects` plays the flash-free death pop, for a kill that didn't come from
-- this player's weapon (whose own juice already played it).
function EncounterContext:_Kill(enemy, effects: boolean)
	enemy.Alive = false
	enemy.KnockVelocity = Vector3.zero
	self:_EndAttack(enemy)
	if effects and enemy.Model then
		Effects.DeathPop(enemy.Model, enemy.RenderPosition, JUICE.DEATH_COLOR, JUICE.DEATH_PARTICLES)
	end
	if enemy.CorpseThread then
		task.cancel(enemy.CorpseThread)
	end
	enemy.CorpseThread = task.delay(CombatConfig.CORPSE_TIME, function()
		enemy.CorpseThread = nil
		if enemy.Model then
			enemy.Model:Destroy()
			enemy.Model = nil
			enemy.Root = nil
			enemy.Animations = nil
		end
		-- A dead enemy only leaves for good once the server agrees it's dead.
		if enemy.ServerHealth <= 0 and self.Enemies[enemy.Id] == enemy then
			self.Enemies[enemy.Id] = nil
		end
	end)
end

-- Brings a predicted kill back when the server disagrees.
function EncounterContext:_Revive(enemy)
	self:_DestroyModel(enemy)
	enemy.Alive = true
	if serverNow() >= enemy.SpawnAt then
		self:_BuildModel(enemy)
	end
end

-- Settles what's shown with the latest health.
function EncounterContext:_SettleLife(enemy, killEffects: boolean)
	if self.Enemies[enemy.Id] ~= enemy then
		return
	end
	local health = enemy:GetHealth()
	if health <= 0 and enemy.Alive then
		self:_Kill(enemy, killEffects)
	elseif health > 0 and not enemy.Alive and enemy.ServerHealth > 0 then
		self:_Revive(enemy)
	elseif enemy.ServerHealth <= 0 and not enemy.Alive and not enemy.CorpseThread then
		self.Enemies[enemy.Id] = nil
	end
end

------------------------------------------------------------------------
-- Pending hits
------------------------------------------------------------------------

function EncounterContext:_ResolvePending(seq: number, enemyId: number): boolean
	local pending = self.PendingHits[seq]
	if not pending then
		return false
	end
	for i, entry in pending.Entries do
		if entry.Enemy.Id == enemyId then
			entry.Enemy.PendingDamage -= entry.Damage
			table.remove(pending.Entries, i)
			if #pending.Entries == 0 then
				self.PendingHits[seq] = nil
			end
			return true
		end
	end
	return false
end

function EncounterContext:_ExpirePending()
	local clock = os.clock()
	for seq, pending in self.PendingHits do
		if clock - pending.At > EncounterConfig.PENDING_HIT_TIMEOUT then
			self.PendingHits[seq] = nil
			for _, entry in pending.Entries do
				entry.Enemy.PendingDamage -= entry.Damage
				self:_SettleLife(entry.Enemy, false)
			end
		end
	end
end

------------------------------------------------------------------------
-- Server messages
------------------------------------------------------------------------

function EncounterContext:_OnSync(state)
	local encounter = self.Encounters[state.Id]
	if not encounter then
		encounter = { Id = state.Id }
		self.Encounters[state.Id] = encounter
	end
	encounter.Area = state.Area
	encounter.Wave = state.Wave
	encounter.Phase = state.Phase
	encounter.FloorY = state.FloorY
	encounter.TopY = state.TopY

	local listed = {}
	for _, data in state.Enemies do
		listed[data.Id] = true
		self:_AddEnemy(state.Id, data)
	end
	for id, enemy in self.Enemies do
		if enemy.EncounterId == state.Id and not listed[id] then
			self:_Forget(enemy)
		end
	end
	self.EncounterChanged:Fire(encounter)
end

function EncounterContext:_OnEnded(encounterId: number, reason: string)
	local encounter = self.Encounters[encounterId]
	if not encounter then
		return
	end
	self.Encounters[encounterId] = nil
	for _, enemy in self.Enemies do
		if enemy.EncounterId == encounterId then
			self:_Forget(enemy)
		end
	end
	self.EncounterEnded:Fire(encounter, reason)
end

function EncounterContext:_OnHealth(encounterId: number, changes)
	for _, change in changes do
		local enemy = self.Enemies[change.Id]
		if not enemy or enemy.EncounterId ~= encounterId then
			continue
		end
		enemy.ServerHealth = change.Health
		enemy.MaxHealth = change.MaxHealth

		local mine = change.By == localPlayer.UserId
		if mine and change.Seq then
			self:_ResolvePending(change.Seq, enemy.Id)
		end

		local byTeammate = change.By ~= nil and not mine
		local wasAlive = enemy.Alive
		if byTeammate and enemy.Model and wasAlive then
			Effects.Flash(enemy.Model, JUICE.HIT_FLASH_COLOR, JUICE.HIT_FLASH_DURATION)
			JuiceDirector.DamageNumber(
				enemy,
				change.Damage or 0,
				enemy.RenderPosition + Vector3.new(0, enemy.HipHeight, 0),
				change.Health <= 0
			)
		end
		self:_SettleLife(enemy, byTeammate)
	end
end

function EncounterContext:_OnRejected(list)
	for _, rejection in list do
		if self:_ResolvePending(rejection.Seq, rejection.Id) then
			local enemy = self.Enemies[rejection.Id]
			if enemy then
				self:_SettleLife(enemy, false)
			end
		end
	end
end

function EncounterContext:_OnAttack(encounterId: number, enemyId: number, name: string, startAt: number, landsAt: number, plan)
	local enemy = self.Enemies[enemyId]
	if not enemy or enemy.EncounterId ~= encounterId or not enemy.Alive then
		return
	end
	local config = enemy.Config.Attacks and enemy.Config.Attacks[name]
	if not config then
		return
	end
	self:_EndAttack(enemy)
	enemy.Attack = {
		Name = name,
		Config = config,
		Kind = EnemyAttacks[config.Kind],
		Plan = plan,
		StartAt = startAt,
		LandsAt = landsAt,
		State = {},
	}
end

function EncounterContext:_OnSnapshot(packet)
	local t, encounterId, entries = EncounterSnapshot.Decode(packet)
	if not t or not entries then
		return
	end
	for _, entry in entries do
		local enemy = self.Enemies[entry.Id]
		if enemy and enemy.EncounterId == encounterId then
			self:_AddSample(enemy, t, entry.X, entry.Z, entry.Yaw)
		end
	end
end

function EncounterContext:_Listen()
	local combat = RemoteConfig.Combat
	self.Trove:Connect(Net:RemoteEvent(combat.EncounterSync.Name).OnClientEvent, function(state)
		self:_OnSync(state)
	end)
	self.Trove:Connect(Net:RemoteEvent(combat.EncounterPhase.Name).OnClientEvent, function(encounterId, phase)
		local encounter = self.Encounters[encounterId]
		if encounter then
			encounter.Wave = phase.Wave
			encounter.Phase = phase.Phase
			self.EncounterChanged:Fire(encounter)
		end
	end)
	self.Trove:Connect(Net:RemoteEvent(combat.EncounterEnded.Name).OnClientEvent, function(encounterId, reason)
		self:_OnEnded(encounterId, reason)
	end)
	self.Trove:Connect(Net:RemoteEvent(combat.EnemiesSpawned.Name).OnClientEvent, function(encounterId, list)
		if self.Encounters[encounterId] then
			for _, data in list do
				self:_AddEnemy(encounterId, data)
			end
		end
	end)
	self.Trove:Connect(Net:RemoteEvent(combat.EnemyHealth.Name).OnClientEvent, function(encounterId, changes)
		self:_OnHealth(encounterId, changes)
	end)
	self.Trove:Connect(Net:RemoteEvent(combat.HitsRejected.Name).OnClientEvent, function(list)
		self:_OnRejected(list)
	end)
	self.Trove:Connect(Net:UnreliableRemoteEvent(combat.EnemySnapshot.Name).OnClientEvent, function(packet)
		self:_OnSnapshot(packet)
	end)
	self.Trove:Connect(Net:RemoteEvent(combat.EnemyAttack.Name).OnClientEvent, function(encounterId, enemyId, name, startAt, landsAt, plan)
		self:_OnAttack(encounterId, enemyId, name, startAt, landsAt, plan)
	end)
end

------------------------------------------------------------------------
-- Drawing
------------------------------------------------------------------------

local function sampleAt(samples, t: number): (Vector3, number)
	local first = samples[1]
	if t <= first.T or #samples == 1 then
		return first.Position, first.Yaw
	end
	local last = samples[#samples]
	if t >= last.T then
		return last.Position, last.Yaw
	end
	for i = 1, #samples - 1 do
		local a, b = samples[i], samples[i + 1]
		if t >= a.T and t <= b.T then
			local alpha = if b.T > a.T then (t - a.T) / (b.T - a.T) else 1
			local turn = (b.Yaw - a.Yaw + math.pi) % (math.pi * 2) - math.pi
			return a.Position:Lerp(b.Position, alpha), a.Yaw + turn * alpha
		end
	end
	return last.Position, last.Yaw
end

function EncounterContext:_AdvanceClock(dt: number): number
	local target = serverNow() - EncounterConfig.INTERPOLATION_DELAY
	local clock = self.RenderClock
	if not clock or target - clock > 1 then
		clock = target
	elseif not JuiceDirector.IsFrozen() then
		-- Hit-stop holds the clock; afterwards it runs faster until it's back.
		clock = math.min(target, clock + dt * EncounterConfig.CATCH_UP_SPEED)
	end
	self.RenderClock = clock
	return clock
end

function EncounterContext:_Draw(enemy, clock: number, now: number, dt: number, frozen: boolean)
	if not frozen then
		enemy.KnockOffset += enemy.KnockVelocity * dt
		enemy.KnockVelocity *= math.exp(-EnemyBrain.KNOCKBACK_DECAY * dt)
		if os.clock() > enemy.KnockHoldUntil then
			enemy.KnockOffset *= math.exp(-EncounterConfig.KNOCKBACK_PREDICTION_FADE * dt)
		end
	end

	local position, yaw = sampleAt(enemy.Samples, clock)
	local emerge = math.clamp((now - enemy.SpawnAt) / CombatConfig.HITTABLE_AFTER, 0, 1)
	local sink = (1 - emerge) * enemy.HipHeight * 2
	local center = position + enemy.KnockOffset + Vector3.new(0, enemy.HipHeight - sink, 0)
	local pose = CFrame.new(center) * CFrame.Angles(0, yaw, 0)
	local attack = enemy.Attack
	if attack then
		local offset, done = attack.Kind.Draw(enemy, attack, clock, now)
		if offset then
			pose *= offset
		end
		if done then
			self:_EndAttack(enemy)
		end
	end
	enemy.Root.CFrame = pose
	enemy.RenderPosition = center

	if enemy.Animations and not frozen and dt > 0 then
		-- Only moving forward counts: enemies walk the way they face, while
		-- knockback and crowding shove them backward or sideways.
		local last = enemy.LastPosition or position
		local forward = CFrame.Angles(0, yaw, 0).LookVector
		local speed = math.max(0, (position - last):Dot(forward)) / dt
		enemy.Speed += (speed - enemy.Speed) * math.min(1, dt * SPEED_SMOOTHING)
		enemy.Animations:SetMoving(enemy.Speed > JUICE.WALK_ANIMATION_MIN_SPEED)
	end
	enemy.LastPosition = position
end

function EncounterContext:_Step(dt: number)
	local now = serverNow()
	local clock = self:_AdvanceClock(dt)
	local frozen = JuiceDirector.IsFrozen()

	for _, enemy in self.Enemies do
		if not enemy.Alive then
			continue
		end
		if not enemy.Model and now >= enemy.SpawnAt then
			self:_BuildModel(enemy)
		end
		if enemy.Root then
			self:_Draw(enemy, clock, now, dt, frozen)
		end
	end

	self:_ExpirePending()
	self.SinceFlush += dt
	if self.SinceFlush >= CombatConfig.HIT_FLUSH_INTERVAL then
		self.SinceFlush = 0
		self:_Flush()
	end
end

function EncounterContext:_Flush()
	if #self.Buffer == 0 then
		return
	end
	self.HitsRemote:FireServer(self.Buffer)
	self.Buffer = {}
end

------------------------------------------------------------------------
-- Combat context
------------------------------------------------------------------------

function EncounterContext:GetTargets(): { any }
	local now = serverNow()
	local targets = {}
	for _, enemy in self.Enemies do
		if enemy.Alive and enemy.Root and now >= enemy.HittableAt then
			table.insert(targets, enemy)
		end
	end
	return targets
end

function EncounterContext:GetHittable(): { Instance }
	return { self.Folder }
end

function EncounterContext:TargetOf(part: BasePart): any?
	-- The enemy's model is the Folder's child the part sits under.
	local node: Instance? = part
	while node and node.Parent ~= self.Folder do
		node = node.Parent
	end
	local enemy = node and self.Enemies[node:GetAttribute(ENEMY_ID_ATTRIBUTE)]
	if enemy and enemy.Alive and serverNow() >= enemy.HittableAt then
		return enemy
	end
	return nil
end

-- The record waiting to be sent for this attack: a gun's projectiles land
-- over several frames, and they all go up together when they can.
function EncounterContext:_RecordFor(intent)
	for _, record in self.Buffer do
		if record.Seq == intent.Seq then
			return record
		end
	end
	local record = {
		Seq = intent.Seq,
		WeaponId = intent.WeaponId,
		ChainStep = intent.ChainStep,
		Targets = {},
	}
	table.insert(self.Buffer, record)
	return record
end

function EncounterContext:ApplyHits(intent, contacts: { any }): { any }
	local weaponConfig = WeaponsConfig.Items[intent.WeaponId]
	if not weaponConfig then
		return {}
	end
	local damage = DamageMath.Compute(weaponConfig, intent.ChainStep)

	-- One hit per enemy, however many of the contacts struck it.
	local hits = {}
	local hitOf = {}
	for _, contact in contacts do
		local enemy = contact.Target
		-- Pellets that land on an enemy already done for this frame aren't sent.
		if enemy:GetHealth() <= 0 then
			continue
		end
		enemy.PendingDamage += damage

		local pending = self.PendingHits[intent.Seq]
		if not pending then
			pending = { At = 0, Entries = {} }
			self.PendingHits[intent.Seq] = pending
		end
		pending.At = os.clock()
		table.insert(pending.Entries, { Enemy = enemy, Damage = damage })
		table.insert(self:_RecordFor(intent).Targets, enemy.Id)

		local hit = hitOf[enemy]
		if not hit then
			hit = {
				Target = enemy,
				Damage = 0,
				Count = 0,
				Position = enemy.RenderPosition + Vector3.new(0, enemy.HipHeight, 0),
				Contact = contact.Position,
				Killed = false,
				-- Trusted on the spot; the server undoes the rare one it refuses.
				Confirmed = true,
			}
			hitOf[enemy] = hit
			table.insert(hits, hit)
		end
		hit.Damage += damage
		hit.Count += 1
	end

	for _, hit in hits do
		if hit.Target:GetHealth() <= 0 then
			hit.Killed = true
			self:_Kill(hit.Target, false)
		end
	end
	return hits
end

------------------------------------------------------------------------
-- For the HUD
------------------------------------------------------------------------

-- The party's fight in this area, if it has one.
function EncounterContext:GetEncounterIn(areaName: string)
	for _, encounter in self.Encounters do
		if encounter.Area == areaName then
			return encounter
		end
	end
	return nil
end

-- The fight's living boss, if one is up.
function EncounterContext:GetBoss(encounterId: number)
	for _, enemy in self.Enemies do
		if enemy.EncounterId == encounterId and enemy.IsBoss and enemy.Alive then
			return enemy
		end
	end
	return nil
end

function EncounterContext:Destroy()
	for _, enemy in self.Enemies do
		self:_DestroyModel(enemy)
	end
	table.clear(self.Enemies)
	self.Trove:Destroy()
end

return EncounterContext
