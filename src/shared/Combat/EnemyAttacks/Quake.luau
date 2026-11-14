--[[
	Quake

	The Swampjaw's Swamp Quake. With a member within TriggerRange of it, it
	rears up with both fists overhead (Common/Arms) and roars (Common/Jaw),
	then slams the ground at Windup. A ring shockwave rolls out from it,
	StartRadius to MaxRadius at RingSpeed studs a second, with chunks of
	debris bursting up along it. The ring hits every member it passes who is
	on the ground, once each; jumping as it reaches you clears it, and
	standing beyond MaxRadius is safe. A faint red circle
	(Common/GroundCircle) shows how far it will reach through the wind-up.

	Its hazard (Shared.Combat.Hazards) is a Ring with the Airborne dodge:
	each player's own client judges the jump with perfect timing, and the
	server catches clear hits nobody reported. Its look is in
	EnemyAttacksConfig.Kinds.Quake.

	With a SlamAnimation set on the attack (Common/AttackAnimations, built so
	the fists land at Windup) it plays that from the start instead of its
	code pose (arms, jaw, lean, drop).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local Arms = require(script.Parent.Common.Arms)
local AttackAnimations = require(script.Parent.Common.AttackAnimations)
local AttackAssets = require(script.Parent.Common.AttackAssets)
local ease = require(script.Parent.Common.Ease)
local GroundCircle = require(script.Parent.Common.GroundCircle)
local Impact = require(script.Parent.Common.Impact)
local Jaw = require(script.Parent.Common.Jaw)
local JuiceDirector = require(script.Parent.Parent.Juice.JuiceDirector)
local Lean = require(script.Parent.Common.Lean)
local WindupGlow = require(script.Parent.Common.WindupGlow)
local WorldFilter = require(script.Parent.Parent.WorldFilter)

local FLAT = Vector3.new(1, 0, 1)
local UP = Vector3.yAxis

local get = EnemyAttacksConfig.Get

local Quake = {}

------------------------------------------------------------------------
-- Server
------------------------------------------------------------------------

-- Seconds the ring takes to roll out.
local function rollTime(config): number
	return (config.MaxRadius - config.StartRadius) / config.RingSpeed
end

function Quake.Validate(config, where: string)
	for _, field in { "TriggerRange", "StartRadius", "MaxRadius", "RingSpeed", "RingWidth" } do
		if typeof(config[field]) ~= "number" or config[field] < 0 then
			error(`{where}: a Quake attack needs a {field}, at least 0`)
		end
	end
	if config.RingSpeed <= 0 or config.MaxRadius <= config.StartRadius then
		error(`{where}: its RingSpeed must be above 0 and its MaxRadius above its StartRadius`)
	end
	local raise, slam = get(config, "RaiseTime"), get(config, "SlamTime")
	if raise <= 0 or slam <= 0 or raise + slam > config.Windup then
		error(`{where}: its RaiseTime and SlamTime must be above 0 and fit in its Windup`)
	end
	AttackAnimations.Check(config, { "SlamAnimation" }, where)
	for _, name in get(config, "DebrisAssets") do
		AttackAssets.Check(config.AssetFolder, name, where)
	end
end

function Quake.Plan(enemy, config, context)
	for _, target in context.Targets do
		if ((target.Root.Position - enemy.Position) * FLAT).Magnitude <= config.TriggerRange then
			return { X = enemy.Position.X, Z = enemy.Position.Z, DirX = enemy.Facing.X, DirZ = enemy.Facing.Z }
		end
	end
	return nil
end

-- Stands still through the whole quake.
function Quake.Step(enemy, attack)
	local plan = attack.Plan
	enemy.Facing = Vector3.new(plan.DirX, 0, plan.DirZ)
	enemy.Position = Vector3.new(plan.X, enemy.Position.Y, plan.Z)
end

-- The ring's radius at time `t` (server or render clock).
local function radiusAt(config, landsAt: number, t: number): number
	return math.clamp(config.StartRadius + config.RingSpeed * (t - landsAt), config.StartRadius, config.MaxRadius)
end

------------------------------------------------------------------------
-- Both
------------------------------------------------------------------------

function Quake.Hazards(attack)
	local config, plan = attack.Config, attack.Plan
	local center = Vector3.new(plan.X, 0, plan.Z)
	return {
		{
			Shape = "Ring",
			Center = center,
			StartRadius = config.StartRadius,
			Speed = config.RingSpeed,
			MaxRadius = config.MaxRadius,
			Width = config.RingWidth,
			From = attack.LandsAt,
			To = attack.LandsAt + rollTime(config),
			Dodge = "Airborne",
			Damage = config.Damage,
			KnockFrom = center,
		},
	}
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

local function removeRing(state)
	for _, piece in state.Ring or {} do
		piece:Destroy()
	end
	state.Ring = nil
end

-- The ring: RingSegments low blocks round the circle, laid out by placeRing.
local function makeRing(config): { BasePart }
	local ring = {}
	for _ = 1, get(config, "RingSegments") do
		local piece = Instance.new("Part")
		piece.Name = "QuakeRing"
		piece.Anchored = true
		piece.CanCollide = false
		piece.CanQuery = false
		piece.CanTouch = false
		piece.CastShadow = false
		piece.Material = get(config, "RingMaterial")
		piece.Color = get(config, "RingColor")
		piece.Parent = WorldFilter.PropsFolder()
		table.insert(ring, piece)
	end
	return ring
end

local function placeRing(config, ring: { BasePart }, center: Vector3, radius: number, fade: number)
	local count = #ring
	local length = 2 * math.pi * radius / count * 1.15
	local height = get(config, "RingHeight")
	for index, piece in ring do
		local angle = (index / count) * math.pi * 2
		local at = center + Vector3.new(math.cos(angle) * radius, height / 2, math.sin(angle) * radius)
		piece.Size = Vector3.new(config.RingWidth * get(config, "RingThickness"), height, length)
		piece.CFrame = CFrame.lookAt(at, at + Vector3.new(-math.sin(angle), 0, math.cos(angle)))
		piece.Transparency = fade
	end
end

-- A few chunks of debris thrown up from the ring at `radius`; real physics
-- carries them, and they fade and go on their own.
local function throwDebris(config, center: Vector3, radius: number, count: number)
	local assets = get(config, "DebrisAssets")
	local life = get(config, "DebrisLife")
	for _ = 1, count do
		local angle = math.random() * math.pi * 2
		local outward = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local chunk = AttackAssets.Clone(config.AssetFolder, assets[math.random(#assets)])
		chunk.Anchored = false
		chunk.CanCollide = false
		chunk.CFrame = CFrame.new(center + outward * radius + UP) * CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
		chunk.Parent = WorldFilter.PropsFolder()
		chunk.AssemblyLinearVelocity = UP * get(config, "DebrisSpeed") * (0.7 + math.random() * 0.6) + outward * get(config, "DebrisSpread")
		chunk.AssemblyAngularVelocity = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 20
		TweenService:Create(chunk, TweenInfo.new(life, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 1 }):Play()
		task.delay(life, function()
			chunk:Destroy()
		end)
	end
end

-- The slam: dust, big chunks at its feet, a boom and a hard shake.
local function slam(enemy, config, ground: Vector3)
	Impact.Land(config, ground)
	throwDebris(config, ground, 2, get(config, "SlamDebris"))
	local distance = Impact.DistanceTo(ground)
	if distance < get(config, "ImpactRange") then
		JuiceDirector.Push(get(config, "SlamPush"), 0.05, 0.05, 0.3)
	end
end

-- Arms, lean, drop and jaw for `clock`: rearing up with fists overhead and
-- roaring through the wind-up, slamming down at Windup, holding, then back.
local function stance(config, attack, clock: number): (number, number, number, number)
	local raised, slammed = get(config, "RaisedForward"), get(config, "SlamForward")
	local rear, forward, drop, roar = get(config, "RearLean"), get(config, "SlamLean"), get(config, "SlamDrop"), get(config, "JawOpen")
	local raiseEnd = attack.StartAt + get(config, "RaiseTime")
	local slamStart = attack.LandsAt - get(config, "SlamTime")
	local holdEnd = attack.LandsAt + get(config, "HoldTime")
	if clock < raiseEnd then
		local alpha = ease((clock - attack.StartAt) / get(config, "RaiseTime"), Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		return raised * alpha, -rear * alpha, 0, roar * math.min(alpha, 1)
	elseif clock < slamStart then
		return raised, -rear, 0, roar
	elseif clock < attack.LandsAt then
		local alpha = ease((clock - slamStart) / get(config, "SlamTime"), Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		return raised + (slammed - raised) * alpha, -rear + (rear + forward) * alpha, drop * alpha, roar * (1 - alpha)
	elseif clock < holdEnd then
		return slammed, forward, drop, 0
	end
	local alpha = ease((clock - holdEnd) / get(config, "SettleTime"), Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	return slammed * (1 - alpha), forward * (1 - alpha), drop * (1 - alpha), 0
end

function Quake.Draw(enemy, attack, clock: number, now: number): (CFrame?, boolean)
	local config, plan, state = attack.Config, attack.Plan, attack.State
	state.Ground = state.Ground or Vector3.new(plan.X, enemy:GroundAt(plan.X, plan.Z), plan.Z)
	local ground = state.Ground
	local rollEnd = attack.LandsAt + rollTime(config)

	-- How far it will reach, filling by the server's time until the slam.
	if not state.Telegraphed then
		state.Telegraphed = true
		state.Circle = GroundCircle.new(config, ground, config.MaxRadius)
		if Impact.DistanceTo(ground) < get(config, "ImpactRange") then
			JuiceDirector.PlaySound(get(config, "RoarSound"), 0.05)
		end
	end
	if state.Circle then
		if now >= attack.LandsAt then
			removeTelegraph(state)
		else
			state.Circle:SetProgress((now - attack.StartAt) / math.max(attack.LandsAt - attack.StartAt, 0.01))
		end
	end

	-- The slam and the ring go by the clock the body is drawn at.
	if clock >= attack.LandsAt and not state.Slammed then
		state.Slammed = true
		slam(enemy, config, ground)
		state.Ring = makeRing(config)
	end
	if state.Ring then
		if clock >= rollEnd then
			removeRing(state)
		else
			local radius = radiusAt(config, attack.LandsAt, clock)
			local fadeFrom = config.MaxRadius - get(config, "RingFadeDistance")
			local fade = math.clamp((radius - fadeFrom) / get(config, "RingFadeDistance"), 0, 1)
			placeRing(config, state.Ring, ground, radius, fade)
			if clock - (state.DebrisAt or 0) >= get(config, "DebrisInterval") then
				state.DebrisAt = clock
				throwDebris(config, ground, radius, get(config, "DebrisPerBurst"))
			end
		end
	end

	local glowing = WindupGlow.Update(enemy, attack, clock)
	if clock < attack.StartAt then
		return nil, false
	end
	local finished = clock >= attack.LandsAt + get(config, "HoldTime") + get(config, "SettleTime")
	if state.Animated == nil then
		state.Animated = AttackAnimations.Available(enemy, config.SlamAnimation)
	end
	if state.Animated then
		AttackAnimations.Play(enemy, state, config.SlamAnimation, clock - attack.StartAt)
		return nil, finished and not state.Ring and not glowing
	end
	local forward, lean, drop, jaw = stance(config, attack, clock)
	if finished and not state.Ring then
		Arms.Lower(state.Arms)
		Jaw.Close(state)
		return nil, not glowing
	end
	state.Arms = Arms.Pose(enemy.Model, state.Arms, forward, 0, 1, get(config, "ArmRig"))
	Jaw.Set(enemy.Model, config, state, jaw)
	return Lean.Pose(enemy, 0, lean) * CFrame.new(0, -drop, 0), false
end

function Quake.Stop(enemy, attack)
	local state = attack.State
	removeTelegraph(state)
	removeRing(state)
	AttackAnimations.StopAll(enemy, state)
	Arms.Lower(state.Arms)
	Jaw.Close(state)
	WindupGlow.Stop(enemy)
end

return Quake
