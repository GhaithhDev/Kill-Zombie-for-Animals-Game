--[[
	SackThrow

	The Cagebreaker's Feeding Frenzy. With a member between MinDistance and
	MaxDistance it grabs a feed sack (SackAsset appears in its HandPart at
	GrabTime), heaves it and throws it at LaunchTime; the sack flies on an
	arc ArcHeight studs high and lands where that member stood when it
	started, at Windup. A red circle (Common/GroundCircle) shows the spot
	from the start. Landing, the sack bursts (Common/SackBurst: feed dust,
	kibble, burlap scraps), a torn sack (TornAsset) is left lying there for
	TornTime, and SummonCount enemies of SummonType crawl up round it within
	SummonRadius (the kind's Summon: ordinary enemies of the same fight).

	The sack hurts whoever it lands on, within Radius (a Circle hazard at the
	moment it lands; Damage 0 hurts nobody). It won't throw while the fight
	has MaxAlive or more of SummonType alive. With a ThrowAnimation
	(Common/AttackAnimations, built so the grab and the release fall at
	GrabTime and LaunchTime) it plays that; else it leans back and snaps
	forward in code. Its look is in EnemyAttacksConfig.Kinds.SackThrow; the
	sack and the torn sack come from Shared.Assets.BossAttacks.<AssetFolder>.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)
local EnemiesConfig = require(ReplicatedStorage.Shared.Configs.EnemiesConfig)
local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local AttackAnimations = require(script.Parent.Common.AttackAnimations)
local AttackAssets = require(script.Parent.Common.AttackAssets)
local EnemyBrain = require(script.Parent.Parent.EnemyBrain)
local GroundCircle = require(script.Parent.Common.GroundCircle)
local Impact = require(script.Parent.Common.Impact)
local JuiceDirector = require(script.Parent.Parent.Juice.JuiceDirector)
local Lean = require(script.Parent.Common.Lean)
local SackBurst = require(script.Parent.Common.SackBurst)
local WorldFilter = require(script.Parent.Parent.WorldFilter)

local FLAT = Vector3.new(1, 0, 1)

local get = EnemyAttacksConfig.Get

local SackThrow = {}

------------------------------------------------------------------------
-- Server
------------------------------------------------------------------------

function SackThrow.Validate(config, where: string)
	for _, field in { "Radius", "MaxDistance", "SummonCount", "SummonRadius", "MaxAlive" } do
		if typeof(config[field]) ~= "number" or config[field] < 0 then
			error(`{where}: a SackThrow attack needs a {field}, at least 0`)
		end
	end
	if typeof(config.SummonType) ~= "string" or EnemiesConfig.Items[config.SummonType] == nil then
		error(`{where}: its SummonType "{tostring(config.SummonType)}" isn't an EnemiesConfig entry`)
	end
	local grab, launch = get(config, "GrabTime"), get(config, "LaunchTime")
	if grab < 0 or grab >= launch or launch >= config.Windup then
		error(`{where}: its GrabTime must come before its LaunchTime, and both before its Windup (the landing)`)
	end
	AttackAnimations.Check(config, { "ThrowAnimation" }, where)
	AttackAssets.Check(config.AssetFolder, get(config, "SackAsset"), where)
	AttackAssets.Check(config.AssetFolder, get(config, "TornAsset"), where)
end

function SackThrow.Plan(enemy, config, context)
	if context.CountAlive and context.CountAlive(config.SummonType) >= config.MaxAlive then
		return nil
	end
	local minimum = config.MinDistance or 0
	local options = {}
	for _, target in context.Targets do
		local distance = ((target.Root.Position - enemy.Position) * FLAT).Magnitude
		if distance >= minimum and distance <= config.MaxDistance then
			table.insert(options, target)
		end
	end
	if #options == 0 then
		return nil
	end
	local aim = options[math.random(#options)].Root.Position
	local landing = EnemyBrain.ClampToBounds(Vector3.new(aim.X, enemy.Position.Y, aim.Z), context.Bounds)
	return { X = landing.X, Z = landing.Z }
end

-- Keeps it facing where it threw.
function SackThrow.Step(enemy, attack)
	local toward = (Vector3.new(attack.Plan.X, 0, attack.Plan.Z) - enemy.Position) * FLAT
	if toward.Magnitude > 0.01 then
		enemy.Facing = toward.Unit
	end
end

-- SummonCount minions in a loose ring round the landing spot, each a little
-- off its place on the ring so they don't line up.
function SackThrow.Summon(_enemy, attack, context)
	local config, plan = attack.Config, attack.Plan
	local summons = {}
	-- Never past MaxAlive, counting the ones still up from before.
	local alive = if context.CountAlive then context.CountAlive(config.SummonType) else 0
	local count = math.min(config.SummonCount, config.MaxAlive - alive)
	if count <= 0 then
		return summons
	end
	local turn = math.random() * math.pi * 2
	for index = 1, count do
		local angle = turn + (index / count) * math.pi * 2 + (math.random() - 0.5) * 0.6
		local distance = config.SummonRadius * (0.6 + math.random() * 0.4)
		table.insert(summons, {
			Type = config.SummonType,
			Position = Vector3.new(plan.X + math.cos(angle) * distance, 0, plan.Z + math.sin(angle) * distance),
		})
	end
	return summons
end

------------------------------------------------------------------------
-- Both
------------------------------------------------------------------------

function SackThrow.Hazards(attack)
	local config, plan = attack.Config, attack.Plan
	if config.Damage <= 0 then
		return {}
	end
	return {
		{
			Shape = "Circle",
			Center = Vector3.new(plan.X, 0, plan.Z),
			Radius = config.Radius,
			From = attack.LandsAt,
			To = attack.LandsAt + CombatConfig.HAZARDS.INSTANT,
			Damage = config.Damage,
		},
	}
end

------------------------------------------------------------------------
-- Client
------------------------------------------------------------------------

local function removeCircle(state)
	if state.Circle then
		state.Circle:Destroy()
		state.Circle = nil
	end
end

local function removeSack(state)
	if state.Sack then
		state.Sack:Destroy()
		state.Sack = nil
	end
end

-- Where the sack sits in the hand.
local function handCFrame(enemy, config): CFrame?
	local hand = enemy.Model and enemy.Model:FindFirstChild(get(config, "HandPart"), true)
	if not hand or not hand:IsA("BasePart") then
		return nil
	end
	return hand.CFrame * get(config, "HoldOffset")
end

-- The torn sack left lying where it burst for TornTime, then sinking away
-- as it fades over TornFadeTime. It outlives the attack.
local function leaveTornSack(config, ground: Vector3, facing: Vector3)
	local torn = AttackAssets.Clone(config.AssetFolder, get(config, "TornAsset"))
	torn.Anchored = true
	torn.CanCollide = false
	torn.CanQuery = false
	torn.CanTouch = false
	local look = if facing.Magnitude > 0.01 then facing.Unit else Vector3.new(0, 0, -1)
	torn.CFrame = CFrame.lookAt(ground, ground + look) * CFrame.new(0, torn.Size.Y / 2 - get(config, "TornSink"), 0)
	torn.Parent = WorldFilter.PropsFolder()
	task.delay(get(config, "TornTime"), function()
		local fade = get(config, "TornFadeTime")
		local start = torn.CFrame
		local elapsed = 0
		while torn.Parent and elapsed < fade do
			elapsed += task.wait()
			local alpha = math.min(elapsed / fade, 1)
			torn.Transparency = alpha
			torn.CFrame = start - Vector3.new(0, torn.Size.Y * alpha, 0)
		end
		torn:Destroy()
	end)
end

-- The sack: in the hand from GrabTime, flying from LaunchTime to the
-- landing (by the server's clock, so it lands with the hit), then the burst.
local function drawSack(enemy, attack, now: number)
	local config, state = attack.Config, attack.State
	local grabAt = attack.StartAt + get(config, "GrabTime")
	local launchAt = attack.StartAt + get(config, "LaunchTime")
	if now < grabAt or state.Landed then
		return
	end
	if now >= attack.LandsAt then
		state.Landed = true
		removeSack(state)
		removeCircle(state)
		if now - attack.LandsAt <= EnemyAttacksConfig.LATE_EFFECT_WINDOW then
			SackBurst.Play(state.Ground)
			Impact.Land(config, state.Ground)
		end
		leaveTornSack(config, state.Ground, state.Ground - (state.From or state.Ground))
		return
	end
	if not state.Sack then
		local sack = AttackAssets.Clone(config.AssetFolder, get(config, "SackAsset"))
		sack.Anchored = true
		sack.CanCollide = false
		sack.CanQuery = false
		sack.CanTouch = false
		sack.Parent = WorldFilter.PropsFolder()
		state.Sack = sack
	end
	local sack = state.Sack :: BasePart
	if now < launchAt then
		local held = handCFrame(enemy, config)
		if held then
			sack.CFrame = held
			state.From = held.Position
		end
		return
	end
	if not state.Thrown then
		state.Thrown = true
		state.From = state.From or (enemy.Root and enemy.Root.Position) or state.Ground
		if Impact.DistanceTo(state.From) < get(config, "ImpactRange") then
			JuiceDirector.PlaySound(get(config, "ThrowSound"), 0.1)
		end
	end
	local alpha = (now - launchAt) / (attack.LandsAt - launchAt)
	local position = (state.From :: Vector3):Lerp(state.Ground + Vector3.new(0, sack.Size.Y / 2, 0), alpha)
		+ Vector3.new(0, get(config, "ArcHeight") * 4 * alpha * (1 - alpha), 0)
	sack.CFrame = CFrame.new(position) * CFrame.Angles(alpha * get(config, "FlightSpin"), alpha * get(config, "FlightSpin") * 0.5, 0)
end

function SackThrow.Draw(enemy, attack, clock: number, now: number): (CFrame?, boolean)
	local config, plan, state = attack.Config, attack.Plan, attack.State
	if not state.Ground then
		state.Ground = Vector3.new(plan.X, enemy:GroundAt(plan.X, plan.Z), plan.Z)
		state.Circle = GroundCircle.new(config, state.Ground, config.Radius)
	end
	if state.Circle then
		state.Circle:SetProgress((now - attack.StartAt) / (attack.LandsAt - attack.StartAt))
	end
	drawSack(enemy, attack, now)

	if clock < attack.StartAt then
		return nil, false
	end
	local launchAt = attack.StartAt + get(config, "LaunchTime")
	local settledAt = launchAt + get(config, "ThrowTime")
	local done = clock >= settledAt and state.Landed == true
	if state.Animated == nil then
		state.Animated = AttackAnimations.Available(enemy, config.ThrowAnimation)
	end
	if state.Animated then
		AttackAnimations.Play(enemy, state, config.ThrowAnimation, clock - attack.StartAt)
		return nil, done
	end
	-- The code pose: leaning back to the throw, a snap forward settling to
	-- standing.
	local leanBack = get(config, "WindupLean")
	if clock < launchAt then
		local alpha = (clock - attack.StartAt) / math.max(launchAt - attack.StartAt, 0.01)
		return Lean.Pose(enemy, 0, -leanBack * (1 - (1 - alpha) ^ 2)), false
	end
	local alpha = math.clamp((clock - launchAt) / get(config, "ThrowTime"), 0, 1)
	local throw = math.sin(math.pi * math.sqrt(alpha))
	return Lean.Pose(enemy, 0, -leanBack * (1 - alpha) ^ 3 + get(config, "ThrowLean") * throw), done
end

function SackThrow.Stop(enemy, attack)
	local state = attack.State
	removeCircle(state)
	removeSack(state)
	AttackAnimations.StopAll(enemy, state)
end

return SackThrow
