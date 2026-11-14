--[[
	Charge

	The Swampjaw's Gator Lunge. It picks a member between MinDistance and
	MaxDistance, and a red strip (Common/GroundStrip) shoots out toward them,
	Overshoot studs past where they stand (kept inside the area). Through
	the wind-up it crouches, leans in and opens its jaws (Common/Jaw); at
	Windup it charges down the strip in DashTime and snaps its jaws shut at
	the end, where it stays. Everyone it passes within HitWidth of the
	strip's middle is hit, once each, and thrown sideways out of the line.

	Its hazard (Shared.Combat.Hazards) is a circle HitWidth across moving
	down the planned path through the dash, so every side places it alike.
	Running straight away doesn't help, the dash covers the strip; stepping
	off it does. Its look is in EnemyAttacksConfig.Kinds.Charge.

	With animations set on the attack (WindupAnimation, ChargeAnimation
	looped through the dash, SnapAnimation at its end; Common/AttackAnimations)
	it plays those instead of its code pose (crouch, lean, jaw).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local AttackAnimations = require(script.Parent.Common.AttackAnimations)
local Effects = require(script.Parent.Parent.Juice.Effects)
local ease = require(script.Parent.Common.Ease)
local EnemyBrain = require(script.Parent.Parent.EnemyBrain)
local GroundStrip = require(script.Parent.Common.GroundStrip)
local Impact = require(script.Parent.Common.Impact)
local Jaw = require(script.Parent.Common.Jaw)
local JuiceDirector = require(script.Parent.Parent.Juice.JuiceDirector)
local Lean = require(script.Parent.Common.Lean)
local WindupGlow = require(script.Parent.Common.WindupGlow)

local FLAT = Vector3.new(1, 0, 1)

local get = EnemyAttacksConfig.Get

local Charge = {}

------------------------------------------------------------------------
-- Server
------------------------------------------------------------------------

function Charge.Validate(config, where: string)
	for _, field in { "MinDistance", "MaxDistance", "Overshoot", "HitWidth", "DashTime" } do
		if typeof(config[field]) ~= "number" or config[field] < 0 then
			error(`{where}: a Charge attack needs a {field}, at least 0`)
		end
	end
	if config.MaxDistance <= config.MinDistance or config.DashTime <= 0 or config.HitWidth <= 0 then
		error(`{where}: its MaxDistance must be above its MinDistance, and DashTime and HitWidth above 0`)
	end
	if (config.Recovery or 0) < config.DashTime + get(config, "SettleTime") then
		error(`{where}: its Recovery must cover its DashTime plus its SettleTime`)
	end
	AttackAnimations.Check(config, { "WindupAnimation", "ChargeAnimation", "SnapAnimation" }, where, true)
end

function Charge.Plan(enemy, config, context)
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
	local finish = EnemyBrain.ClampToBounds(enemy.Position + direction * (chosenDistance + config.Overshoot), context.Bounds)
	-- Clamping slides the end along the wall, so the strip is drawn along the
	-- path it really runs.
	local path = (finish - enemy.Position) * FLAT
	if path.Magnitude > 0.5 then
		direction = path.Unit
	end
	return {
		X = enemy.Position.X,
		Z = enemy.Position.Z,
		EndX = finish.X,
		EndZ = finish.Z,
		DirX = direction.X,
		DirZ = direction.Z,
	}
end

-- Where the charge is at server time `t`, flat.
local function positionAt(attack, t: number): Vector3
	local plan = attack.Plan
	local alpha = math.clamp((t - attack.LandsAt) / attack.Config.DashTime, 0, 1)
	return Vector3.new(plan.X + (plan.EndX - plan.X) * alpha, 0, plan.Z + (plan.EndZ - plan.Z) * alpha)
end

-- Faces the strip for the whole attack, stands at its start through the
-- wind-up, runs down it, and stays at its end.
function Charge.Step(enemy, attack, now: number)
	local plan = attack.Plan
	enemy.Facing = Vector3.new(plan.DirX, 0, plan.DirZ)
	local at = positionAt(attack, now)
	enemy.Position = Vector3.new(at.X, enemy.Position.Y, at.Z)
end

-- Throws a hit player sideways out of the line, away from the nearest
-- point on it (forward along it if they're right on it), never back through
-- the gator.
local function sideways(attack): (Vector3) -> Vector3
	return function(position: Vector3): Vector3
		local plan = attack.Plan
		local start = Vector3.new(plan.X, 0, plan.Z)
		local direction = Vector3.new(plan.DirX, 0, plan.DirZ)
		local flat = position * FLAT
		local nearest = start + direction * (flat - start):Dot(direction)
		if (flat - nearest).Magnitude < 1 then
			return flat - direction * 4
		end
		return nearest
	end
end

------------------------------------------------------------------------
-- Both
------------------------------------------------------------------------

function Charge.Hazards(attack)
	local config = attack.Config
	return {
		{
			Shape = "Circle",
			Center = function(t: number): Vector3
				return positionAt(attack, t)
			end,
			Radius = config.HitWidth / 2,
			From = attack.LandsAt,
			To = attack.LandsAt + config.DashTime,
			Damage = config.Damage,
			KnockFrom = sideways(attack),
		},
	}
end

------------------------------------------------------------------------
-- Client
------------------------------------------------------------------------

local function removeTelegraph(state)
	if state.Strip then
		state.Strip:Destroy()
		state.Strip = nil
	end
end

-- The jaws slamming shut at the end of the charge.
local function snap(enemy, config)
	local head = enemy.Model:FindFirstChild("Head")
	local at = if head and head:IsA("BasePart") then head.Position else enemy.Root.Position
	Effects.Burst(at, get(config, "DustColor"), get(config, "SnapParticles"))
	local range = get(config, "ImpactRange")
	local distance = Impact.DistanceTo(at)
	if distance < range then
		JuiceDirector.PlaySound(get(config, "SnapSound"), 0.05)
		JuiceDirector.Shake(get(config, "SnapShake") * (1 - distance / range))
	end
end

function Charge.Draw(enemy, attack, clock: number, now: number): (CFrame?, boolean)
	local config, plan, state = attack.Config, attack.Plan, attack.State
	local dashEnd = attack.LandsAt + config.DashTime

	-- The strip goes by the server's time: full as the charge starts, gone
	-- once it's over.
	if not state.Telegraphed then
		state.Telegraphed = true
		local start = Vector3.new(plan.X, enemy:GroundAt(plan.X, plan.Z), plan.Z)
		local finish = Vector3.new(plan.EndX, 0, plan.EndZ)
		local direction = Vector3.new(plan.DirX, 0, plan.DirZ)
		local length = ((finish - start) * FLAT).Magnitude
		state.Strip = GroundStrip.new(config, start, direction, math.max(length, 1), config.HitWidth)
		if Impact.DistanceTo(start) < get(config, "ImpactRange") then
			JuiceDirector.PlaySound(get(config, "WindupSound"), 0.05)
		end
	end
	if state.Strip then
		if now >= dashEnd then
			removeTelegraph(state)
		else
			state.Strip:SetProgress((now - attack.StartAt) / math.max(attack.LandsAt - attack.StartAt, 0.01))
		end
	end

	local glowing = WindupGlow.Update(enemy, attack, clock)
	if clock < attack.StartAt then
		return nil, false
	end

	local jawOpen = get(config, "JawOpen")
	local crouch, crouchLean, dashLean = get(config, "CrouchDepth"), get(config, "CrouchLean"), get(config, "DashLean")
	-- With its own animations (loaded), those act it out and the code pose
	-- stays off.
	if state.Animated == nil then
		state.Animated = AttackAnimations.Available(enemy, config.WindupAnimation)
	end
	local animated = state.Animated
	local blend = get(config, "AnimationBlend")
	if clock < attack.LandsAt then
		if animated then
			AttackAnimations.Play(enemy, state, config.WindupAnimation, clock - attack.StartAt)
			return nil, false
		end
		local alpha = ease((clock - attack.StartAt) / math.max(attack.LandsAt - attack.StartAt, 0.01), Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		Jaw.Set(enemy.Model, config, state, jawOpen * alpha)
		return Lean.Pose(enemy, 0, crouchLean * alpha) * CFrame.new(0, -crouch * alpha, 0), false
	end
	if clock < dashEnd then
		-- A trail of mud kicked up behind it.
		if clock - (state.TrailAt or 0) >= get(config, "TrailInterval") then
			state.TrailAt = clock
			Effects.Burst(enemy.Root.Position - Vector3.new(0, enemy.HipHeight, 0), get(config, "DustColor"), get(config, "TrailParticles"))
		end
		if animated then
			AttackAnimations.Halt(enemy, state, config.WindupAnimation, blend)
			AttackAnimations.Play(enemy, state, config.ChargeAnimation, clock - attack.LandsAt, true)
			return nil, false
		end
		Jaw.Set(enemy.Model, config, state, jawOpen)
		return Lean.Pose(enemy, 0, dashLean) * CFrame.new(0, -crouch, 0), false
	end

	if not state.Snapped then
		state.Snapped = true
		snap(enemy, config)
	end
	if animated then
		AttackAnimations.Halt(enemy, state, config.ChargeAnimation, blend)
		AttackAnimations.Play(enemy, state, config.SnapAnimation, clock - dashEnd)
		return nil, clock >= dashEnd + get(config, "SettleTime") and not glowing
	end
	local shut = math.clamp((clock - dashEnd) / get(config, "SnapTime"), 0, 1)
	Jaw.Set(enemy.Model, config, state, jawOpen * (1 - shut))
	local settle = ease((clock - dashEnd) / get(config, "SettleTime"), Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	if settle >= 1 then
		Jaw.Close(state)
		return nil, not glowing
	end
	return Lean.Pose(enemy, 0, dashLean * (1 - settle)) * CFrame.new(0, -crouch * (1 - settle), 0), false
end

function Charge.Stop(enemy, attack)
	removeTelegraph(attack.State)
	AttackAnimations.StopAll(enemy, attack.State)
	Jaw.Close(attack.State)
	WindupGlow.Stop(enemy)
end

return Charge
