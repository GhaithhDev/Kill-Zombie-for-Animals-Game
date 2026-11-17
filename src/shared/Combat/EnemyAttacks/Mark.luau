--[[
	Mark

	Marks players, then bursts where they stand: the Blossom Colossus's
	Blossom Mark and the Thunder Colossus's Chain Lightning. It punishes a
	party standing together: the marked player runs away from the others.

	With a member within MaxDistance, the boss raises its arms (Common/
	Stance, or its SummonAnimation) and up to MaxTargets members (at random)
	are each marked: a circle of Radius under them that follows them,
	filling. LockTime before Windup it stops following: the server takes
	where each marked player is right then and sends it (Step's update), so
	the marked player can still step out. At Windup it bursts there, hitting
	everyone within Radius, marked or not, once between all the marks.

	The burst is StrikeStyle "Burst" (a fireball of StrikeColor, with
	SpikeAsset props bursting up round it when set, Common/Spikes) or "Bolt"
	(a lightning strike, Spikes.Bolt, with an arc to every player it caught,
	Shared.Combat.Lightning). Its look is in EnemyAttacksConfig.Kinds.Mark.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)
local EncounterConfig = require(ReplicatedStorage.Shared.Configs.EncounterConfig)
local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local Arms = require(script.Parent.Common.Arms)
local AttackAnimations = require(script.Parent.Common.AttackAnimations)
local AttackAssets = require(script.Parent.Common.AttackAssets)
local Effects = require(script.Parent.Parent.Juice.Effects)
local GroundCircle = require(script.Parent.Common.GroundCircle)
local HoldStill = require(script.Parent.Common.HoldStill)
local Impact = require(script.Parent.Common.Impact)
local Lightning = require(script.Parent.Parent.Lightning)
local Spikes = require(script.Parent.Common.Spikes)
local Stance = require(script.Parent.Common.Stance)
local WindupGlow = require(script.Parent.Common.WindupGlow)

local FLAT = Vector3.new(1, 0, 1)
local UP = Vector3.yAxis
local DELAY = EncounterConfig.INTERPOLATION_DELAY

local get = EnemyAttacksConfig.Get

type Config = { [string]: any }

local Mark = {}

------------------------------------------------------------------------
-- Server
------------------------------------------------------------------------

function Mark.Validate(config: Config, where: string)
	for _, field in { "Radius", "MaxDistance", "MaxTargets" } do
		if typeof(config[field]) ~= "number" or config[field] <= 0 then
			error(`{where}: a Mark attack needs a {field}, above 0`)
		end
	end
	local lock = get(config, "LockTime")
	if lock < 1 / EncounterConfig.TICK_RATE or lock >= config.Windup then
		error(`{where}: its LockTime must be at least one server tick and shorter than its Windup`)
	end
	local pose = get(config, "SettleTime") + DELAY
	if (config.Recovery or 0) < pose then
		error(`{where}: its Recovery must cover SettleTime and the drawing delay ({pose}s)`)
	end
	AttackAnimations.Check(config, { "SummonAnimation" }, where)
	local style = get(config, "StrikeStyle")
	if style == "Bolt" then
		AttackAssets.Check(config.AssetFolder, get(config, "BoltAsset"), where)
	elseif style ~= "Burst" then
		error(`{where}: its StrikeStyle must be "Burst" or "Bolt"`)
	end
	if get(config, "SpikeAsset") then
		AttackAssets.Check(config.AssetFolder, get(config, "SpikeAsset"), where)
	end
end

function Mark.Plan(enemy, config: Config, context)
	local inReach = {}
	for _, target in context.Targets do
		if ((target.Root.Position - enemy.Position) * FLAT).Magnitude <= config.MaxDistance then
			table.insert(inReach, target)
		end
	end
	if #inReach == 0 then
		return nil
	end
	-- Shuffled, so the same player isn't always the one marked.
	for index = #inReach, 2, -1 do
		local other = math.random(index)
		inReach[index], inReach[other] = inReach[other], inReach[index]
	end
	local marks, starts = {}, {}
	for index = 1, math.min(config.MaxTargets, #inReach) do
		local target = inReach[index]
		table.insert(marks, target.Player.UserId)
		table.insert(starts, target.Root.Position.X)
		table.insert(starts, target.Root.Position.Z)
	end
	return { X = enemy.Position.X, Z = enemy.Position.Z, DirX = enemy.Facing.X, DirZ = enemy.Facing.Z, Marks = marks, Starts = starts }
end

-- Where a marked player is now (their mark's start when they're gone).
local function markedAt(plan, index: number): Vector3
	local player = Players:GetPlayerByUserId(plan.Marks[index])
	local character = player and player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		return root.Position * FLAT
	end
	return Vector3.new(plan.Starts[index * 2 - 1], 0, plan.Starts[index * 2])
end

-- Holds still, and LockTime before the burst pins each mark where its
-- player is. Returns them once: { Points = { x, z... } }.
function Mark.Step(enemy, attack, now: number)
	local plan = attack.Plan
	HoldStill(enemy, plan, plan.DirX, plan.DirZ)
	if attack.Points or now < attack.LandsAt - get(attack.Config, "LockTime") then
		return nil
	end
	local points = {}
	for index = 1, #plan.Marks do
		local at = markedAt(plan, index)
		table.insert(points, at.X)
		table.insert(points, at.Z)
	end
	attack.Points = points
	return { Points = points }
end

------------------------------------------------------------------------
-- Both
------------------------------------------------------------------------

-- One circle per mark once its spot is pinned.
function Mark.Hazards(attack)
	local config = attack.Config
	local points = attack.Points or (attack.State and attack.State.Points)
	local hazards = {}
	if not points then
		return hazards
	end
	for index = 1, #points // 2 do
		hazards[index] = {
			Shape = "Circle",
			Center = Vector3.new(points[index * 2 - 1], 0, points[index * 2]),
			Radius = config.Radius,
			From = attack.LandsAt,
			To = attack.LandsAt + CombatConfig.HAZARDS.INSTANT,
			Damage = config.Damage,
			Group = "Burst",
		}
	end
	return hazards
end

------------------------------------------------------------------------
-- Client
------------------------------------------------------------------------

function Mark.Update(_enemy, attack, update)
	if typeof(update) ~= "table" or typeof(update.Points) ~= "table" then
		return
	end
	for _, value in update.Points do
		if typeof(value) ~= "number" then
			return
		end
	end
	attack.State.Points = update.Points
end

-- Where mark `index` is drawn: pinned once the server says so, else under
-- its player as this client sees them.
local function drawnAt(attack, index: number): Vector3
	local points = attack.State.Points
	if points then
		return Vector3.new(points[index * 2 - 1], 0, points[index * 2])
	end
	return markedAt(attack.Plan, index)
end

-- The burst at `point`: a fireball (and props), or a bolt with arcs to
-- every player it caught.
local function burst(enemy, config: Config, point: Vector3)
	local ground = Vector3.new(point.X, enemy:GroundAt(point.X, point.Z), point.Z)
	if get(config, "StrikeStyle") == "Bolt" then
		Spikes.Bolt(config, ground)
		for _, player in Players:GetPlayers() do
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root and ((root.Position - ground) * FLAT).Magnitude <= config.Radius then
				Lightning.Strike({ ground + UP * 2, root.Position })
			end
		end
	else
		Effects.Fireball(ground + UP, config.Radius, get(config, "StrikeColor"), get(config, "FireballTime"), get(config, "StrikeParticles"))
	end
	if get(config, "SpikeAsset") then
		for i = 1, get(config, "Props") do
			local angle = (i / get(config, "Props")) * math.pi * 2
			local at = ground + Vector3.new(math.cos(angle), 0, math.sin(angle)) * config.Radius * 0.6
			Spikes.Raise(config, Vector3.new(at.X, enemy:GroundAt(at.X, at.Z), at.Z))
		end
	end
	Impact.Land(config, ground)
end

local function clearCircles(state)
	for index, circle in state.Circles or {} do
		circle:Destroy()
		state.Circles[index] = nil
	end
end

function Mark.Draw(enemy, attack, clock: number, now: number): (CFrame?, boolean)
	local config, plan, state = attack.Config, attack.Plan, attack.State
	if not state.Circles then
		state.Circles = {}
	end
	if not state.Burst and now >= attack.StartAt then
		for index = 1, #plan.Marks do
			local at = drawnAt(attack, index)
			local ground = Vector3.new(at.X, enemy:GroundAt(at.X, at.Z), at.Z)
			local circle = state.Circles[index]
			if not circle then
				circle = GroundCircle.new(config, ground, config.Radius)
				state.Circles[index] = circle
			else
				circle:MoveTo(ground)
			end
			circle:SetProgress((now - attack.StartAt) / math.max(attack.LandsAt - attack.StartAt, 0.01))
		end
	end
	-- The burst on the clock the body is drawn at. A pin that arrives late (a
	-- laggy client) still bursts, within LATE_EFFECT_WINDOW; one that never
	-- comes (it was called off) doesn't.
	local late = clock > attack.LandsAt + EnemyAttacksConfig.LATE_EFFECT_WINDOW
	if not state.Burst and clock >= attack.LandsAt and (state.Points or late) then
		state.Burst = true
		clearCircles(state)
		if state.Points then
			for index = 1, #plan.Marks do
				burst(enemy, config, drawnAt(attack, index))
			end
		end
	end

	local glowing = WindupGlow.Update(enemy, attack, clock)
	if clock < attack.StartAt then
		return nil, false
	end
	local finished = clock >= attack.LandsAt + get(config, "SettleTime")
	if state.Animated == nil then
		state.Animated = AttackAnimations.Available(enemy, config.SummonAnimation)
	end
	if state.Animated then
		AttackAnimations.Play(enemy, state, config.SummonAnimation, clock - attack.StartAt)
		return nil, finished and not glowing
	end
	if finished then
		Arms.Lower(state.Arms)
		return nil, not glowing
	end
	return Stance.Slam(enemy, attack, clock, attack.LandsAt), false
end

function Mark.Stop(enemy, attack)
	local state = attack.State
	clearCircles(state)
	AttackAnimations.StopAll(enemy, state)
	Arms.Lower(state.Arms)
	WindupGlow.Stop(enemy)
end

return Mark
