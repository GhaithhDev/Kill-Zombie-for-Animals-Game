--[[
	SharedContext

	The client half of the world boss fight. Unlike a solo fight, nothing here
	is decided on the client: the boss, its health and whether a hit counts all
	belong to the server (WorldBossService). A swing that the client sees
	touching the boss is sent up right away and returned as a predicted hit, so
	flashes and sounds play instantly; its damage number waits for the server's
	confirmation.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local WeaponsConfig = require(ReplicatedStorage.Shared.Configs.WeaponsConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

--//Modules
local DamageMath = require(script.Parent.DamageMath)

-- A prediction the server never answers (rejected, or lost to a leave) is
-- dropped after this long.
local PENDING_TIMEOUT = 3

------------------------------------------------------------------------
-- The boss as a target
------------------------------------------------------------------------

local BossTarget = {}
BossTarget.__index = BossTarget

function BossTarget:GetPosition(): Vector3
	return self.Root.Position
end

------------------------------------------------------------------------
-- SharedContext
------------------------------------------------------------------------

local SharedContext = {}
SharedContext.__index = SharedContext

-- `state` is ReplicatedStorage.WorldBossState; the boss can only be hit while
-- its Phase is Fighting.
function SharedContext.new(bossModel: Model, state: Instance)
	local self = setmetatable({
		Trove = Trove.new(),
		State = state,
		Pending = {}, -- [seq] = { Hit, At }
		AttackRemote = Net:RemoteEvent(RemoteConfig.WorldBoss.Attack.Name),
		Boss = setmetatable({
			Id = "Boss",
			Model = bossModel,
			Root = bossModel.PrimaryPart,
			Radius = bossModel:GetAttribute("Radius") or 0,
			Alive = false,
		}, BossTarget),
	}, SharedContext)

	self.OverlapParams = OverlapParams.new()
	self.OverlapParams.FilterType = Enum.RaycastFilterType.Include
	self.OverlapParams.FilterDescendantsInstances = { bossModel }

	self.Trove:Connect(Net:RemoteEvent(RemoteConfig.WorldBoss.HitConfirmed.Name).OnClientEvent, function(seq, damage)
		local pending = self.Pending[seq]
		if not pending then
			return
		end
		self.Pending[seq] = nil
		local hit = pending.Hit
		hit.Damage = damage
		hit.Confirmed = true
		if hit.OnConfirmed then
			hit.OnConfirmed()
		end
	end)

	return self
end

function SharedContext:_UpdateAlive(): boolean
	local model = self.Boss.Model
	local alive = model.Parent ~= nil
		and self.State:GetAttribute("Phase") == "Fighting"
		and (model:GetAttribute("Health") or 0) > 0
	self.Boss.Alive = alive
	return alive
end

function SharedContext:GetTargets(): { any }
	return if self:_UpdateAlive() then { self.Boss } else {}
end

function SharedContext:ResolveAttack(intent, query): { any }
	local weaponConfig = WeaponsConfig.Items[intent.WeaponId]
	if not weaponConfig or not self:_UpdateAlive() then
		return {}
	end
	if #Workspace:GetPartBoundsInBox(query.CFrame, query.Size, self.OverlapParams) == 0 then
		return {}
	end

	self.AttackRemote:FireServer({
		Seq = intent.Seq,
		WeaponId = intent.WeaponId,
		ChainStep = intent.ChainStep,
	})

	local clock = os.clock()
	for seq, pending in self.Pending do
		if clock - pending.At > PENDING_TIMEOUT then
			self.Pending[seq] = nil
		end
	end

	local hit = {
		Target = self.Boss,
		Damage = DamageMath.Compute(weaponConfig, intent.ChainStep),
		-- Where the swing met the boss, so numbers appear on the attacker's side.
		Position = query.CFrame.Position + Vector3.new(0, 2, 0),
		-- The boss's death belongs to the whole fight, not to one weapon's
		-- kill juice (see WorldBossController).
		Killed = false,
		Confirmed = false,
	}
	self.Pending[intent.Seq] = { Hit = hit, At = clock }
	return { hit }
end

function SharedContext:Destroy()
	self.Trove:Destroy()
	table.clear(self.Pending)
end

return SharedContext
