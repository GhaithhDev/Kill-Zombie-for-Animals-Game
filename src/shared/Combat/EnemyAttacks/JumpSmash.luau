--[[
	JumpSmash

	The enemy leaps at the nearest member standing within MaxDistance (and at
	least MinDistance away, if set: a zombie's pounce goes for players it
	can't just punch) and
	lands where they stood when it jumped (kept inside the area), hitting
	everyone within Radius of that spot. A red circle on the ground shows
	where it will land, its inner disc filling up as the landing gets close,
	so players can run out of it.

	The server moves the enemy across in X/Z while it's in the air (Step);
	the height is only drawn, by each client. With a JumpAnimation (one
	shot from the attack's start: crouch, leap, land, Common/AttackAnimations)
	the animation crouches it; without one, the code sinks the whole body. Its look is in
	EnemyAttacksConfig.Kinds.JumpSmash.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local AttackAnimations = require(script.Parent.Common.AttackAnimations)
local EnemyBrain = require(script.Parent.Parent.EnemyBrain)
local GroundCircle = require(script.Parent.Common.GroundCircle)
local Impact = require(script.Parent.Common.Impact)

local FLAT = Vector3.new(1, 0, 1)

local get = EnemyAttacksConfig.Get

local JumpSmash = {}

------------------------------------------------------------------------
-- Server
------------------------------------------------------------------------

function JumpSmash.Validate(config, where: string)
	for _, field in { "Radius", "MaxDistance" } do
		if typeof(config[field]) ~= "number" then
			error(`{where}: a JumpSmash attack needs a {field}`)
		end
	end
	if config.Windup <= get(config, "CrouchTime") then
		error(`{where}: its Windup must be longer than its CrouchTime, or it never leaves the ground`)
	end
	AttackAnimations.Check(config, { "JumpAnimation" }, where)
end

function JumpSmash.Plan(enemy, config, context)
	local nearest, nearestDistance = nil, config.MaxDistance
	local closest = config.MinDistance or 0
	for _, target in context.Targets do
		local distance = ((target.Root.Position - enemy.Position) * FLAT).Magnitude
		if distance <= nearestDistance and distance >= closest then
			nearest, nearestDistance = target, distance
		end
	end
	if not nearest then
		return nil
	end
	local aim = nearest.Root.Position
	local landing = EnemyBrain.ClampToBounds(Vector3.new(aim.X, enemy.Position.Y, aim.Z), context.Bounds)
	return { FromX = enemy.Position.X, FromZ = enemy.Position.Z, X = landing.X, Z = landing.Z }
end

-- Seconds into the attack it leaves the ground.
local function leavesAt(attack): number
	return attack.StartAt + get(attack.Config, "CrouchTime")
end

function JumpSmash.Step(enemy, attack, now: number)
	-- Once down, hits can shove it again.
	if attack.Landed then
		return
	end
	local plan = attack.Plan
	local leave = leavesAt(attack)
	local alpha = math.clamp((now - leave) / (attack.LandsAt - leave), 0, 1)
	enemy.Position = Vector3.new(
		plan.FromX + (plan.X - plan.FromX) * alpha,
		enemy.Position.Y,
		plan.FromZ + (plan.Z - plan.FromZ) * alpha
	)
end

function JumpSmash.Hits(_enemy, attack, context): { Player }
	local plan = attack.Plan
	local reach = attack.Config.Radius - get(attack.Config, "EdgeGrace")
	local hit = {}
	for _, target in context.Targets do
		local position = target.Root.Position
		if Vector2.new(position.X - plan.X, position.Z - plan.Z).Magnitude <= reach then
			table.insert(hit, target.Player)
		end
	end
	return hit
end

------------------------------------------------------------------------
-- Client
------------------------------------------------------------------------

local function removeTelegraph(state)
	if state.Circle then
		state.Circle:Destroy()
		state.Circle = nil
	end
end

function JumpSmash.Draw(enemy, attack, clock: number, now: number): (CFrame?, boolean)
	local config, plan, state = attack.Config, attack.Plan, attack.State

	-- The circle goes by the server's time: it's full the moment the hit lands.
	if not state.Ground then
		state.Ground = Vector3.new(plan.X, enemy:GroundAt(plan.X, plan.Z), plan.Z)
		state.Circle = GroundCircle.new(config, state.Ground, config.Radius)
	end
	if state.Circle then
		state.Circle:SetProgress((now - attack.StartAt) / (attack.LandsAt - attack.StartAt))
	end

	if clock < attack.StartAt then
		return nil, false
	end
	if state.Animated == nil then
		state.Animated = AttackAnimations.Available(enemy, config.JumpAnimation)
	end
	if state.Animated then
		AttackAnimations.Play(enemy, state, config.JumpAnimation, clock - attack.StartAt)
	end
	-- An animation crouches it with its legs; the code sinks the whole body.
	local depth = if state.Animated then 0 else get(config, "CrouchDepth")
	local leave = leavesAt(attack)
	if clock < leave then
		local alpha = (clock - attack.StartAt) / (leave - attack.StartAt)
		return CFrame.new(0, -depth * math.sin(alpha * math.pi / 2), 0), false
	end
	if clock < attack.LandsAt then
		local alpha = (clock - leave) / (attack.LandsAt - leave)
		local height = get(config, "JumpHeight") * 4 * alpha * (1 - alpha) - depth * (1 - alpha) ^ 2
		return CFrame.new(0, height, 0), false
	end

	if not state.Landed then
		state.Landed = true
		removeTelegraph(state)
		Impact.Land(config, state.Ground)
	end
	local alpha = (clock - attack.LandsAt) / get(config, "LandTime")
	if alpha >= 1 then
		return nil, true
	end
	return CFrame.new(0, -depth * math.sin(alpha * math.pi), 0), false
end

function JumpSmash.Stop(enemy, attack)
	removeTelegraph(attack.State)
	AttackAnimations.StopAll(enemy, attack.State)
end

return JumpSmash
