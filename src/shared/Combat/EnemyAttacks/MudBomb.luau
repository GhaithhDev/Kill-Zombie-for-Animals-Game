--[[
	MudBomb

	The Swampjaw's Mud Bomb. With members between MinDistance and MaxDistance
	of it, it heaves a ball of mud overhead with both arms (Common/Arms) and
	hurls one at each of up to MaxTargets of them, nearest first, within
	AimJitter studs of where each stood as it started. A red circle
	(Common/GroundCircle) shows each landing spot, filling until the mud
	lands at Windup, hitting everyone within Radius of it (its hazards,
	Shared.Combat.Hazards: one circle per splash, a player hit once by all).

	Each splash leaves a puddle of mud (Shared.Assets.BossAttacks.<AssetFolder>)
	PuddleRadius studs across from its middle for PuddleTime seconds: a player
	standing in one walks at SlowMultiplier of their speed (Common/PuddleSlow,
	each client slowing only itself). The puddles outlive the attack, so the
	ground fills up the longer a fight stays at range. Its look is in
	EnemyAttacksConfig.Kinds.MudBomb.

	With a ThrowAnimation set on the attack (Common/AttackAnimations, built so
	the mud leaves the hands at LaunchTime) it plays that from the start
	instead of its code pose (arms, lean).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)
local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local Arms = require(script.Parent.Common.Arms)
local AttackAnimations = require(script.Parent.Common.AttackAnimations)
local AttackAssets = require(script.Parent.Common.AttackAssets)
local ease = require(script.Parent.Common.Ease)
local EnemyBrain = require(script.Parent.Parent.EnemyBrain)
local GroundCircle = require(script.Parent.Common.GroundCircle)
local Impact = require(script.Parent.Common.Impact)
local JuiceDirector = require(script.Parent.Parent.Juice.JuiceDirector)
local Lean = require(script.Parent.Common.Lean)
local PuddleSlow = require(script.Parent.Common.PuddleSlow)
local WindupGlow = require(script.Parent.Common.WindupGlow)
local WorldFilter = require(script.Parent.Parent.WorldFilter)

local FLAT = Vector3.new(1, 0, 1)
local UP = Vector3.yAxis

local get = EnemyAttacksConfig.Get

local MudBomb = {}

------------------------------------------------------------------------
-- Server
------------------------------------------------------------------------

function MudBomb.Validate(config, where: string)
	for _, field in { "Radius", "MinDistance", "MaxDistance", "MaxTargets", "AimJitter", "PuddleRadius", "PuddleTime", "SlowMultiplier" } do
		if typeof(config[field]) ~= "number" or config[field] < 0 then
			error(`{where}: a MudBomb attack needs a {field}, at least 0`)
		end
	end
	if config.MaxTargets < 1 or config.MaxDistance <= config.MinDistance or config.SlowMultiplier > 1 then
		error(`{where}: its MaxTargets must be at least 1, MaxDistance above MinDistance and SlowMultiplier at most 1`)
	end
	local launch = get(config, "LaunchTime")
	if launch <= 0 or launch >= config.Windup then
		error(`{where}: its LaunchTime must be above 0 and before its Windup, when the mud lands`)
	end
	AttackAnimations.Check(config, { "ThrowAnimation" }, where)
	AttackAssets.Check(config.AssetFolder, get(config, "ProjectileAsset"), where)
	AttackAssets.Check(config.AssetFolder, get(config, "PuddleAsset"), where)
end

function MudBomb.Plan(enemy, config, context)
	local inReach = {}
	for _, target in context.Targets do
		local distance = ((target.Root.Position - enemy.Position) * FLAT).Magnitude
		if distance >= config.MinDistance and distance <= config.MaxDistance then
			table.insert(inReach, { Target = target, Distance = distance })
		end
	end
	if #inReach == 0 then
		return nil
	end
	table.sort(inReach, function(a, b)
		return a.Distance < b.Distance
	end)

	-- Landing spots, flat as X, Z pairs, so the plan stays small on the wire.
	local points = {}
	for index = 1, math.min(#inReach, config.MaxTargets) do
		local angle = math.random() * math.pi * 2
		local offset = Vector3.new(math.cos(angle), 0, math.sin(angle)) * (math.random() * config.AimJitter)
		local spot = inReach[index].Target.Root.Position + offset
		spot = EnemyBrain.ClampToBounds(Vector3.new(spot.X, enemy.Position.Y, spot.Z), context.Bounds)
		table.insert(points, spot.X)
		table.insert(points, spot.Z)
	end
	local toward = ((inReach[1].Target.Root.Position - enemy.Position) * FLAT).Unit
	return { X = enemy.Position.X, Z = enemy.Position.Z, DirX = toward.X, DirZ = toward.Z, Points = points }
end

-- Stands still facing its first target.
function MudBomb.Step(enemy, attack)
	local plan = attack.Plan
	enemy.Facing = Vector3.new(plan.DirX, 0, plan.DirZ)
	enemy.Position = Vector3.new(plan.X, enemy.Position.Y, plan.Z)
end

------------------------------------------------------------------------
-- Both
------------------------------------------------------------------------

function MudBomb.Hazards(attack)
	local config, points = attack.Config, attack.Plan.Points
	local hazards = {}
	for index = 1, #points // 2 do
		hazards[index] = {
			Shape = "Circle",
			Center = Vector3.new(points[index * 2 - 1], 0, points[index * 2]),
			Radius = config.Radius,
			From = attack.LandsAt,
			To = attack.LandsAt + CombatConfig.HAZARDS.INSTANT,
			Damage = config.Damage,
			Group = "Splash",
		}
	end
	return hazards
end

------------------------------------------------------------------------
-- Client
------------------------------------------------------------------------

-- The puddle a splash leaves: scaled to PuddleRadius, slowing the local
-- player while it lasts, then sinking away. It outlives the attack.
local function leavePuddle(config, ground: Vector3)
	local puddle = AttackAssets.Clone(config.AssetFolder, get(config, "PuddleAsset"))
	-- By its narrow side, so the slow never reaches past the visible mud.
	local across = math.min(puddle.Size.X, puddle.Size.Z)
	puddle.Size *= (config.PuddleRadius * 2) / across
	local final = CFrame.new(ground + UP * (puddle.Size.Y / 2 - get(config, "PuddleSink")))
		* CFrame.Angles(0, math.random() * math.pi * 2, 0)
	puddle.CFrame = final * CFrame.new(0, -puddle.Size.Y, 0)
	puddle.Parent = WorldFilter.PropsFolder()
	TweenService:Create(puddle, TweenInfo.new(get(config, "PuddleSpreadTime"), Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		CFrame = final,
	}):Play()
	PuddleSlow.Add(ground * FLAT, config.PuddleRadius, config.SlowMultiplier, config.PuddleTime)

	local fade = get(config, "PuddleFadeTime")
	task.delay(math.max(config.PuddleTime - fade, 0), function()
		local info = TweenInfo.new(fade, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		TweenService:Create(puddle, info, { Transparency = 1, CFrame = final * CFrame.new(0, -puddle.Size.Y, 0) }):Play()
		task.delay(fade, function()
			puddle:Destroy()
		end)
	end)
end

-- Between its hands, where the mud is held and thrown from.
local function handsOf(enemy, config): Vector3
	local total, count = Vector3.zero, 0
	for _, name in get(config, "HandParts") do
		local part = enemy.Model:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			total += part.Position
			count += 1
		end
	end
	return if count > 0 then total / count else enemy.Root.Position + UP * enemy.HipHeight
end

-- The mud balls, made at the throw and moved along their arcs each frame.
local function throwBalls(enemy, attack)
	local config, plan, state = attack.Config, attack.Plan, attack.State
	local from = handsOf(enemy, config)
	state.Balls = {}
	for index = 1, #plan.Points // 2 do
		local x, z = plan.Points[index * 2 - 1], plan.Points[index * 2]
		local ball = AttackAssets.Clone(config.AssetFolder, get(config, "ProjectileAsset"))
		ball.Size *= get(config, "ProjectileScale")
		ball.CFrame = CFrame.new(from)
		ball.Parent = WorldFilter.PropsFolder()
		table.insert(state.Balls, {
			Part = ball,
			From = from,
			Ground = Vector3.new(x, enemy:GroundAt(x, z), z),
			Spin = Vector3.new(math.random(), math.random(), math.random()).Unit,
		})
	end
	if Impact.DistanceTo(from) < get(config, "ImpactRange") then
		JuiceDirector.PlaySound(get(config, "ThrowSound"), 0.1)
	end
end

local function removeCircles(state)
	for _, circle in state.Circles or {} do
		circle:Destroy()
	end
	state.Circles = {}
end

local function removeBalls(state)
	for _, ball in state.Balls or {} do
		ball.Part:Destroy()
	end
	state.Balls = {}
end

-- Arms and lean for `clock`: the mud heaved up overhead through the
-- wind-up, hurled forward at LaunchTime, then arms down again.
local function stance(config, attack, clock: number): (number, number)
	local raised, thrown = get(config, "RaisedForward"), get(config, "ThrowForward")
	local launchAt = attack.StartAt + get(config, "LaunchTime")
	local throwTime, settle = get(config, "ThrowTime"), get(config, "SettleTime")
	if clock < launchAt then
		local alpha = ease((clock - attack.StartAt) / get(config, "LaunchTime"), Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		return raised * alpha, -get(config, "RearLean") * alpha
	elseif clock < launchAt + throwTime then
		local alpha = ease((clock - launchAt) / throwTime, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		return raised + (thrown - raised) * alpha, -get(config, "RearLean") + (get(config, "RearLean") + get(config, "ThrowLean")) * alpha
	end
	local alpha = ease((clock - launchAt - throwTime) / settle, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	return thrown * (1 - alpha), get(config, "ThrowLean") * (1 - alpha)
end

function MudBomb.Draw(enemy, attack, clock: number, now: number): (CFrame?, boolean)
	local config, plan, state = attack.Config, attack.Plan, attack.State
	local launchAt = attack.StartAt + get(config, "LaunchTime")

	-- The circles fill by the server's time, full as the mud lands.
	if not state.Telegraphed then
		state.Telegraphed = true
		state.Circles = {}
		for index = 1, #plan.Points // 2 do
			local x, z = plan.Points[index * 2 - 1], plan.Points[index * 2]
			table.insert(state.Circles, GroundCircle.new(config, Vector3.new(x, enemy:GroundAt(x, z), z), config.Radius))
		end
	end
	for _, circle in state.Circles do
		circle:SetProgress((now - attack.StartAt) / math.max(attack.LandsAt - attack.StartAt, 0.01))
	end

	-- The throw and the landing go by the clock the body is drawn at.
	if clock >= launchAt and not state.Balls then
		throwBalls(enemy, attack)
	end
	if state.Balls and #state.Balls > 0 then
		local alpha = math.clamp((clock - launchAt) / math.max(attack.LandsAt - launchAt, 0.01), 0, 1)
		if alpha >= 1 then
			for _, ball in state.Balls do
				Impact.Land(config, ball.Ground)
				leavePuddle(config, ball.Ground)
			end
			removeBalls(state)
			removeCircles(state)
		else
			local arc = get(config, "ArcHeight")
			for _, ball in state.Balls do
				local position = ball.From:Lerp(ball.Ground, alpha) + UP * (arc * 4 * alpha * (1 - alpha))
				ball.Part.CFrame = CFrame.new(position) * CFrame.fromAxisAngle(ball.Spin, alpha * math.pi * 3)
			end
		end
	end

	local glowing = WindupGlow.Update(enemy, attack, clock)
	if clock < attack.StartAt then
		return nil, false
	end
	local settled = clock >= launchAt + get(config, "ThrowTime") + get(config, "SettleTime")
	if state.Animated == nil then
		state.Animated = AttackAnimations.Available(enemy, config.ThrowAnimation)
	end
	if state.Animated then
		AttackAnimations.Play(enemy, state, config.ThrowAnimation, clock - attack.StartAt)
		return nil, settled and clock >= attack.LandsAt and not glowing
	end
	local forward, lean = stance(config, attack, clock)
	if settled and clock >= attack.LandsAt then
		Arms.Lower(state.Arms)
		return nil, not glowing
	end
	state.Arms = Arms.Pose(enemy.Model, state.Arms, forward, 0, 1, get(config, "ArmRig"))
	return Lean.Pose(enemy, 0, lean), false
end

function MudBomb.Stop(enemy, attack)
	local state = attack.State
	-- Called off once the server already landed the mud (it died or froze as
	-- the balls came down): splash them now, so the damage has its puddle.
	if state.Balls and #state.Balls > 0 and workspace:GetServerTimeNow() >= attack.LandsAt then
		for _, ball in state.Balls do
			Impact.Land(attack.Config, ball.Ground)
			leavePuddle(attack.Config, ball.Ground)
		end
	end
	removeCircles(state)
	removeBalls(state)
	AttackAnimations.StopAll(enemy, state)
	Arms.Lower(state.Arms)
	WindupGlow.Stop(enemy)
end

return MudBomb
