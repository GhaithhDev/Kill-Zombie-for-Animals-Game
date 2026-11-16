--[[
	Roar

	The Fossil Warden's Ancient Roar. With a member within TriggerRange of
	it, it rears back and at Windup roars: a shockwave bursts out to Radius
	and everyone inside is thrown away from it and stunned (its Knockback),
	usually for no damage. A red circle (Common/GroundCircle) shows the reach
	through the wind-up: step out before it roars. It's a setup, not a hit:
	it shoves players toward its other attacks and the walls it leaves.

	Its hazard (Shared.Combat.Hazards) is a Circle at the moment it roars. A
	hit for 0 damage throws and stuns without the hurt flash. With a
	RoarAnimation set on the attack (Common/AttackAnimations, built so the
	roar comes at Windup) it plays that instead of its code pose (rearing
	back, then lurching forward). Its look is in EnemyAttacksConfig.Kinds.Roar.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)
local EncounterConfig = require(ReplicatedStorage.Shared.Configs.EncounterConfig)
local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local AttackAnimations = require(script.Parent.Common.AttackAnimations)
local ease = require(script.Parent.Common.Ease)
local Effects = require(script.Parent.Parent.Juice.Effects)
local GroundCircle = require(script.Parent.Common.GroundCircle)
local HoldStill = require(script.Parent.Common.HoldStill)
local Impact = require(script.Parent.Common.Impact)
local JuiceDirector = require(script.Parent.Parent.Juice.JuiceDirector)
local Lean = require(script.Parent.Common.Lean)
local WindupGlow = require(script.Parent.Common.WindupGlow)
local WorldFilter = require(script.Parent.Parent.WorldFilter)

local FLAT = Vector3.new(1, 0, 1)
local UP = Vector3.yAxis

local get = EnemyAttacksConfig.Get

type Config = { [string]: any }

local Roar = {}

------------------------------------------------------------------------
-- Server
------------------------------------------------------------------------

function Roar.Validate(config: Config, where: string)
	for _, field in { "TriggerRange", "Radius" } do
		if typeof(config[field]) ~= "number" or config[field] <= 0 then
			error(`{where}: a Roar attack needs a {field}, above 0`)
		end
	end
	if typeof(config.Damage) ~= "number" or config.Damage < 0 then
		error(`{where}: a Roar attack needs a Damage, 0 or more (0 pushes without hurting)`)
	end
	if typeof(config.Knockback) ~= "table" then
		error(`{where}: a Roar attack needs a Knockback (its push and stun)`)
	end
	local pose = get(config, "SettleTime") + EncounterConfig.INTERPOLATION_DELAY
	if (config.Recovery or 0) < pose then
		error(`{where}: its Recovery must cover SettleTime and the drawing delay ({pose}s)`)
	end
	AttackAnimations.Check(config, { "RoarAnimation" }, where)
end

function Roar.Plan(enemy, config: Config, context)
	for _, target in context.Targets do
		if ((target.Root.Position - enemy.Position) * FLAT).Magnitude <= config.TriggerRange then
			return { X = enemy.Position.X, Z = enemy.Position.Z, DirX = enemy.Facing.X, DirZ = enemy.Facing.Z }
		end
	end
	return nil
end

-- Planted for the whole roar.
function Roar.Step(enemy, attack)
	local plan = attack.Plan
	HoldStill(enemy, plan, plan.DirX, plan.DirZ)
end

------------------------------------------------------------------------
-- Both
------------------------------------------------------------------------

function Roar.Hazards(attack)
	local config, plan = attack.Config, attack.Plan
	local center = Vector3.new(plan.X, 0, plan.Z)
	return {
		{
			Shape = "Circle",
			Center = center,
			Radius = config.Radius,
			From = attack.LandsAt,
			To = attack.LandsAt + CombatConfig.HAZARDS.INSTANT,
			Damage = config.Damage,
			KnockFrom = center,
		},
	}
end

------------------------------------------------------------------------
-- Client
------------------------------------------------------------------------

-- The shockwave: a flat ring of RingColor swelling to Radius as it fades,
-- dust, the roar and a shake and push for a local player within ImpactRange.
local function shockwave(config: Config, ground: Vector3)
	local disc = Instance.new("Part")
	disc.Name = "RoarShockwave"
	disc.Shape = Enum.PartType.Cylinder
	disc.Anchored = true
	disc.CanCollide = false
	disc.CanQuery = false
	disc.CanTouch = false
	disc.CastShadow = false
	disc.Material = Enum.Material.Neon
	disc.Color = get(config, "RingColor")
	disc.Transparency = get(config, "RingTransparency")
	disc.Size = Vector3.new(0.3, 2, 2)
	-- A cylinder's height runs along X: tipped up, it lies flat.
	disc.CFrame = CFrame.new(ground + UP * get(config, "RingLift")) * CFrame.Angles(0, 0, math.pi / 2)
	disc.Parent = WorldFilter.PropsFolder()
	local spread = get(config, "RingTime")
	local size = config.Radius * 2
	TweenService:Create(disc, TweenInfo.new(spread, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.3, size, size),
		Transparency = 1,
	}):Play()
	task.delay(spread, function()
		disc:Destroy()
	end)
	Effects.Burst(ground + UP, get(config, "DustColor"), get(config, "DustParticles"))
	local distance = Impact.DistanceTo(ground)
	local range = get(config, "ImpactRange")
	if distance < range then
		JuiceDirector.PlaySound(get(config, "RoarSound"), 0.05)
		local closeness = 1 - distance / range
		JuiceDirector.Shake(get(config, "RoarShake") * closeness)
		JuiceDirector.Push(get(config, "RoarPush") * closeness, 0.05, 0.1, 0.3)
	end
end

-- The code pose: rearing back through the wind-up, lurching forward as it
-- roars, then back.
local function codePose(enemy, attack, clock: number): CFrame
	local config = attack.Config
	if clock < attack.LandsAt then
		local alpha = ease((clock - attack.StartAt) / (attack.LandsAt - attack.StartAt), Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
		return Lean.Pose(enemy, 0, -get(config, "RearLean") * alpha)
	end
	local settle = ease((clock - attack.LandsAt) / get(config, "SettleTime"), Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	return Lean.Pose(enemy, 0, get(config, "RoarLean") * (1 - settle))
end

local function removeCircle(state)
	if state.Circle then
		state.Circle:Destroy()
		state.Circle = nil
	end
end

function Roar.Draw(enemy, attack, clock: number, now: number): (CFrame?, boolean)
	local config, plan, state = attack.Config, attack.Plan, attack.State
	state.Ground = state.Ground or Vector3.new(plan.X, enemy:GroundAt(plan.X, plan.Z), plan.Z)
	-- The reach, filling by the server's time until the roar.
	if not state.Telegraphed then
		state.Telegraphed = true
		state.Circle = GroundCircle.new(config, state.Ground, config.Radius)
	end
	if state.Circle then
		if now >= attack.LandsAt then
			removeCircle(state)
		else
			state.Circle:SetProgress((now - attack.StartAt) / math.max(attack.LandsAt - attack.StartAt, 0.01))
		end
	end
	if clock >= attack.LandsAt and not state.Roared then
		state.Roared = true
		shockwave(config, state.Ground)
	end

	local glowing = WindupGlow.Update(enemy, attack, clock)
	if clock < attack.StartAt then
		return nil, false
	end
	local done = clock >= attack.LandsAt + get(config, "SettleTime")
	if state.Animated == nil then
		state.Animated = AttackAnimations.Available(enemy, config.RoarAnimation)
	end
	if state.Animated then
		AttackAnimations.Play(enemy, state, config.RoarAnimation, clock - attack.StartAt)
		return nil, done and not glowing
	end
	if done then
		return nil, not glowing
	end
	return codePose(enemy, attack, clock), false
end

function Roar.Stop(enemy, attack)
	removeCircle(attack.State)
	AttackAnimations.StopAll(enemy, attack.State)
	WindupGlow.Stop(enemy)
end

return Roar
