--[[
	Howl

	A zombie rallying the others. With a member within TriggerRange and at
	least MinAllies other regular enemies within Radius of it that aren't
	boosted already, it rears back and howls at Windup: a shockwave rings
	out (Common/Shockwave) and it and every one of them (picked as it starts,
	in its plan) walks SpeedMultiplier times faster for BoostTime, a red aura
	(AuraAsset, a ParticleEmitter in Shared.Assets.BossAttacks.<AssetFolder>)
	rising off each. It hurts nobody: it makes the crowd harder to outrun,
	so it's worth killing first.

	The server applies the boost (Step, at Windup: BoostUntil and BoostScale
	on each enemy, which EnemyBrain reads); clients draw the aura from the
	plan's Ids. Its look is in EnemyAttacksConfig.Kinds.Howl.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local AttackAnimations = require(script.Parent.Common.AttackAnimations)
local AttackAssets = require(script.Parent.Common.AttackAssets)
local ease = require(script.Parent.Common.Ease)
local HoldStill = require(script.Parent.Common.HoldStill)
local Lean = require(script.Parent.Common.Lean)
local Shockwave = require(script.Parent.Common.Shockwave)
local WindupGlow = require(script.Parent.Common.WindupGlow)

local FLAT = Vector3.new(1, 0, 1)

local get = EnemyAttacksConfig.Get

type Config = { [string]: any }

local Howl = {}

------------------------------------------------------------------------
-- Server
------------------------------------------------------------------------

function Howl.Validate(config: Config, where: string)
	for _, field in { "TriggerRange", "Radius", "SpeedMultiplier", "BoostTime" } do
		if typeof(config[field]) ~= "number" or config[field] <= 0 then
			error(`{where}: a Howl attack needs a {field}, above 0`)
		end
	end
	if typeof(config.MinAllies) ~= "number" or config.MinAllies < 0 then
		error(`{where}: a Howl attack needs a MinAllies, 0 or more`)
	end
	AttackAssets.CheckOf(get(config, "AssetFolder"), get(config, "AuraAsset"), "ParticleEmitter", where)
	AttackAnimations.Check(config, { "HowlAnimation" }, where)
end

function Howl.Plan(enemy, config: Config, context)
	local near = false
	for _, target in context.Targets do
		if ((target.Root.Position - enemy.Position) * FLAT).Magnitude <= config.TriggerRange then
			near = true
			break
		end
	end
	if not near then
		return nil
	end
	local ids = { enemy.Id }
	local boosted = 0
	for _, other in enemy.Encounter.Enemies do
		if other == enemy or not other.Alive or other.IsBoss or context.Now < (other.BoostUntil or 0) then
			continue
		end
		if ((other.Position - enemy.Position) * FLAT).Magnitude <= config.Radius then
			table.insert(ids, other.Id)
			boosted += 1
		end
	end
	if boosted < config.MinAllies then
		return nil
	end
	return { X = enemy.Position.X, Z = enemy.Position.Z, FaceX = enemy.Facing.X, FaceZ = enemy.Facing.Z, Ids = ids }
end

-- Planted; at Windup every enemy in its plan is boosted.
function Howl.Step(enemy, attack, now: number)
	local plan = attack.Plan
	HoldStill(enemy, plan, plan.FaceX, plan.FaceZ)
	if attack.Boosted or now < attack.LandsAt then
		return
	end
	attack.Boosted = true
	local config = attack.Config
	for _, id in plan.Ids do
		local other = enemy.Encounter.Enemies[id]
		if other and other.Alive then
			other.BoostUntil = attack.LandsAt + config.BoostTime
			other.BoostScale = config.SpeedMultiplier
		end
	end
end

-- It hurts nobody.
function Howl.Hits(): { Player }
	return {}
end

------------------------------------------------------------------------
-- Client
------------------------------------------------------------------------

-- The aura on each boosted enemy's root, gone after BoostTime.
local function lightAuras(enemy, attack)
	local config = attack.Config
	local context = enemy.Context
	for _, id in attack.Plan.Ids do
		local other = context and context.Enemies[id]
		local root = other and other.Alive and other.Root
		if root then
			local aura = AttackAssets.CloneOf(get(config, "AssetFolder"), get(config, "AuraAsset"), "ParticleEmitter") :: ParticleEmitter
			aura.Parent = root
			aura.Enabled = true
			task.delay(config.BoostTime, function()
				aura.Enabled = false
				task.delay(aura.Lifetime.Max, function()
					aura:Destroy()
				end)
			end)
		end
	end
end

function Howl.Draw(enemy, attack, clock: number): (CFrame?, boolean)
	local config, plan, state = attack.Config, attack.Plan, attack.State
	local glowing = WindupGlow.Update(enemy, attack, clock)
	if clock < attack.StartAt then
		return nil, false
	end
	if clock >= attack.LandsAt and not state.Howled then
		state.Howled = true
		if clock - attack.LandsAt <= EnemyAttacksConfig.LATE_EFFECT_WINDOW then
			local ground = Vector3.new(plan.X, enemy:GroundAt(plan.X, plan.Z), plan.Z)
			Shockwave.Play(config, ground, config.Radius, get(config, "HowlSound"), get(config, "HowlShake"), get(config, "HowlPush"))
		end
		lightAuras(enemy, attack)
	end
	-- Its HowlAnimation (one shot from the attack's start) acts it out when it
	-- loaded; otherwise the code leans it.
	if state.Animated == nil then
		state.Animated = AttackAnimations.Available(enemy, config.HowlAnimation)
	end
	if state.Animated then
		AttackAnimations.Play(enemy, state, config.HowlAnimation, clock - attack.StartAt)
		return nil, clock >= attack.LandsAt + get(config, "SettleTime") and not glowing
	end
	-- Head back through the wind-up, thrown forward as it howls, then back.
	if clock < attack.LandsAt then
		local alpha = ease((clock - attack.StartAt) / math.max(attack.LandsAt - attack.StartAt, 0.01), Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
		return Lean.Pose(enemy, 0, -get(config, "RearLean") * alpha), false
	end
	local settle = (clock - attack.LandsAt) / get(config, "SettleTime")
	if settle >= 1 then
		return nil, not glowing
	end
	return Lean.Pose(enemy, 0, get(config, "HowlLean") * (1 - ease(settle, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut))), false
end

function Howl.Stop(enemy, attack)
	WindupGlow.Stop(enemy)
	AttackAnimations.StopAll(enemy, attack.State)
end

return Howl
