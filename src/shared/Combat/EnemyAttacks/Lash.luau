--[[
	Lash

	The Pharaoh Mummy's Bandage Lash. It turns to a member between
	MinDistance and MaxDistance of it and pulls its arm back while the
	bandage (a strip of cloth bent by code, Common/BoneStrip) sits rolled up
	in its hand. A thin strip on the ground (Common/GroundStrip) shows the
	line, aimed where that member stood, filling through the wind-up. At
	Windup the bandage unrolls down the line in ExtendTime, rippling, and
	snaps straight at full reach (Overshoot studs past them).

	The first player the bandage reaches is caught (its hazard, a Box that
	grows with the bandage, catches one player: Victims 1). The bandage
	coils round them (a spiral, WrapLength studs of it) and they're pulled
	in toward the boss (its Knockback with Pull, LocalKnockback), landing
	StopShort studs in front of it, held for the stun, then let go as the
	bandage reels back. With nobody caught it hangs out OutHoldTime and
	reels back in.

	Who's caught: the caught player's own client knows the moment its judge
	calls the hit (attack.State.JudgeHits); everyone else hears it from the
	server, which sends the caught player's UserId once (Step's update)
	after it takes the hit. The bandage then glides onto them.

	The line starts at the hand's spot (HandSide studs right and HandForward
	studs ahead of the boss's centre), the same on every side, so what's
	drawn is what hits. Its look is in EnemyAttacksConfig.Kinds.Lash; the
	strip and its knotted tip come from Shared.Assets.BossAttacks.<AssetFolder>.
	With a ThrowAnimation set on the attack (Common/AttackAnimations, built
	so the arm throws at Windup) it plays that instead of its code pose
	(the right arm, Common/Arms with ArmRig).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)
local EncounterConfig = require(ReplicatedStorage.Shared.Configs.EncounterConfig)
local EnemiesConfig = require(ReplicatedStorage.Shared.Configs.EnemiesConfig)
local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local Arms = require(script.Parent.Common.Arms)
local AttackAnimations = require(script.Parent.Common.AttackAnimations)
local AttackAssets = require(script.Parent.Common.AttackAssets)
local BoneStrip = require(script.Parent.Common.BoneStrip)
local ease = require(script.Parent.Common.Ease)
local EnemyBrain = require(script.Parent.Parent.EnemyBrain)
local GroundStrip = require(script.Parent.Common.GroundStrip)
local HoldStill = require(script.Parent.Common.HoldStill)
local HazardJudge = require(script.Parent.Parent.Hazards.Judge)
local Impact = require(script.Parent.Common.Impact)
local JuiceDirector = require(script.Parent.Parent.Juice.JuiceDirector)
local WindupGlow = require(script.Parent.Common.WindupGlow)
local WorldFilter = require(script.Parent.Parent.WorldFilter)

local FLAT = Vector3.new(1, 0, 1)
local UP = Vector3.yAxis
-- The group its hazard hits under, which is also the key a caught player's
-- own judge keeps the catch under.
local GROUP = "Lash"

local get = EnemyAttacksConfig.Get

local Lash = {}

------------------------------------------------------------------------
-- Server
------------------------------------------------------------------------

function Lash.Validate(config, where: string)
	for _, field in { "MinDistance", "MaxDistance", "Overshoot", "HitWidth", "ExtendTime", "HandSide", "HandForward" } do
		if typeof(config[field]) ~= "number" then
			error(`{where}: a Lash attack needs a {field}`)
		end
	end
	if config.MaxDistance <= config.MinDistance or config.ExtendTime <= 0 or config.HitWidth <= 0 then
		error(`{where}: its MaxDistance must be above its MinDistance, and ExtendTime and HitWidth above 0`)
	end
	local knockback = config.Knockback
	if typeof(knockback) ~= "table" or not knockback.Pull or typeof(knockback.Force) ~= "number" or typeof(knockback.StopShort) ~= "number" or typeof(knockback.Stun) ~= "number" then
		error(`{where}: a Lash attack needs a Knockback with Pull = true, Force (pull speed), StopShort and Stun`)
	end
	if knockback.Force <= 0 or knockback.StopShort < 0 or knockback.Stun < 0 then
		error(`{where}: its Knockback's Force must be above 0, and StopShort and Stun at least 0`)
	end
	local strip = AttackAssets.Find(config.AssetFolder, get(config, "StripAsset"))
	AttackAssets.Check(config.AssetFolder, get(config, "StripAsset"), where)
	AttackAssets.Check(config.AssetFolder, get(config, "TipAsset"), where)
	BoneStrip.Check(strip, where)
	local needed = config.MaxDistance + config.Overshoot + get(config, "WrapLength") + get(config, "CoilSpare")
	if strip and needed > strip.Size.Z then
		error(`{where}: its reach, wrap and coil need {needed} studs of bandage, more than the strip's {strip.Size.Z}`)
	end
	-- Caught or not, the bandage must be back before its next attack reaches
	-- clients, which draw INTERPOLATION_DELAY behind the server.
	local hold = math.max(get(config, "OutHoldTime"), get(config, "WrapHold"))
	local covered = config.ExtendTime + hold + get(config, "RetractTime") + EncounterConfig.INTERPOLATION_DELAY
	if (config.Recovery or 0) < covered then
		error(`{where}: its Recovery must cover ExtendTime, the longer of OutHoldTime and WrapHold, RetractTime and the drawing delay ({covered}s), or the bandage is cut off`)
	end
	AttackAnimations.Check(config, { "ThrowAnimation", "ReelAnimation" }, where)
end

-- Where the bandage leaves from, flat: the hand's spot for the boss at
-- `center` facing `facing`.
local function handSpot(config, center: Vector3, facing: Vector3): Vector3
	local right = facing:Cross(UP)
	return (center + right * config.HandSide + facing * config.HandForward) * FLAT
end

function Lash.Plan(enemy, config, context)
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
	local facing = ((chosen.Root.Position - enemy.Position) * FLAT).Unit
	local start = handSpot(config, enemy.Position, facing)
	local aim = EnemyBrain.ClampToBounds(chosen.Root.Position, context.Bounds) * FLAT
	local direction = (aim - start).Unit
	local reach = math.min((aim - start).Magnitude + config.Overshoot, config.MaxDistance + config.Overshoot)
	return {
		X = enemy.Position.X,
		Z = enemy.Position.Z,
		FaceX = facing.X,
		FaceZ = facing.Z,
		StartX = start.X,
		StartZ = start.Z,
		DirX = direction.X,
		DirZ = direction.Z,
		Reach = reach,
	}
end

-- Stands still facing its target, and tells the party who it caught, once.
function Lash.Step(enemy, attack)
	local plan = attack.Plan
	HoldStill(enemy, plan, plan.FaceX, plan.FaceZ)
	if attack.CaughtSent then
		return nil
	end
	local hazard = Lash.Hazards(attack)[1]
	for userId in HazardJudge.VictimsOf(attack, hazard, 1) do
		attack.CaughtSent = true
		return { Caught = userId }
	end
	return nil
end

------------------------------------------------------------------------
-- Both
------------------------------------------------------------------------

-- How far out the bandage's tip is at time `t` (server or render clock).
local function extentAt(attack, t: number): number
	local config, plan = attack.Config, attack.Plan
	local alpha = ease((t - attack.LandsAt) / config.ExtendTime, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
	return plan.Reach * alpha
end

-- When the tip reached a player at `position` (server or render clock): the
-- moment its extent passed their distance along the line. Every client works
-- it out the same way, so the caught player and those told later by the
-- server run the same timeline.
local function reachedAt(attack, position: Vector3): number
	local config, plan = attack.Config, attack.Plan
	local start = Vector3.new(plan.StartX, 0, plan.StartZ)
	local along = ((position - start) * FLAT):Dot(Vector3.new(plan.DirX, 0, plan.DirZ))
	local alpha = math.clamp(along / plan.Reach, 0, 1)
	-- The inverse of extentAt's Quart Out.
	local progress = 1 - (1 - alpha) ^ 0.25
	return attack.LandsAt + config.ExtendTime * progress
end

-- One box from the hand's spot to the tip, growing as the bandage flies,
-- so it covers all it has passed. It catches one player.
function Lash.Hazards(attack)
	local config, plan = attack.Config, attack.Plan
	local start = Vector3.new(plan.StartX, 0, plan.StartZ)
	local direction = Vector3.new(plan.DirX, 0, plan.DirZ)
	local boss = Vector3.new(plan.X, 0, plan.Z)
	return {
		{
			Shape = "Box",
			Center = function(t: number): Vector3
				return start + direction * (extentAt(attack, t) / 2)
			end,
			Length = function(t: number): number
				return extentAt(attack, t)
			end,
			Direction = direction,
			Width = config.HitWidth,
			From = attack.LandsAt,
			To = attack.LandsAt + config.ExtendTime + CombatConfig.HAZARDS.INSTANT,
			Damage = config.Damage,
			Group = GROUP,
			Victims = 1,
			-- Whoever is nearer the hand along the line is reached first.
			ClaimOrder = function(position: Vector3): number
				return ((position - start) * FLAT):Dot(direction)
			end,
			KnockFrom = boss,
		},
	}
end

------------------------------------------------------------------------
-- Client
------------------------------------------------------------------------

-- The hand the bandage leaves from, in the world (its HandPart's lower end),
-- or the hand's spot at the boss's chest height without one.
local function handPosition(enemy, config, plan): Vector3
	local hand = enemy.Model and enemy.Model:FindFirstChild(get(config, "HandPart"))
	if hand and hand:IsA("BasePart") then
		return (hand.CFrame * CFrame.new(0, -hand.Size.Y / 2, 0)).Position
	end
	return Vector3.new(plan.StartX, enemy.Root.Position.Y, plan.StartZ)
end

-- The caught player's root, if the bandage has caught someone this client
-- can see: itself (its own judge's hit), or whom the server named.
local function caughtRoot(attack): BasePart?
	local state = attack.State
	local player
	if state.CaughtUserId then
		player = Players:GetPlayerByUserId(state.CaughtUserId)
	elseif state.JudgeHits and state.JudgeHits[GROUP] then
		player = Players.LocalPlayer
	end
	local character = player and player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- What the strip is doing at `clock`: how far it's out along the line
-- (`extent`), how much of it is round the caught player (`wrap`), how much it
-- ripples, and whether it's all back in the hand.
local function shape(attack, clock: number, caught: boolean): (number, number, number, boolean)
	local config, plan, state = attack.Config, attack.Plan, attack.State
	local extendEnd = attack.LandsAt + config.ExtendTime
	if clock < attack.LandsAt then
		return 0, 0, 0, false
	end
	if clock < extendEnd then
		return extentAt(attack, clock), 0, 1, false
	end
	if caught then
		local since = clock - state.CatchClock
		local wrap = get(config, "WrapLength") * ease(since / get(config, "WrapTime"), Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		local releaseAt = get(config, "WrapHold")
		if since < releaseAt then
			return plan.Reach, wrap, 0, false
		end
		local back = (since - releaseAt) / get(config, "RetractTime")
		return plan.Reach * (1 - math.min(back, 1)), wrap * (1 - math.min(back * 2, 1)), 0, back >= 1
	end
	local outEnd = extendEnd + get(config, "OutHoldTime")
	local ripple = 1 - math.clamp((clock - extendEnd) / get(config, "RippleFade"), 0, 1)
	if clock < outEnd then
		return plan.Reach, 0, ripple, false
	end
	local back = (clock - outEnd) / get(config, "RetractTime")
	return plan.Reach * (1 - ease(back, Enum.EasingStyle.Quad, Enum.EasingDirection.In)), 0, 0, back >= 1
end

-- The path the strip lies along (BoneStrip): `s` studs back from its tip.
-- Round the caught player first (the spiral, tip deepest), then the line
-- back to the hand, then rolled up in the hand.
local function pathFor(attack, stripLength: number, hand: Vector3, finish: Vector3, wrap: number, ripple: number, victim: BasePart?, clock: number)
	local config = attack.Config
	local toFinish = finish - hand
	-- Never more line than the bandage has left after the wrap and the coil,
	-- so the hand end can't come up short.
	local length = math.min(toFinish.Magnitude, stripLength - wrap - get(config, "CoilSpare"))
	local direction = if length > 0.01 then toFinish.Unit else Vector3.new(attack.Plan.DirX, 0, attack.Plan.DirZ)
	local side = direction:Cross(UP)
	side = if side.Magnitude > 0.01 then side.Unit else Vector3.xAxis
	local up = side:Cross(direction).Unit
	local coilRadius = get(config, "CoilRadius")
	local amplitude = get(config, "RippleAmplitude") * ripple
	local waves, speed = get(config, "RippleWaves"), get(config, "RippleSpeed")

	local wrapRadius, pitch, center, startAngle = 0, 0, Vector3.zero, 0
	if victim and wrap > 0 then
		wrapRadius = math.max(victim.Size.X, victim.Size.Z) / 2 + get(config, "WrapPadding")
		pitch = get(config, "WrapPitch")
		center = victim.Position + UP * get(config, "WrapTop")
		local back = (hand - victim.Position) * FLAT
		startAngle = math.atan2(back.Z, back.X)
	end

	return function(s: number): (Vector3, Vector3)
		if victim and s < wrap then
			local along = wrap - s
			local angle = startAngle + along / wrapRadius
			local radial = Vector3.new(math.cos(angle), 0, math.sin(angle))
			return center + radial * wrapRadius - UP * (along * pitch), radial
		end
		local back = s - wrap
		if back < length then
			local distance = length - back
			local bulge = amplitude * math.sin(math.pi * distance / math.max(length, 1))
			local wave = math.sin(distance * waves - clock * speed)
			return hand + direction * distance + side * (bulge * wave) + up * (bulge * 0.4 * math.cos(distance * waves * 0.8 - clock * speed * 0.7)), up
		end
		local rolled = back - length
		local angle = rolled / coilRadius
		local radial = direction * math.cos(angle) + up * math.sin(angle)
		return hand + radial * (coilRadius + rolled * get(config, "CoilGrowth")), radial
	end
end

local function removeTelegraph(state)
	if state.Strip then
		state.Strip:Destroy()
		state.Strip = nil
	end
end

local function removeBandage(state)
	if state.Bandage then
		state.Bandage:Destroy()
		state.Bandage = nil
	end
	if state.Tip then
		state.Tip:Destroy()
		state.Tip = nil
	end
end

-- Builds the bandage and its tip the first time they're needed.
local function ensureBandage(attack)
	local config, state = attack.Config, attack.State
	if state.Bandage then
		return
	end
	local part = AttackAssets.Clone(config.AssetFolder, get(config, "StripAsset"))
	part.Parent = WorldFilter.PropsFolder()
	state.Bandage = BoneStrip.new(part)
	local tip = AttackAssets.Clone(config.AssetFolder, get(config, "TipAsset"))
	tip.Size *= get(config, "TipScale")
	tip.Parent = WorldFilter.PropsFolder()
	state.Tip = tip
end

-- The sounds and shake at the moments the bandage hits its marks.
local function cues(attack, clock: number, hand: Vector3, caught: boolean)
	local config, state = attack.Config, attack.State
	local near = Impact.DistanceTo(hand) < get(config, "ImpactRange")
	if not state.WindupCue then
		state.WindupCue = true
		if near then
			JuiceDirector.PlaySound(get(config, "WindupSound"), 0.05)
		end
	end
	if not state.CrackCue and clock >= attack.LandsAt then
		state.CrackCue = true
		if near then
			JuiceDirector.PlaySound(get(config, "CrackSound"), 0.05)
		end
	end
	if caught and not state.CatchCue then
		state.CatchCue = true
		if near then
			JuiceDirector.PlaySound(get(config, "CatchSound"), 0.05)
		end
		local root = caughtRoot(attack)
		if root and root.Parent == Players.LocalPlayer.Character then
			JuiceDirector.Shake(get(config, "CatchShake"))
		end
	end
end

-- The right arm by hand, without a ThrowAnimation: pulled back through the
-- wind-up, flung forward as the bandage leaves, yanked back to reel a
-- caught player in, then down again.
local function armPose(attack, clock: number, caught: boolean): number
	local config, state = attack.Config, attack.State
	local pulled, thrown, yanked = get(config, "PullbackForward"), get(config, "ThrowForward"), get(config, "YankForward")
	if clock < attack.LandsAt then
		local alpha = ease((clock - attack.StartAt) / math.max(attack.LandsAt - attack.StartAt, 0.01), Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		return pulled * alpha
	end
	local throwAlpha = ease((clock - attack.LandsAt) / get(config, "ThrowTime"), Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local forward = pulled + (thrown - pulled) * throwAlpha
	if caught and state.CatchClock then
		local yankAlpha = ease((clock - state.CatchClock) / get(config, "YankTime"), Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		forward += (yanked - thrown) * yankAlpha
	end
	return forward
end

function Lash.Update(_enemy, attack, update)
	if typeof(update) == "table" and typeof(update.Caught) == "number" then
		attack.State.CaughtUserId = update.Caught
	end
end

function Lash.Draw(enemy, attack, clock: number, now: number): (CFrame?, boolean)
	local config, plan, state = attack.Config, attack.Plan, attack.State
	local direction = Vector3.new(plan.DirX, 0, plan.DirZ)

	-- The line it will fly down, filling by the server's time until it does.
	if not state.Telegraphed then
		state.Telegraphed = true
		local start = Vector3.new(plan.StartX, enemy:GroundAt(plan.StartX, plan.StartZ), plan.StartZ)
		state.Strip = GroundStrip.new(config, start, direction, plan.Reach, config.HitWidth)
	end
	if state.Strip then
		if now >= attack.LandsAt + config.ExtendTime then
			removeTelegraph(state)
		else
			state.Strip:SetProgress((now - attack.StartAt) / math.max(attack.LandsAt - attack.StartAt, 0.01))
		end
	end

	local victim = caughtRoot(attack)
	local caught = victim ~= nil and clock >= attack.LandsAt
	if caught and victim and not state.CatchClock then
		state.CatchClock = math.min(reachedAt(attack, victim.Position), clock)
		state.SeenClock = clock
	end
	local hand = handPosition(enemy, config, plan)
	cues(attack, clock, hand, caught)
	local extent, wrap, ripple, done = shape(attack, clock, caught)
	if not done then
		ensureBandage(attack)
		-- The tip flies straight from the real hand to the line's end,
		-- AimHeight above the ground there, so it meets a player's body.
		local lineEnd = Vector3.new(plan.StartX, 0, plan.StartZ) + direction * plan.Reach
		lineEnd = Vector3.new(lineEnd.X, enemy:GroundAt(lineEnd.X, lineEnd.Z) + get(config, "AimHeight"), lineEnd.Z)
		local finish = hand:Lerp(lineEnd, extent / plan.Reach)
		if caught and victim then
			-- Onto the side of the caught player facing the hand, where the
			-- spiral starts, gliding there over CatchGlide from when this client
			-- learned of it, so a late word from the server doesn't snap it.
			local glide = math.clamp((clock - state.SeenClock) / get(config, "CatchGlide"), 0, 1)
			local toHand = ((hand - victim.Position) * FLAT)
			toHand = if toHand.Magnitude > 0.01 then toHand.Unit else -direction
			local radius = math.max(victim.Size.X, victim.Size.Z) / 2 + get(config, "WrapPadding")
			local entry = victim.Position + toHand * radius + UP * get(config, "WrapTop")
			finish = finish:Lerp(entry, glide)
		end
		state.Bandage:Place(pathFor(attack, state.Bandage.Length, hand, finish, wrap, ripple, if caught then victim else nil, clock))
		state.Tip.CFrame = state.Bandage:TipFrame() * get(config, "TipTurn")
	else
		removeBandage(state)
	end

	local glowing = WindupGlow.Update(enemy, attack, clock)
	if clock < attack.StartAt then
		return nil, false
	end
	local settled = done and clock >= attack.LandsAt + config.ExtendTime
	if state.Animated == nil then
		state.Animated = AttackAnimations.Available(enemy, config.ThrowAnimation)
	end
	if state.Animated then
		AttackAnimations.Play(enemy, state, config.ThrowAnimation, clock - attack.StartAt)
		if caught and config.ReelAnimation and not state.Reeling and AttackAnimations.Available(enemy, config.ReelAnimation) then
			state.Reeling = true
			AttackAnimations.Halt(enemy, state, config.ThrowAnimation, 0.05)
		end
		if state.Reeling then
			AttackAnimations.Play(enemy, state, config.ReelAnimation, clock - state.CatchClock)
		end
		return nil, settled and not glowing
	end
	if settled then
		Arms.Lower(state.Arms)
		return nil, not glowing
	end
	state.Arms = Arms.Pose(enemy.Model, state.Arms, armPose(attack, clock, caught), 0, 1, get(config, "ArmRig"))
	return nil, false
end

function Lash.Stop(enemy, attack)
	local state = attack.State
	removeTelegraph(state)
	removeBandage(state)
	AttackAnimations.StopAll(enemy, state)
	Arms.Lower(state.Arms)
	WindupGlow.Stop(enemy)
end

return Lash
