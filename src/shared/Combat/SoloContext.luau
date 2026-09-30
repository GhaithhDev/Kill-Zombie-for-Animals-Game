--[[
	SoloContext

	The client half of a solo fight. Its enemies exist only on this client: it
	spawns them, moves them and decides what each swing hits, so the fight
	feels instant. The server holds their health only as numbers
	(SoloEncounterService), so every hit is also recorded and sent up in
	batches for the server to check and apply. When the server disagrees about
	an enemy's health it sends a resync and this context corrects itself.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

--//Configs
local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)
local EnemiesConfig = require(ReplicatedStorage.Shared.Configs.EnemiesConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local WeaponsConfig = require(ReplicatedStorage.Shared.Configs.WeaponsConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

--//Modules
local DamageMath = require(script.Parent.DamageMath)
local EnemyBrain = require(script.Parent.EnemyBrain)
local JuiceDirector = require(script.Parent.Juice.JuiceDirector)
local WeaponStats = require(script.Parent.WeaponStats)

local EnemyModels = ReplicatedStorage.Shared.Assets.Enemies

local ENEMY_ID_ATTRIBUTE = "EnemyId"

------------------------------------------------------------------------
-- Enemy: what targeting, hits and juice get handed
------------------------------------------------------------------------

local Enemy = {}
Enemy.__index = Enemy

function Enemy:GetPosition(): Vector3
	return self.Root.Position
end

function Enemy:Push(velocity: Vector3)
	self.Knockback += velocity
end

------------------------------------------------------------------------
-- SoloContext
------------------------------------------------------------------------

local SoloContext = {}
SoloContext.__index = SoloContext

function SoloContext.new(encounterId: number)
	local self = setmetatable({
		Id = encounterId,
		Trove = Trove.new(),
		Enemies = {}, -- [enemyId] = Enemy
		Buffer = {}, -- hit records waiting for the next flush
		SinceFlush = 0,
		HitsRemote = Net:RemoteEvent(RemoteConfig.Combat.SoloHits.Name),
	}, SoloContext)

	local folder = self.Trove:Add(Instance.new("Folder"))
	folder.Name = "SoloEnemies"
	folder.Parent = Workspace
	self.Folder = folder

	self.OverlapParams = OverlapParams.new()
	self.OverlapParams.FilterType = Enum.RaycastFilterType.Include
	self.OverlapParams.FilterDescendantsInstances = { folder }

	-- RespectCanCollide keeps enemies off invisible trigger and zone parts.
	self.GroundParams = RaycastParams.new()
	self.GroundParams.FilterType = Enum.RaycastFilterType.Exclude
	self.GroundParams.RespectCanCollide = true

	self.Trove:Connect(RunService.Heartbeat, function(dt)
		self:_Step(dt)
	end)

	return self
end

function SoloContext:_Spawn(enemy)
	local model = enemy.Template:Clone()
	model:SetAttribute(ENEMY_ID_ATTRIBUTE, enemy.Id)
	model:PivotTo(CFrame.new(enemy.LastPosition))
	model.Parent = self.Folder
	enemy.Model = model
	enemy.Root = model.PrimaryPart
	enemy.HipHeight = enemy.Root.Size.Y / 2
end

-- `list` entries come straight from the server: { Id, Type, Position, SpawnAt }.
function SoloContext:AddEnemies(list: { any })
	for _, data in list do
		local config = EnemiesConfig.Items[data.Type]
		local template = config and EnemyModels:FindFirstChild(config.Model)
		if not template then
			warn(`SoloContext: no model for enemy type {data.Type}`)
			continue
		end

		self.Enemies[data.Id] = setmetatable({
			Id = data.Id,
			Config = config,
			Template = template,
			Health = config.MaxHealth,
			SpawnAt = data.SpawnAt,
			HittableAt = data.SpawnAt + CombatConfig.HITTABLE_AFTER,
			LastPosition = data.Position,
			Alive = true,
			Spawned = false,
			Emerge = 0,
			Knockback = Vector3.zero,
		}, Enemy)
	end
end

function SoloContext:_Step(dt: number)
	local now = Workspace:GetServerTimeNow()
	local moving = {}

	for _, enemy in self.Enemies do
		if not enemy.Spawned and now >= enemy.SpawnAt then
			enemy.Spawned = true
			self:_Spawn(enemy)
		end
		if enemy.Spawned and enemy.Alive then
			enemy.Emerge = math.clamp((now - enemy.SpawnAt) / CombatConfig.HITTABLE_AFTER, 0, 1)
			table.insert(moving, enemy)
		end
	end

	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root and not JuiceDirector.IsFrozen() then
		local exclude = { self.Folder }
		for _, player in Players:GetPlayers() do
			if player.Character then
				table.insert(exclude, player.Character)
			end
		end
		self.GroundParams.FilterDescendantsInstances = exclude
		EnemyBrain.Step(moving, root.Position, dt, self.GroundParams)
	end

	for _, enemy in moving do
		enemy.LastPosition = enemy.Root.Position
	end

	self.SinceFlush += dt
	if self.SinceFlush >= CombatConfig.HIT_FLUSH_INTERVAL then
		self.SinceFlush = 0
		self:_Flush()
	end
end

function SoloContext:_Flush()
	if #self.Buffer == 0 then
		return
	end
	self.HitsRemote:FireServer(self.Id, self.Buffer)
	self.Buffer = {}
end

function SoloContext:_Kill(enemy)
	enemy.Alive = false
	enemy.Knockback = Vector3.zero
	enemy.CorpseThread = task.delay(CombatConfig.CORPSE_TIME, function()
		enemy.CorpseThread = nil
		if enemy.Model then
			enemy.Model:Destroy()
		end
	end)
end

function SoloContext:GetTargets(): { any }
	local now = Workspace:GetServerTimeNow()
	local targets = {}
	for _, enemy in self.Enemies do
		if enemy.Alive and enemy.Spawned and now >= enemy.HittableAt then
			table.insert(targets, enemy)
		end
	end
	return targets
end

function SoloContext:ResolveAttack(intent, query): { any }
	local weaponConfig = WeaponsConfig.Items[intent.WeaponId]
	if not weaponConfig then
		return {}
	end

	local now = Workspace:GetServerTimeNow()
	local struck = {}
	local seen = {}
	for _, part in Workspace:GetPartBoundsInBox(query.CFrame, query.Size, self.OverlapParams) do
		local enemy = self.Enemies[part.Parent and part.Parent:GetAttribute(ENEMY_ID_ATTRIBUTE)]
		if enemy and not seen[enemy] and enemy.Alive and now >= enemy.HittableAt then
			seen[enemy] = true
			table.insert(struck, enemy)
		end
	end

	-- The target the swing was aimed at always makes the cut, then whoever is
	-- closest to the middle of the hitbox.
	local center = query.CFrame.Position
	table.sort(struck, function(a, b)
		local aIsTarget, bIsTarget = a.Id == intent.TargetId, b.Id == intent.TargetId
		if aIsTarget ~= bIsTarget then
			return aIsTarget
		end
		return (a.Root.Position - center).Magnitude < (b.Root.Position - center).Magnitude
	end)

	local step = intent.ChainStep
	local damage = DamageMath.Compute(weaponConfig, step)
	local hits = {}
	local ids = {}
	for i = 1, math.min(#struck, WeaponStats.Get(weaponConfig, "MaxTargets", step)) do
		local enemy = struck[i]
		enemy.Health -= damage
		local killed = enemy.Health <= 0
		if killed then
			self:_Kill(enemy)
		end
		table.insert(ids, enemy.Id)
		table.insert(hits, {
			Target = enemy,
			Damage = damage,
			Position = enemy.Root.Position + Vector3.new(0, enemy.HipHeight, 0),
			Killed = killed,
			-- Solo hits are trusted on the spot; the server corrects the rare
			-- one it rejects with a resync.
			Confirmed = true,
		})
	end

	if #ids > 0 then
		table.insert(self.Buffer, {
			Seq = intent.Seq,
			WeaponId = intent.WeaponId,
			ChainStep = step,
			Targets = ids,
		})
	end
	return hits
end

-- The server's health for an enemy wins over this client's prediction.
function SoloContext:Resync(enemyId: number, health: number)
	local enemy = self.Enemies[enemyId]
	if not enemy then
		return
	end
	enemy.Health = health

	if health > 0 and not enemy.Alive then
		if enemy.CorpseThread then
			task.cancel(enemy.CorpseThread)
			enemy.CorpseThread = nil
		end
		if enemy.Model then
			enemy.Model:Destroy()
		end
		enemy.Alive = true
		self:_Spawn(enemy)
	elseif health <= 0 and enemy.Alive then
		self:_Kill(enemy)
	end
end

function SoloContext:Destroy()
	for _, enemy in self.Enemies do
		if enemy.CorpseThread then
			task.cancel(enemy.CorpseThread)
		end
	end
	self.Trove:Destroy()
end

return SoloContext
