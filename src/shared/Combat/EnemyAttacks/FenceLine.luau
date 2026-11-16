--[[
	FenceLine

	The Undead Scarecrow's Pitchfork Fence. It turns to a member between
	MinDistance and MaxDistance of it, raises a pitchfork overhead with both
	hands (Common/Arms) and stabs it into the ground StabReach in front of
	it. From the stab a line of broken fences bursts out of the ground toward
	where that member stood, one fence every TickInterval (each a tick), until
	it reaches them. Each fence hits whoever stands on its stretch of the line
	as it bursts up, once per attack (its hazards, Shared.Combat.Hazards: a
	box per fence). Then the fences stand for HoldTime as a
	wall and fade away. With FenceCollides they're solid to players: each
	turns solid once it has risen and the local player isn't inside it
	(Common/SolidWhenClear), so it never wedges or flings anyone. Shots, shells and enemy footing skip them
	(they live in WorldFilter's props folder).

	A red strip on the ground (Common/GroundStrip) shows the whole line,
	filling from the stab outward through the wind-up, so players can step
	off it. The line holds up to Ticks fences; a nearer target needs fewer, and
	the ticks past them hit nothing.

	The pitchfork is a part welded to the right arm, placed so its tines meet
	the ground at the stab pose (ForkOffset); an attack with ForkAsset false
	strikes bare-handed (the Fossil Warden's Pillar Row, whose "fences" are
	pillars). ArmRig names the shoulders for a rig that isn't R6 (Common/Arms).
	With a StabAnimation set (Common/AttackAnimations, built so the strike
	lands at Windup) it plays that instead of the code pose, and holds no
	pitchfork, whose weld assumes the code pose. The fences outlive the attack:
	they fade on their own timer, even if the enemy dies. Its look is in
	EnemyAttacksConfig.Kinds.FenceLine; the parts come from
	Shared.Assets.BossAttacks.<AssetFolder> (Common/AttackAssets).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)
local EnemiesConfig = require(ReplicatedStorage.Shared.Configs.EnemiesConfig)
local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local Arms = require(script.Parent.Common.Arms)
local AttackAnimations = require(script.Parent.Common.AttackAnimations)
local AttackAssets = require(script.Parent.Common.AttackAssets)
local ease = require(script.Parent.Common.Ease)
local Effects = require(script.Parent.Parent.Juice.Effects)
local EnemyBrain = require(script.Parent.Parent.EnemyBrain)
local GroundStrip = require(script.Parent.Common.GroundStrip)
local HoldStill = require(script.Parent.Common.HoldStill)
local Impact = require(script.Parent.Common.Impact)
local JuiceDirector = require(script.Parent.Parent.Juice.JuiceDirector)
local Lean = require(script.Parent.Common.Lean)
local SolidWhenClear = require(script.Parent.Common.SolidWhenClear)
local WindupGlow = require(script.Parent.Common.WindupGlow)
local WorldFilter = require(script.Parent.Parent.WorldFilter)

local FLAT = Vector3.new(1, 0, 1)
local UP = Vector3.yAxis

local get = EnemyAttacksConfig.Get

local FenceLine = {}

------------------------------------------------------------------------
-- Server
------------------------------------------------------------------------

function FenceLine.Validate(config, where: string)
	for _, field in { "MinDistance", "MaxDistance", "SegmentSpacing", "HitWidth", "StabReach" } do
		if typeof(config[field]) ~= "number" or config[field] < 0 then
			error(`{where}: a FenceLine attack needs a {field}, at least 0`)
		end
	end
	if config.SegmentSpacing <= 0 or config.MaxDistance <= config.MinDistance then
		error(`{where}: its SegmentSpacing must be above 0 and its MaxDistance above its MinDistance`)
	end
	if config.MinDistance <= config.StabReach then
		error(`{where}: its MinDistance must be past its StabReach, or a target inside the stab gets a line behind them`)
	end
	local needed = math.ceil(config.MaxDistance / config.SegmentSpacing)
	if (config.Ticks or 1) < needed then
		error(`{where}: needs at least {needed} Ticks, one per fence over its MaxDistance`)
	end
	local raise, slam = get(config, "RaiseTime"), get(config, "SlamTime")
	if raise <= 0 or slam <= 0 or raise + slam > config.Windup then
		error(`{where}: its RaiseTime and SlamTime must be above 0 and fit in its Windup`)
	end
	if (config.Recovery or 0) < EnemiesConfig.HitWindow(config) + get(config, "SettleTime") then
		error(`{where}: its Recovery must cover its ticks plus its SettleTime, or it walks off still stabbing`)
	end
	if get(config, "ForkAsset") then
		AttackAssets.Check(config.AssetFolder, get(config, "ForkAsset"), where)
	end
	AttackAnimations.Check(config, { "StabAnimation" }, where)
	AttackAssets.Check(config.AssetFolder, get(config, "FenceAsset"), where)
end

function FenceLine.Plan(enemy, config, context)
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
	local toward = (chosen.Root.Position - enemy.Position) * FLAT
	local direction = toward.Unit
	local start = enemy.Position + direction * config.StabReach
	local finish = EnemyBrain.ClampToBounds(chosen.Root.Position, context.Bounds)
	local length = math.max(((finish - start) * FLAT):Dot(direction), config.SegmentSpacing)
	return {
		X = enemy.Position.X,
		Z = enemy.Position.Z,
		DirX = direction.X,
		DirZ = direction.Z,
		StartX = start.X,
		StartZ = start.Z,
		Count = math.clamp(math.ceil(length / config.SegmentSpacing), 1, config.Ticks or 1),
	}
end

-- Stands still facing the line for the whole attack.
function FenceLine.Step(enemy, attack)
	local plan = attack.Plan
	HoldStill(enemy, plan, plan.DirX, plan.DirZ)
end

-- The middle of fence `index` (1 is at the stab), on the ground plane.
local function segmentCenter(config, plan, index: number): Vector3
	local direction = Vector3.new(plan.DirX, 0, plan.DirZ)
	return Vector3.new(plan.StartX, 0, plan.StartZ) + direction * ((index - 0.5) * config.SegmentSpacing)
end

------------------------------------------------------------------------
-- Both
------------------------------------------------------------------------

-- One box per fence (Shared.Combat.Hazards), each dangerous the moment it
-- bursts up; between them a player is hit once.
function FenceLine.Hazards(attack)
	local config, plan = attack.Config, attack.Plan
	local direction = Vector3.new(plan.DirX, 0, plan.DirZ)
	local hazards = {}
	for index = 1, plan.Count do
		local burstsAt = attack.LandsAt + (index - 1) * (config.TickInterval or 0)
		hazards[index] = {
			Shape = "Box",
			Center = segmentCenter(config, plan, index),
			Direction = direction,
			Length = config.SegmentSpacing,
			Width = config.HitWidth,
			From = burstsAt,
			To = burstsAt + CombatConfig.HAZARDS.INSTANT,
			Damage = config.Damage,
			Group = "Fence",
		}
	end
	return hazards
end

------------------------------------------------------------------------
-- Client
------------------------------------------------------------------------

-- Clones the pitchfork into the model, welded to the right arm where it sits
-- at the stab pose. Nil for a model without the joints.
local function holdFork(enemy, config, state): BasePart?
	local model = enemy.Model
	local torso = model:FindFirstChild("Torso")
	local arm = model:FindFirstChild("Right Arm")
	local shoulder = torso and torso:FindFirstChild("Right Shoulder")
	local rootJoint = enemy.Root:FindFirstChild("RootJoint")
	if not (arm and shoulder and shoulder:IsA("Motor6D") and rootJoint and rootJoint:IsA("Motor6D")) then
		return nil
	end
	local armInTorso = Arms.PosedOffset(state.Arms, shoulder, get(config, "StabForward"), get(config, "ArmSide"))
	if not armInTorso then
		return nil
	end
	local torsoInRoot = rootJoint.C0 * rootJoint.C1:Inverse()
	local forkInRoot = CFrame.new(get(config, "ForkOffset") * enemy.BaseScale)

	local fork = AttackAssets.Clone(config.AssetFolder, get(config, "ForkAsset"))
	fork.Anchored = false
	fork.Massless = true
	fork.Size *= enemy.BaseScale
	local weld = Instance.new("Weld")
	weld.Part0 = arm :: BasePart
	weld.Part1 = fork
	weld.C0 = (torsoInRoot * armInTorso):Inverse() * forkInRoot
	weld.Parent = fork
	fork.Parent = model
	return fork
end

-- Fades the fences out and removes them, HoldTime after `from` (os.clock).
local function fadeLater(config, fences: { BasePart }, from: number)
	local wait = math.max(0, from + get(config, "HoldTime") - os.clock())
	local fadeTime = get(config, "FadeTime")
	task.delay(wait, function()
		local info = TweenInfo.new(fadeTime, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		for _, fence in fences do
			if fence.Parent then
				SolidWhenClear.Release(fence)
				local sunk = fence.CFrame - UP * (fence.Size.Y * get(config, "FadeSink"))
				TweenService:Create(fence, info, { Transparency = 1, CFrame = sunk }):Play()
			end
		end
		task.delay(fadeTime, function()
			for _, fence in fences do
				fence:Destroy()
			end
		end)
	end)
end

-- Fence `index` bursting up out of the ground, with dust and a crack that
-- climbs in pitch along the line.
local function raiseFence(enemy, attack, index: number)
	local config, plan, state = attack.Config, attack.Plan, attack.State
	local center = segmentCenter(config, plan, index)
	local groundY = enemy:GroundAt(center.X, center.Z)
	local direction = Vector3.new(plan.DirX, 0, plan.DirZ)

	local fence = AttackAssets.Clone(config.AssetFolder, get(config, "FenceAsset"))
	local height = fence.Size.Y
	-- Its long side (X) along the line, tipped a little at random, sometimes
	-- turned round, so the line looks thrown together.
	local jitter = math.rad((math.random() * 2 - 1) * get(config, "FenceYawJitter"))
	local flip = if math.random() < 0.5 then math.pi else 0
	local position = Vector3.new(center.X, groundY + height / 2 - get(config, "FenceSink"), center.Z)
	local final = CFrame.fromMatrix(position, direction, UP) * CFrame.Angles(0, jitter + flip, 0)
	fence.CFrame = final - UP * height
	fence.Parent = WorldFilter.PropsFolder()
	table.insert(state.Fences, fence)
	local rise = TweenService:Create(fence, TweenInfo.new(get(config, "RiseTime"), Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		CFrame = final,
	})
	rise:Play()
	if get(config, "FenceCollides") then
		task.delay(get(config, "RiseTime"), SolidWhenClear.Turn, fence)
	end

	local ground = Vector3.new(center.X, groundY, center.Z)
	Effects.Burst(ground + UP, get(config, "DustColor"), get(config, "FenceDustParticles"))
	local range = get(config, "ImpactRange")
	local distance = Impact.DistanceTo(ground)
	if distance < range then
		local pitch = math.min(1 + get(config, "FencePitchStep") * (index - 1), get(config, "FencePitchMax"))
		JuiceDirector.PlaySound(get(config, "FenceSound"), 0.05, pitch)
		JuiceDirector.Shake(get(config, "FenceShake") * (1 - distance / range))
	end
end

local function removeTelegraph(state)
	if state.Strip then
		state.Strip:Destroy()
		state.Strip = nil
	end
end

local function removeFork(state)
	if state.Fork then
		state.Fork:Destroy()
		state.Fork = nil
	end
end

-- The arms' pose and the body's lean for `clock`: raised overhead through
-- the wind-up, slammed down to the stab, held while the fences run, then
-- back to hanging. Returns forward, side, hold and lean.
local function stance(config, attack, clock: number): (number, number, number, number)
	local raised, stab, side = get(config, "RaisedForward"), get(config, "StabForward"), get(config, "ArmSide")
	local raiseEnd = attack.StartAt + get(config, "RaiseTime")
	local slamStart = attack.LandsAt - get(config, "SlamTime")
	local holdEnd = attack.LandsAt + EnemiesConfig.HitWindow(config)
	local rearLean, stabLean = get(config, "RaiseLean"), get(config, "StabLean")
	if clock < raiseEnd then
		local alpha = ease((clock - attack.StartAt) / get(config, "RaiseTime"), Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		return raised * alpha, side * alpha, math.min(alpha, 1), -rearLean * alpha
	elseif clock < slamStart then
		return raised, side, 1, -rearLean
	elseif clock < attack.LandsAt then
		local alpha = ease((clock - slamStart) / get(config, "SlamTime"), Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		return raised + (stab - raised) * alpha, side, 1, -rearLean + (rearLean + stabLean) * alpha
	elseif clock < holdEnd then
		return stab, side, 1, stabLean
	end
	local alpha = ease((clock - holdEnd) / get(config, "SettleTime"), Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	return stab * (1 - alpha), side * (1 - alpha), 1 - alpha, stabLean * (1 - alpha)
end

function FenceLine.Draw(enemy, attack, clock: number, now: number): (CFrame?, boolean)
	local config, plan, state = attack.Config, attack.Plan, attack.State
	local window = EnemiesConfig.HitWindow(config)
	local direction = Vector3.new(plan.DirX, 0, plan.DirZ)

	-- The strip goes by the server's time: it's full as the stab lands, and
	-- stays until the last fence is up.
	if not state.Telegraphed then
		state.Telegraphed = true
		state.Fences = {}
		local start = Vector3.new(plan.StartX, enemy:GroundAt(plan.StartX, plan.StartZ), plan.StartZ)
		state.Strip = GroundStrip.new(config, start, direction, plan.Count * config.SegmentSpacing, config.HitWidth)
	end
	if state.Strip then
		if now >= attack.LandsAt + window then
			removeTelegraph(state)
		else
			state.Strip:SetProgress((now - attack.StartAt) / math.max(attack.LandsAt - attack.StartAt, 0.01))
		end
	end

	-- Fences come on the clock the body is drawn at, so the first bursts up
	-- as the pitchfork strikes.
	if clock >= attack.LandsAt then
		local interval = config.TickInterval or math.huge
		local due = math.min(math.floor((clock - attack.LandsAt) / interval) + 1, plan.Count)
		for index = (state.Raised or 0) + 1, due do
			if index == 1 then
				local stab = Vector3.new(plan.StartX, enemy:GroundAt(plan.StartX, plan.StartZ), plan.StartZ)
				Impact.Land(config, stab)
			end
			raiseFence(enemy, attack, index)
		end
		state.Raised = due
		if due == plan.Count and not state.FadeQueued then
			state.FadeQueued = true
			fadeLater(config, state.Fences, os.clock() + get(config, "RiseTime"))
		end
	end

	local glowing = WindupGlow.Update(enemy, attack, clock)
	if clock < attack.StartAt then
		return nil, false
	end
	local finished = clock >= attack.LandsAt + window + get(config, "SettleTime")
	if state.Animated == nil then
		state.Animated = AttackAnimations.Available(enemy, config.StabAnimation)
	end
	if state.Animated then
		AttackAnimations.Play(enemy, state, config.StabAnimation, clock - attack.StartAt)
		return nil, finished and not glowing
	end
	-- Only once the body starts acting it out: the weld assumes the arms are
	-- posed, and before this they still hang.
	local rig = get(config, "ArmRig")
	if not state.Arms then
		state.Arms = Arms.Pose(enemy.Model, nil, 0, 0, 0, rig)
		state.Fork = if get(config, "ForkAsset") then holdFork(enemy, config, state) else nil
	end
	local forward, side, hold, lean = stance(config, attack, clock)
	if finished then
		Arms.Lower(state.Arms)
		removeFork(state)
		return nil, not glowing
	end
	state.Arms = Arms.Pose(enemy.Model, state.Arms, forward, side, hold, rig)
	return Lean.Pose(enemy, 0, lean), false
end

function FenceLine.Stop(enemy, attack)
	local state = attack.State
	removeTelegraph(state)
	removeFork(state)
	Arms.Lower(state.Arms)
	AttackAnimations.StopAll(enemy, state)
	WindupGlow.Stop(enemy)
	-- Called off part way (it died, froze, the fight ended): what's up still
	-- stands its HoldTime, then fades.
	if state.Fences and not state.FadeQueued then
		state.FadeQueued = true
		fadeLater(attack.Config, state.Fences, os.clock())
	end
end

return FenceLine
