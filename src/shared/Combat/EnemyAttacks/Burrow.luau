--[[
	Burrow

	A zombie diving underground and bursting up under a player. It goes for
	a member between MinDistance and MaxDistance of it: it sinks into the
	ground over SinkTime in a spray of dirt, then tunnels toward them at
	TunnelSpeed (the model hidden), following them as they move: a mound of
	earth (MoundAsset) bulges up over it and swims along, leaving a furrow of
	churned earth (FurrowAsset patches) that fades behind it, so players can
	see it coming. LockTime before Windup it stops where it is and a red circle
	of Radius fills there; at Windup it bursts up out of it, hitting everyone
	inside (its Knockback throws them up and away) and landing back on its
	feet over EmergeTime.

	With DiveAnimation and EmergeAnimation (both or neither,
	Common/AttackAnimations) it dives in head first from the attack's start
	and bursts out with them from Windup; the code still sinks and lifts the
	body.

	Underground it can't be hurt (set the attack Invulnerable, so clients
	stop aiming at it too). The server moves it (Step) and sends the spot it
	locked (an update), which is where the hit is, on every side. Its look is
	in EnemyAttacksConfig.Kinds.Burrow.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)
local EncounterConfig = require(ReplicatedStorage.Shared.Configs.EncounterConfig)
local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local AttackAnimations = require(script.Parent.Common.AttackAnimations)
local AttackAssets = require(script.Parent.Common.AttackAssets)
local Effects = require(script.Parent.Parent.Juice.Effects)
local EnemyBrain = require(script.Parent.Parent.EnemyBrain)
local GroundCircle = require(script.Parent.Common.GroundCircle)
local HoldStill = require(script.Parent.Common.HoldStill)
local Impact = require(script.Parent.Common.Impact)
local WorldFilter = require(script.Parent.Parent.WorldFilter)

local FLAT = Vector3.new(1, 0, 1)
local UP = Vector3.yAxis

local get = EnemyAttacksConfig.Get

type Config = { [string]: any }

local Burrow = {}

------------------------------------------------------------------------
-- Server
------------------------------------------------------------------------

function Burrow.Validate(config: Config, where: string)
	for _, field in { "MinDistance", "MaxDistance", "Radius", "SinkTime", "LockTime", "TunnelSpeed", "EmergeTime" } do
		if typeof(config[field]) ~= "number" or config[field] < 0 then
			error(`{where}: a Burrow attack needs a {field}, 0 or more`)
		end
	end
	if config.SinkTime + config.LockTime >= config.Windup then
		error(`{where}: its Windup must be longer than SinkTime plus LockTime, or it never tunnels`)
	end
	-- The lock reaches clients as an update before its circle needs to show.
	if config.LockTime < 2 / EncounterConfig.TICK_RATE then
		error(`{where}: its LockTime must be at least two server ticks`)
	end
	if not config.Invulnerable then
		error(`{where}: a Burrow attack must be Invulnerable (it's underground)`)
	end
	if (config.Recovery or 0) < config.EmergeTime then
		error(`{where}: its Recovery must cover its EmergeTime`)
	end
	AttackAssets.CheckOf(get(config, "AssetFolder"), get(config, "MoundAsset"), "Model", where)
	AttackAssets.Check(get(config, "AssetFolder"), get(config, "FurrowAsset"), where)
	AttackAnimations.Check(config, { "DiveAnimation", "EmergeAnimation" }, where, true)
end

function Burrow.Plan(enemy, config: Config, context)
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
	return { X = enemy.Position.X, Z = enemy.Position.Z, UserId = chosen.Player.UserId }
end

-- Where it's tunnelling to: the member it went for, or the nearest one if
-- they're gone.
local function quarry(enemy, attack, context): Vector3?
	local nearest, nearestDistance = nil, math.huge
	for _, target in context.Targets do
		if target.Player.UserId == attack.Plan.UserId then
			return target.Root.Position
		end
		local distance = ((target.Root.Position - enemy.Position) * FLAT).Magnitude
		if distance < nearestDistance then
			nearest, nearestDistance = target.Root.Position, distance
		end
	end
	return nearest
end

function Burrow.Step(enemy, attack, now: number, context)
	local config, plan = attack.Config, attack.Plan
	local lock = attack.Lock
	if lock then
		enemy.Position = Vector3.new(lock.X, enemy.Position.Y, lock.Z)
		return nil
	end
	if now < attack.StartAt + config.SinkTime then
		HoldStill(enemy, plan, enemy.Facing.X, enemy.Facing.Z)
		attack.TunnelAt = now
		return nil
	end
	local dt = now - (attack.TunnelAt or now)
	attack.TunnelAt = now
	local goal = quarry(enemy, attack, context)
	if goal then
		local toward = (goal - enemy.Position) * FLAT
		local distance = toward.Magnitude
		if distance > 0.01 then
			local step = math.min(distance, config.TunnelSpeed * dt)
			enemy.Facing = toward.Unit
			enemy.Position = EnemyBrain.ClampToBounds(enemy.Position + toward.Unit * step, context.Bounds)
		end
	end
	if now >= attack.LandsAt - config.LockTime then
		attack.Lock = { X = enemy.Position.X, Z = enemy.Position.Z }
		return attack.Lock
	end
	return nil
end

------------------------------------------------------------------------
-- Both
------------------------------------------------------------------------

local function lockOf(attack)
	return if attack.State then attack.State.Lock else attack.Lock
end

-- The burst where it locked, once that's known.
function Burrow.Hazards(attack)
	local lock = lockOf(attack)
	if not lock then
		return {}
	end
	local center = Vector3.new(lock.X, 0, lock.Z)
	return {
		{
			Shape = "Circle",
			Center = center,
			Radius = attack.Config.Radius,
			From = attack.LandsAt,
			To = attack.LandsAt + CombatConfig.HAZARDS.INSTANT,
			Damage = attack.Config.Damage,
			KnockFrom = center,
		},
	}
end

------------------------------------------------------------------------
-- Client
------------------------------------------------------------------------

function Burrow.Update(_enemy, attack, update)
	if typeof(update) == "table" and typeof(update.X) == "number" and typeof(update.Z) == "number" then
		attack.State.Lock = { X = update.X, Z = update.Z }
	end
end

-- Hides or shows the model (it's underground), remembering what it hid.
local function setHidden(enemy, state, hidden: boolean)
	if (state.Hidden or false) == hidden or not enemy.Model then
		return
	end
	state.Hidden = hidden
	for _, part in enemy.Model:GetDescendants() do
		if part:IsA("BasePart") then
			part.LocalTransparencyModifier = if hidden then 1 else 0
		end
	end
end

-- A patch of churned earth at `ground`, facing `direction`, fading away on
-- its own timer (it outlives the attack).
local function leaveFurrow(config, ground: Vector3, direction: Vector3)
	local patch = AttackAssets.Clone(get(config, "AssetFolder"), get(config, "FurrowAsset"))
	local jitter = math.rad((math.random() * 2 - 1) * get(config, "FurrowJitter"))
	local facing = CFrame.lookAt(ground, ground + direction) * CFrame.Angles(0, jitter, 0)
	patch.CFrame = facing + UP * patch.Size.Y / 2
	patch.Parent = WorldFilter.PropsFolder()
	local life = get(config, "FurrowLife")
	TweenService:Create(patch, TweenInfo.new(life, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 1 }):Play()
	task.delay(life, function()
		patch:Destroy()
	end)
end

-- The mound of earth over it while it swims: grows in, bobs, leans the way
-- it's going, and leaves a furrow every FurrowSpacing studs.
local function drawMound(enemy, config, state, ground: Vector3, clock: number)
	local mound = state.Mound
	if not mound then
		mound = AttackAssets.CloneOf(get(config, "AssetFolder"), get(config, "MoundAsset"), "Model") :: Model
		for _, part in mound:GetDescendants() do
			if part:IsA("BasePart") then
				part.Anchored = true
				part.CanCollide = false
				part.CanQuery = false
				part.CanTouch = false
			end
		end
		state.Mound = mound
		state.MoundScale = mound:GetScale()
		state.MoundSince = clock
		state.LastFurrow = ground
		mound.Parent = WorldFilter.PropsFolder()
	end
	local moved = (ground - state.LastFurrow) * FLAT
	if moved.Magnitude >= get(config, "FurrowSpacing") then
		leaveFurrow(config, state.LastFurrow, moved.Unit)
		state.LastFurrow = ground
		state.Heading = moved.Unit
	end
	local grow = math.clamp((clock - state.MoundSince) / get(config, "MoundGrowTime"), 0, 1)
	if not state.MoundGrown then
		mound:ScaleTo(state.MoundScale * math.max(grow, 0.01))
		state.MoundGrown = grow >= 1
	end
	-- Until it has swum a furrow's length, the way the model faces.
	local heading = state.Heading or (if enemy.Model then enemy.Model:GetPivot().LookVector * FLAT else Vector3.zAxis)
	if heading.Magnitude < 0.01 then
		heading = Vector3.zAxis
	end
	local bob = math.sin(clock * get(config, "MoundBobSpeed") * math.pi * 2) * get(config, "MoundBobHeight")
	local pose = CFrame.lookAt(ground, ground + heading.Unit) * CFrame.Angles(-math.rad(get(config, "MoundLean")), 0, 0)
	mound:PivotTo(pose + UP * bob * grow)
end

local function removeMound(state)
	if state.Mound then
		state.Mound:Destroy()
		state.Mound = nil
	end
end

-- Studs it sinks: its whole height and a bit, so nothing pokes out.
local function depthOf(enemy, config): number
	return enemy.HipHeight * 2 + get(config, "BuryExtra")
end

function Burrow.Draw(enemy, attack, clock: number, now: number): (CFrame?, boolean)
	local config, state = attack.Config, attack.State
	if clock < attack.StartAt then
		return nil, false
	end
	local depth = depthOf(enemy, config)
	local ground = enemy.RenderPosition - UP * enemy.HipHeight
	local sinkEnds = attack.StartAt + config.SinkTime

	if state.Animated == nil then
		state.Animated = AttackAnimations.Available(enemy, config.DiveAnimation)
	end
	if state.Animated then
		if clock < attack.LandsAt then
			AttackAnimations.Play(enemy, state, config.DiveAnimation, clock - attack.StartAt)
		else
			if not state.DiveHalted then
				state.DiveHalted = true
				AttackAnimations.Halt(enemy, state, config.DiveAnimation)
			end
			AttackAnimations.Play(enemy, state, config.EmergeAnimation, clock - attack.LandsAt)
		end
	end

	-- Its circle, once it's locked, filling by the server's time.
	local lock = state.Lock
	if lock and not state.Circle and not state.Emerged then
		local spot = Vector3.new(lock.X, enemy:GroundAt(lock.X, lock.Z), lock.Z)
		state.Spot = spot
		state.Circle = GroundCircle.new(config, spot, config.Radius)
		state.LockedAt = now
	end
	if state.Circle then
		state.Circle:SetProgress((now - state.LockedAt) / math.max(attack.LandsAt - state.LockedAt, 0.01))
	end

	if clock < sinkEnds then
		if not state.Dived then
			state.Dived = true
			Effects.Burst(ground + UP, get(config, "DustColor"), get(config, "DustParticles"))
		end
		local alpha = (clock - attack.StartAt) / config.SinkTime
		return CFrame.new(0, -depth * alpha * alpha, 0), false
	end
	if clock < attack.LandsAt then
		setHidden(enemy, state, true)
		drawMound(enemy, config, state, ground, clock)
		-- Dirt churning above it as it tunnels.
		if clock >= (state.NextDirt or 0) then
			state.NextDirt = clock + get(config, "TrailInterval")
			Effects.Burst(ground + UP * 0.5, get(config, "DustColor"), get(config, "TrailParticles"))
		end
		return CFrame.new(0, -depth, 0), false
	end

	if not state.Emerged then
		state.Emerged = true
		setHidden(enemy, state, false)
		if state.Circle then
			state.Circle:Destroy()
			state.Circle = nil
		end
		removeMound(state)
		if clock - attack.LandsAt <= EnemyAttacksConfig.LATE_EFFECT_WINDOW then
			Impact.Land(config, state.Spot or ground)
		end
	end
	local alpha = (clock - attack.LandsAt) / config.EmergeTime
	if alpha >= 1 then
		return nil, true
	end
	-- Up out of the ground, over the top and down onto its feet.
	local height = -depth * (1 - alpha) ^ 3 + get(config, "LeapHeight") * 4 * alpha * (1 - alpha)
	return CFrame.new(0, height, 0), false
end

function Burrow.Stop(enemy, attack)
	local state = attack.State
	setHidden(enemy, state, false)
	removeMound(state)
	AttackAnimations.StopAll(enemy, state)
	if state.Circle then
		state.Circle:Destroy()
		state.Circle = nil
	end
end

return Burrow
