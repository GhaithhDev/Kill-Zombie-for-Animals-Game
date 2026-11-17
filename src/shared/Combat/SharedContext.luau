--[[
	SharedContext

	The client half of the world boss fight. The boss is a real server model,
	and it, its health and whether a hit counts all belong to the server
	(WorldBossService). A swing or shot that the client sees touching the boss
	is sent up right away and returned as a predicted hit, so flashes and
	sounds play instantly; its damage number waits for the server's
	confirmation. A gun's pellets that land in the same frame go up as one
	record with their Count.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

--//Modules
local AttackConfig = require(script.Parent.AttackConfig)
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
		-- [seq] = { At, Hits }: hits sent and not yet confirmed, oldest first
		-- (a gun's shot can send several).
		Pending = {},
		AttackRemote = Net:RemoteEvent(RemoteConfig.WorldBoss.Attack.Name),
		Boss = setmetatable({
			Id = "Boss",
			Model = bossModel,
			Root = bossModel.PrimaryPart,
			Radius = bossModel:GetAttribute("Radius") or 0,
			Alive = false,
		}, BossTarget),
	}, SharedContext)

	self.Trove:Connect(Net:RemoteEvent(RemoteConfig.WorldBoss.HitConfirmed.Name).OnClientEvent, function(seq, damage)
		local pending = self.Pending[seq]
		if not pending then
			return
		end
		local hit = table.remove(pending.Hits, 1)
		if #pending.Hits == 0 then
			self.Pending[seq] = nil
		end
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

function SharedContext:GetHittable(): { Instance }
	return { self.Boss.Model }
end

function SharedContext:TargetOf(part: BasePart): any?
	if part:IsDescendantOf(self.Boss.Model) and self:_UpdateAlive() then
		return self.Boss
	end
	return nil
end

-- Every contact is on the boss, so they make one hit.
function SharedContext:ApplyHits(intent, contacts: { any }): { any }
	local weaponConfig = AttackConfig.Of(intent.WeaponId, intent.Strike)
	if not weaponConfig or not self:_UpdateAlive() then
		return {}
	end
	local count = #contacts
	-- A blast (FireModes/Explosive) is one contact carrying its falloff and
	-- the point it burst at, which the server checks the boss against.
	local blast = contacts[1].Blast
	local scale = contacts[1].Scale
	-- An Area strike's shape (FireModes/Area), checked against the boss.
	local shape = contacts[1].Shape

	self.AttackRemote:FireServer({
		Seq = intent.Seq,
		WeaponId = intent.WeaponId,
		ChainStep = intent.ChainStep,
		Strike = intent.Strike,
		Count = count,
		Blast = blast,
		Origin = shape and shape.Origin,
		Direction = shape and shape.Direction,
	})

	local clock = os.clock()
	for seq, pending in self.Pending do
		if clock - pending.At > PENDING_TIMEOUT then
			self.Pending[seq] = nil
		end
	end

	local contact = contacts[1].Position
	local hit = {
		Target = self.Boss,
		Damage = (if scale then DamageMath.Scaled(weaponConfig, intent.ChainStep, scale) else DamageMath.Compute(weaponConfig, intent.ChainStep))
			* count,
		Count = count,
		-- Where the attack met the boss, so numbers appear on the attacker's side.
		Position = contact + Vector3.new(0, 2, 0),
		Contact = contact,
		Blast = blast,
		-- The boss's death belongs to the whole fight, not to one weapon's
		-- kill juice (see WorldBossController).
		Killed = false,
		Confirmed = false,
	}
	local pending = self.Pending[intent.Seq]
	if not pending then
		pending = { At = clock, Hits = {} }
		self.Pending[intent.Seq] = pending
	end
	pending.At = clock
	table.insert(pending.Hits, hit)
	return { hit }
end

function SharedContext:Destroy()
	self.Trove:Destroy()
	table.clear(self.Pending)
end

return SharedContext
