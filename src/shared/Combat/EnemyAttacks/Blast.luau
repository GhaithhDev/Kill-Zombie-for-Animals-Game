--[[
	Blast

	The Molten Colossus's Core Blast. It turns to a member between
	MinDistance and MaxDistance, plants itself and charges: the glowing part
	of its body named CorePart swells and burns brighter while a strip on the
	ground (Common/GroundStrip) fills along the lane, HitWidth wide, from
	InnerRadius out to Overshoot studs past where they stood (at most Length,
	never past the area's edge). At Windup it fires: a wide blast tears down
	the lane at BlastSpeed and everyone it reaches is hit once and thrown
	sideways out of the line. Step out of the strip before it fires.

	Its hazard (Shared.Combat.Hazards) is a Box that grows down the lane with
	the blast front and stays BlastHold seconds after it reaches the end.
	With a BlastAnimation set on the attack (Common/AttackAnimations, built so
	it fires at Windup) it plays that instead of its code pose (rearing back
	through the charge, thrust forward as it fires). Its look is in
	EnemyAttacksConfig.Kinds.Blast.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EncounterConfig = require(ReplicatedStorage.Shared.Configs.EncounterConfig)
local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local AttackAnimations = require(script.Parent.Common.AttackAnimations)
local ease = require(script.Parent.Common.Ease)
local Effects = require(script.Parent.Parent.Juice.Effects)
local EnemyBrain = require(script.Parent.Parent.EnemyBrain)
local GroundStrip = require(script.Parent.Common.GroundStrip)
local Hazards = require(script.Parent.Parent.Hazards)
local HoldStill = require(script.Parent.Common.HoldStill)
local Impact = require(script.Parent.Common.Impact)
local Joints = require(script.Parent.Common.Joints)
local JuiceDirector = require(script.Parent.Parent.Juice.JuiceDirector)
local Lean = require(script.Parent.Common.Lean)
local WindupGlow = require(script.Parent.Common.WindupGlow)
local WorldFilter = require(script.Parent.Parent.WorldFilter)

local FLAT = Vector3.new(1, 0, 1)
local UP = Vector3.yAxis

local get = EnemyAttacksConfig.Get

type Config = { [string]: any }

local Blast = {}

------------------------------------------------------------------------
-- Server
------------------------------------------------------------------------

function Blast.Validate(config: Config, where: string)
	for _, field in { "MaxDistance", "Length", "HitWidth", "BlastSpeed" } do
		if typeof(config[field]) ~= "number" or config[field] <= 0 then
			error(`{where}: a Blast attack needs a {field}, above 0`)
		end
	end
	for _, field in { "MinDistance", "InnerRadius", "Overshoot" } do
		if typeof(config[field]) ~= "number" or config[field] < 0 then
			error(`{where}: a Blast attack needs a {field}, at least 0`)
		end
	end
	if config.MinDistance >= config.MaxDistance or config.MaxDistance > config.Length then
		error(`{where}: its MinDistance must be under its MaxDistance, and that within its Length`)
	end
	if config.InnerRadius >= config.Length then
		error(`{where}: its InnerRadius must be under its Length`)
	end
	-- It stands and watches the blast go, then straightens up; clients draw
	-- INTERPOLATION_DELAY behind.
	local busy = (config.Length - config.InnerRadius) / config.BlastSpeed + get(config, "BlastHold") + get(config, "FadeTime")
	local pose = math.max(busy, get(config, "SettleTime")) + EncounterConfig.INTERPOLATION_DELAY
	if (config.Recovery or 0) < pose then
		error(`{where}: its Recovery must cover the blast's run, hold and fade, or SettleTime, and the drawing delay ({pose}s)`)
	end
	AttackAnimations.Check(config, { "BlastAnimation" }, where)
end

function Blast.Plan(enemy, config: Config, context)
	local chosen, chosenDistance = nil, math.huge
	for _, target in context.Targets do
		local distance = ((target.Root.Position - enemy.Position) * FLAT).Magnitude
		if distance >= config.MinDistance and distance <= config.MaxDistance and distance < chosenDistance then
			chosen, chosenDistance = target, distance
		end
	end
	if not chosen then
		return nil
	end
	local direction = ((chosen.Root.Position - enemy.Position) * FLAT).Unit
	local toEdge = EnemyBrain.DistanceToEdge(enemy.Position, direction, context.Bounds)
	local length = math.min(chosenDistance + config.Overshoot, config.Length, toEdge)
	if length <= config.InnerRadius + 1 then
		-- Backed against a wall: nothing to fire down.
		return nil
	end
	return { X = enemy.Position.X, Z = enemy.Position.Z, DirX = direction.X, DirZ = direction.Z, Length = length }
end

-- Planted, facing down the lane, for the whole attack.
function Blast.Step(enemy, attack)
	local plan = attack.Plan
	HoldStill(enemy, plan, plan.DirX, plan.DirZ)
end

------------------------------------------------------------------------
-- Both
------------------------------------------------------------------------

local function runLength(attack): number
	return attack.Plan.Length - attack.Config.InnerRadius
end

-- Server time the blast front reaches the end of the lane.
local function runEnd(attack): number
	return attack.LandsAt + runLength(attack) / attack.Config.BlastSpeed
end

-- Studs the blast has torn down the lane by `t`.
local function reachAt(attack, t: number): number
	return math.clamp((t - attack.LandsAt) * attack.Config.BlastSpeed, 0.01, runLength(attack))
end

function Blast.Hazards(attack)
	local config, plan = attack.Config, attack.Plan
	local center = Vector3.new(plan.X, 0, plan.Z)
	local direction = Vector3.new(plan.DirX, 0, plan.DirZ)
	return {
		{
			Shape = "Box",
			Center = function(t: number): Vector3
				return center + direction * (config.InnerRadius + reachAt(attack, t) / 2)
			end,
			Direction = direction,
			Length = function(t: number): number
				return reachAt(attack, t)
			end,
			Width = config.HitWidth,
			From = attack.LandsAt,
			To = runEnd(attack) + get(config, "BlastHold"),
			Damage = config.Damage,
			-- Thrown sideways, away from the middle of the lane.
			KnockFrom = Hazards.Sideways(center, direction),
		},
	}
end

------------------------------------------------------------------------
-- Client
------------------------------------------------------------------------

-- The core part, its size, colour and light as it charges, kept on the
-- attack's State and put back by restoreCore.
local function coreOf(enemy, config: Config, state)
	if state.Core == nil then
		local joint = Joints.Find(enemy.Model, get(config, "CorePart"))
		local part = joint and (joint :: Motor6D).Part1
		if part then
			local light = Instance.new("PointLight")
			light.Color = get(config, "CoreColor")
			light.Range = get(config, "CoreLightRange")
			light.Brightness = 0
			light.Parent = part
			state.Core = { Part = part, Size = part.Size, Scale = enemy.Model:GetScale(), Color = part.Color, Light = light }
		else
			state.Core = false
		end
	end
	return state.Core
end

local function restoreCore(enemy, state)
	local core = state.Core
	if core then
		core.Part.Size = if enemy.Model then core.Size * (enemy.Model:GetScale() / core.Scale) else core.Size
		core.Part.Color = core.Color
		core.Light:Destroy()
		state.Core = false
	end
end

-- The core through the charge: swelling and brightening to the shot, a flash
-- as it fires, then settling back over SettleTime.
local function chargeCore(enemy, attack, clock: number)
	local config, state = attack.Config, attack.State
	local core = coreOf(enemy, config, state)
	if not core then
		return
	end
	local charge
	if clock < attack.LandsAt then
		charge = ease(math.clamp((clock - attack.StartAt) / (attack.LandsAt - attack.StartAt), 0, 1), Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	else
		charge = 1 - ease(math.clamp((clock - attack.LandsAt) / get(config, "SettleTime"), 0, 1), Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
	end
	-- A flicker that quickens as the shot nears.
	local flicker = 1 + math.sin(clock * (8 + 30 * charge)) * 0.08 * charge
	-- Against the model's scale now, so a hit's squash still shows on it.
	local squash = enemy.Model:GetScale() / core.Scale
	core.Part.Size = core.Size * squash * (1 + (get(config, "CoreGrow") - 1) * charge * flicker)
	core.Part.Color = core.Color:Lerp(get(config, "CoreColor"), charge)
	core.Light.Brightness = get(config, "CoreLight") * charge * flicker
end

-- Where the blast leaves the body: the core, else in front of its chest.
local function muzzle(enemy, attack): Vector3
	local core = attack.State.Core
	if core then
		return core.Part.Position
	end
	return enemy.Root.Position + UP * get(attack.Config, "MuzzleHeight")
end

local function newBeam(config: Config, color: Color3, transparency: number): BasePart
	local part = Instance.new("Part")
	part.Name = "CoreBlast"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Transparency = transparency
	part.Parent = WorldFilter.PropsFolder()
	return part
end

-- The blast: a wide neon beam from the core down to the ground at the front,
-- with a white-hot core, sparks along the front, and a boom and kick for a
-- local player within ImpactRange as it fires.
local function fire(enemy, attack)
	local config, plan, state = attack.Config, attack.Plan, attack.State
	local from = muzzle(enemy, attack)
	state.Origin = from
	state.Outer = newBeam(config, get(config, "BeamColor"), get(config, "BeamTransparency"))
	state.Inner = newBeam(config, get(config, "BeamCoreColor"), 0)
	Effects.Fireball(from, get(config, "MuzzleFlashRadius"), get(config, "BeamColor"), get(config, "FadeTime"), get(config, "SparkParticles"))
	local range = get(config, "ImpactRange")
	local distance = Impact.DistanceTo(Vector3.new(plan.X, from.Y, plan.Z))
	JuiceDirector.PlaySound(get(config, "FireSound"), 0.05)
	if distance < range then
		local closeness = 1 - distance / range
		JuiceDirector.Shake(get(config, "FireShake") * closeness)
		JuiceDirector.Push(get(config, "FirePush") * closeness, 0.05, 0.1, 0.3)
	end
end

-- The beam reaching `reach` studs down the lane, fading after BlastHold.
local function placeBeam(enemy, attack, clock: number)
	local config, plan, state = attack.Config, attack.Plan, attack.State
	local direction = Vector3.new(plan.DirX, 0, plan.DirZ)
	local reach = reachAt(attack, clock)
	local front = Vector3.new(plan.X, 0, plan.Z) + direction * (config.InnerRadius + reach)
	local ground = Vector3.new(front.X, enemy:GroundAt(front.X, front.Z), front.Z) + UP * get(config, "BeamFloat")
	local from = state.Origin :: Vector3
	local length = (ground - from).Magnitude
	local frame = CFrame.lookAt((from + ground) / 2, ground)
	local fade = math.clamp((clock - (runEnd(attack) + get(config, "BlastHold"))) / get(config, "FadeTime"), 0, 1)
	local width = config.HitWidth * get(config, "BeamWidthShare")
	state.Outer.Size = Vector3.new(width, width * get(config, "BeamFlatness"), length)
	state.Outer.CFrame = frame
	state.Outer.Transparency = get(config, "BeamTransparency") + (1 - get(config, "BeamTransparency")) * fade
	local inner = width * get(config, "BeamCoreShare")
	state.Inner.Size = Vector3.new(inner, inner * get(config, "BeamFlatness"), length)
	state.Inner.CFrame = frame
	state.Inner.Transparency = fade

	-- Sparks and dust where the front tears along the ground.
	if clock < runEnd(attack) and clock - (state.SparkAt or 0) >= get(config, "SparkInterval") then
		state.SparkAt = clock
		Effects.Burst(ground, get(config, "BeamColor"), get(config, "SparkParticles"))
	end
	return fade >= 1
end

local function removeBeam(state)
	for _, key in { "Outer", "Inner" } do
		if state[key] then
			state[key]:Destroy()
			state[key] = nil
		end
	end
end

local function removeStrip(state)
	if state.Strip then
		state.Strip:Destroy()
		state.Strip = nil
	end
end

-- The code pose: rearing back through the charge, thrust forward as it
-- fires, then back.
local function codePose(enemy, attack, clock: number): CFrame
	local config = attack.Config
	if clock < attack.LandsAt then
		local alpha = ease(math.clamp((clock - attack.StartAt) / (attack.LandsAt - attack.StartAt), 0, 1), Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
		return Lean.Pose(enemy, 0, -get(config, "RearLean") * alpha)
	end
	local settle = ease(math.clamp((clock - attack.LandsAt) / get(config, "SettleTime"), 0, 1), Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	return Lean.Pose(enemy, -get(config, "Recoil") * (1 - settle), get(config, "FireLean") * (1 - settle))
end

function Blast.Draw(enemy, attack, clock: number, now: number): (CFrame?, boolean)
	local config, plan, state = attack.Config, attack.Plan, attack.State

	-- The lane, by the server's time: filling to the shot, gone as it fires.
	if not state.Telegraphed then
		state.Telegraphed = true
		local direction = Vector3.new(plan.DirX, 0, plan.DirZ)
		local start = Vector3.new(plan.X, 0, plan.Z) + direction * config.InnerRadius
		state.Strip = GroundStrip.new(config, Vector3.new(start.X, enemy:GroundAt(start.X, start.Z), start.Z), direction, runLength(attack), config.HitWidth)
		if Impact.DistanceTo(start) < get(config, "ImpactRange") then
			JuiceDirector.PlaySound(get(config, "ChargeSound"), 0.05)
		end
	end
	if state.Strip then
		if now >= attack.LandsAt then
			removeStrip(state)
		else
			state.Strip:SetProgress((now - attack.StartAt) / math.max(attack.LandsAt - attack.StartAt, 0.01))
		end
	end

	local glowing = WindupGlow.Update(enemy, attack, clock)
	if clock < attack.StartAt then
		return nil, false
	end
	chargeCore(enemy, attack, clock)
	local faded = false
	if clock >= attack.LandsAt then
		if not state.Fired then
			state.Fired = true
			fire(enemy, attack)
		end
		if state.Outer then
			faded = placeBeam(enemy, attack, clock)
			if faded then
				removeBeam(state)
			end
		end
	end

	local done = state.Fired and not state.Outer and clock >= attack.LandsAt + get(config, "SettleTime")
	if state.Animated == nil then
		state.Animated = AttackAnimations.Available(enemy, config.BlastAnimation)
	end
	if state.Animated then
		AttackAnimations.Play(enemy, state, config.BlastAnimation, clock - attack.StartAt)
		return nil, done and not glowing
	end
	if done then
		return nil, not glowing
	end
	return codePose(enemy, attack, clock), false
end

function Blast.Stop(enemy, attack)
	local state = attack.State
	removeStrip(state)
	removeBeam(state)
	restoreCore(enemy, state)
	AttackAnimations.StopAll(enemy, state)
	WindupGlow.Stop(enemy)
end

return Blast
