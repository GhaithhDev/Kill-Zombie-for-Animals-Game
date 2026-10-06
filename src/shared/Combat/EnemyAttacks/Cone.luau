--[[
	Cone

	The enemy breathes (bile, frost...) over a cone in front of it: it turns to
	the nearest member within Range of its edge and locks that direction, and
	as the hit lands it hits everyone within Range of its edge and Angle
	degrees wide around that direction. A slice of a circle on the ground
	(Common/GroundSector) shows the cone, filling outward, so players can step
	behind it or to the side.

	Give it Ticks and a TickInterval (EnemiesConfig) to breathe over time:
	every tick hits whoever is in the cone then.

	It glows and rears back through the wind-up, then lurches forward and
	breathes a spray of particles from its mouth (Common/Mouth) along the
	cone. The spray starts HitDelay seconds before the first hit (still at
	Windup), so the particles are on their way when the damage lands, and
	stops at the last tick. It faces the cone until the attack ends (Step).
	Its look is in EnemyAttacksConfig.Kinds.Cone.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local EnemiesConfig = require(ReplicatedStorage.Shared.Configs.EnemiesConfig)
local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local GroundSector = require(script.Parent.Common.GroundSector)
local Impact = require(script.Parent.Common.Impact)
local JuiceDirector = require(script.Parent.Parent.Juice.JuiceDirector)
local Lean = require(script.Parent.Common.Lean)
local Mouth = require(script.Parent.Common.Mouth)
local WindupGlow = require(script.Parent.Common.WindupGlow)

local FLAT = Vector3.new(1, 0, 1)

local get = EnemyAttacksConfig.Get

local Cone = {}

------------------------------------------------------------------------
-- Server
------------------------------------------------------------------------

function Cone.Validate(config, where: string)
	for _, field in { "Range", "Angle" } do
		if typeof(config[field]) ~= "number" then
			error(`{where}: a Cone attack needs a {field}`)
		end
	end
	if config.Angle <= 0 or config.Angle >= 360 then
		error(`{where}: a Cone attack's Angle must be between 0 and 360 degrees`)
	end
	local hitDelay = get(config, "HitDelay")
	if hitDelay < 0 or hitDelay >= config.Windup then
		error(`{where}: its HitDelay must be at least 0 and shorter than its Windup, or it breathes before it starts`)
	end
end

-- Studs from the enemy's centre to the far edge of the cone.
local function reachOf(enemy, config): number
	return config.Range + (enemy.Config.Radius or 0)
end

function Cone.Plan(enemy, config, context)
	local nearest, nearestDistance = nil, reachOf(enemy, config)
	for _, target in context.Targets do
		local distance = ((target.Root.Position - enemy.Position) * FLAT).Magnitude
		if distance <= nearestDistance then
			nearest, nearestDistance = target, distance
		end
	end
	if not nearest then
		return nil
	end
	local toward = (nearest.Root.Position - enemy.Position) * FLAT
	local direction = if toward.Magnitude > 0.01 then toward.Unit else enemy.Facing
	return { X = enemy.Position.X, Z = enemy.Position.Z, DirX = direction.X, DirZ = direction.Z }
end

-- Keeps it facing along the cone.
function Cone.Step(enemy, attack)
	enemy.Facing = Vector3.new(attack.Plan.DirX, 0, attack.Plan.DirZ)
end

function Cone.Hits(enemy, attack, context): { Player }
	local config, plan = attack.Config, attack.Plan
	local reach = reachOf(enemy, config) - get(config, "EdgeGrace")
	local halfAngle = math.rad(config.Angle / 2 - get(config, "AngleGrace"))
	local direction = Vector3.new(plan.DirX, 0, plan.DirZ)
	local hit = {}
	for _, target in context.Targets do
		local offset = (target.Root.Position - enemy.Position) * FLAT
		local distance = offset.Magnitude
		if distance > reach then
			continue
		end
		-- Standing inside the enemy counts as in front of it.
		if distance < 0.01 or math.acos(math.clamp(offset.Unit:Dot(direction), -1, 1)) <= halfAngle then
			table.insert(hit, target.Player)
		end
	end
	return hit
end

------------------------------------------------------------------------
-- Client
------------------------------------------------------------------------

-- Seconds into the attack the spray starts: HitDelay before the hit.
local function breathAt(attack): number
	return attack.LandsAt - get(attack.Config, "HitDelay")
end

-- Points the spray from the mouth to the ground at the cone's far edge, and
-- sets the particles' speed to cover that in BreathLifetime. Called every
-- frame while it breathes, so it follows the mouth as the enemy lurches.
local function aimBreath(enemy, attack, holder: Attachment, emitter: ParticleEmitter)
	local config, plan = attack.Config, attack.Plan
	local mouth = Mouth.Position(enemy)
	local edge = Vector3.new(plan.X, 0, plan.Z) + Vector3.new(plan.DirX, 0, plan.DirZ) * reachOf(enemy, config)
	local target = Vector3.new(edge.X, enemy:GroundAt(edge.X, edge.Z), edge.Z)
	if (target - mouth).Magnitude < 0.01 then
		return
	end
	holder.WorldCFrame = CFrame.lookAt(mouth, target)
	local speed = (target - mouth).Magnitude / get(config, "BreathLifetime")
	emitter.Speed = NumberRange.new(speed * 0.85, speed)
end

-- A spray of particles from the mouth along the cone, emitting until its
-- last hit.
local function breathe(enemy, attack): Attachment
	local config = attack.Config
	local lifetime = get(config, "BreathLifetime")

	-- An attachment on Terrain sits in world space, so particles already
	-- sprayed keep flying along the cone however the model moves.
	local holder = Instance.new("Attachment")
	holder.Name = "ConeBreath"
	holder.Parent = Workspace.Terrain

	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = get(config, "BreathTexture")
	emitter.EmissionDirection = Enum.NormalId.Front
	emitter.Color = ColorSequence.new(get(config, "BreathColor"))
	emitter.LightEmission = 0.3
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, get(config, "BreathSize") * 0.4),
		NumberSequenceKeypoint.new(1, get(config, "BreathSize")),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(0.7, 0.4),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = NumberRange.new(lifetime * 0.8, lifetime)
	emitter.SpreadAngle = Vector2.new(config.Angle / 2, 8)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-120, 120)
	emitter.Rate = get(config, "BreathRate")
	aimBreath(enemy, attack, holder, emitter)
	emitter.Parent = holder
	return holder
end

local function stopBreath(state)
	local holder = state.Breath
	if not holder then
		return
	end
	state.Breath = nil
	local emitter = holder:FindFirstChildOfClass("ParticleEmitter")
	if emitter then
		emitter.Enabled = false
	end
	-- Lets the last particles finish their flight.
	task.delay(emitter and emitter.Lifetime.Max or 0, function()
		holder:Destroy()
	end)
end

local function removeTelegraph(state)
	if state.Sector then
		state.Sector:Destroy()
		state.Sector = nil
	end
end

function Cone.Draw(enemy, attack, clock: number, now: number): (CFrame?, boolean)
	local config, plan, state = attack.Config, attack.Plan, attack.State
	local breathStart = breathAt(attack)
	local breathEnd = attack.LandsAt + EnemiesConfig.HitWindow(config)

	-- The cone goes by the server's time: it's full as the spray starts, and
	-- stays up until the hit lands.
	if not state.Telegraphed then
		state.Telegraphed = true
		local apex = Vector3.new(plan.X, enemy:GroundAt(plan.X, plan.Z), plan.Z)
		local direction = Vector3.new(plan.DirX, 0, plan.DirZ)
		state.Sector = GroundSector.new(config, apex, direction, reachOf(enemy, config), config.Angle)
		-- The glow peaks as it starts breathing, not at the hit.
		state.GlowTiming = { StartAt = attack.StartAt, LandsAt = breathStart }
	end
	if state.Sector then
		state.Sector:SetProgress((now - attack.StartAt) / math.max(breathStart - attack.StartAt, 0.01))
		if now >= attack.LandsAt then
			removeTelegraph(state)
		end
	end
	if now >= breathStart and not state.Breathed then
		state.Breathed = true
		state.Breath = breathe(enemy, attack)
		local distance = Impact.DistanceTo(Mouth.Position(enemy))
		local range = get(config, "ImpactRange")
		if distance < range then
			JuiceDirector.PlaySound(get(config, "BreathSound"), 0.1)
			JuiceDirector.Shake(get(config, "BreathShake") * (1 - distance / range))
		end
	end
	if state.Breath then
		if now >= breathEnd then
			stopBreath(state)
		else
			aimBreath(enemy, attack, state.Breath, state.Breath:FindFirstChildOfClass("ParticleEmitter"))
		end
	end

	local glowing = WindupGlow.Update(enemy, state.GlowTiming, clock)
	if clock < attack.StartAt then
		return nil, false
	end
	local rear = get(config, "RearLean")
	if clock < breathStart then
		local alpha = (clock - attack.StartAt) / math.max(breathStart - attack.StartAt, 0.01)
		return Lean.Pose(enemy, 0, -rear * (1 - (1 - alpha) ^ 2)), false
	end
	-- Lurches forward from rearing back, holds while it breathes, then
	-- straightens up.
	local lurch = get(config, "LurchLean")
	local snap = math.clamp((clock - breathStart) / get(config, "LurchTime"), 0, 1)
	local settle = math.clamp((clock - breathEnd) / get(config, "SettleTime"), 0, 1)
	local lean = (-rear * (1 - snap) + lurch * snap) * (1 - settle * settle * (3 - 2 * settle))
	return Lean.Pose(enemy, 0, lean), settle >= 1 and state.Breath == nil and not glowing
end

function Cone.Stop(enemy, attack)
	removeTelegraph(attack.State)
	stopBreath(attack.State)
	WindupGlow.Stop(enemy)
end

return Cone
