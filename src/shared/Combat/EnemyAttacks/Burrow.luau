--[[
	Burrow

	A zombie diving underground and bursting up under a player. It goes for
	a member between MinDistance and MaxDistance of it: it sinks into the
	ground over SinkTime in a spray of dirt, then tunnels toward them at
	TunnelSpeed (dirt churning above it, the model hidden), following them
	as they move. LockTime before Windup it stops where it is and a red circle
	of Radius fills there; at Windup it bursts up out of it, hitting everyone
	inside (its Knockback throws them up and away) and landing back on its
	feet over EmergeTime.

	Underground it can't be hurt (set the attack Invulnerable, so clients
	stop aiming at it too). The server moves it (Step) and sends the spot it
	locked (an update), which is where the hit is, on every side. Its look is
	in EnemyAttacksConfig.Kinds.Burrow.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)
local EncounterConfig = require(ReplicatedStorage.Shared.Configs.EncounterConfig)
local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local Effects = require(script.Parent.Parent.Juice.Effects)
local EnemyBrain = require(script.Parent.Parent.EnemyBrain)
local GroundCircle = require(script.Parent.Common.GroundCircle)
local HoldStill = require(script.Parent.Common.HoldStill)
local Impact = require(script.Parent.Common.Impact)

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
	if state.Circle then
		state.Circle:Destroy()
		state.Circle = nil
	end
end

return Burrow
