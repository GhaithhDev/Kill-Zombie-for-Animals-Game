--[[
	Spin

	The enemy stops when a member comes within TriggerRange of it (well
	inside the circle, so standing still is never a dodge) and pauses
	through its Windup. Then it spins with both arms held out stiff
	(Common/Arms), chasing that member at FollowSpeed, and every tick hits
	everyone within Radius of it. A red circle on the ground
	(Common/GroundCircle) shows the reach: its inner disc fills up through
	the pause, and it travels with the enemy until the last tick, so players
	can run out of it and keep away.

	Its hazard (Shared.Combat.Hazards) is a circle of Radius that follows the
	enemy, dangerous through its ticks (Ticks every TickInterval, from Windup):
	each client places it where it draws the enemy, and the server where the
	enemy was that long ago. A player it hits isn't hit again for RehitDelay
	seconds, so one who's thrown out isn't hit again on the way. Knockback
	lands only on a player's first hit of the spin.

	Through the pause it glows (Common/WindupGlow), lifts its arms and twists
	back, then whips round through its ticks and slows to a stop
	(Common/Whirl, shared with StrawBurst). Each
	tick whooshes a little higher, sheds straw from its arms and shakes the
	camera of anyone close. Its look is in EnemyAttacksConfig.Kinds.Spin.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EnemiesConfig = require(ReplicatedStorage.Shared.Configs.EnemiesConfig)
local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local Effects = require(script.Parent.Parent.Juice.Effects)
local EnemyBrain = require(script.Parent.Parent.EnemyBrain)
local GroundCircle = require(script.Parent.Common.GroundCircle)
local Impact = require(script.Parent.Common.Impact)
local JuiceDirector = require(script.Parent.Parent.Juice.JuiceDirector)
local Whirl = require(script.Parent.Common.Whirl)
local WindupGlow = require(script.Parent.Common.WindupGlow)

local FLAT = Vector3.new(1, 0, 1)
local ARM_NAMES = { "Left Arm", "Right Arm" }
-- Studs it moves before the circle finds the ground under it again.
local REGROUND_DISTANCE = 1

local get = EnemyAttacksConfig.Get

local Spin = {}

------------------------------------------------------------------------
-- Server
------------------------------------------------------------------------

function Spin.Validate(config, where: string)
	for _, field in { "Radius", "TriggerRange", "FollowSpeed", "RehitDelay" } do
		if typeof(config[field]) ~= "number" or config[field] < 0 then
			error(`{where}: a Spin attack needs a {field}, at least 0`)
		end
	end
	if config.Radius <= 0 or config.TriggerRange <= 0 or config.TriggerRange > config.Radius then
		error(`{where}: its Radius must be above 0, and its TriggerRange above 0 and no more than its Radius`)
	end
	Whirl.Validate(config, where, config.Windup)
	if (config.Recovery or 0) < EnemiesConfig.HitWindow(config) + get(config, "SettleTime") then
		error(`{where}: its Recovery must cover its ticks plus its SettleTime, or it walks off still spinning`)
	end
end

function Spin.Plan(enemy, config, context)
	for _, target in context.Targets do
		if ((target.Root.Position - enemy.Position) * FLAT).Magnitude <= config.TriggerRange then
			-- Its facing is kept so the spin turns about a still body, and the
			-- member who set it off is the one it chases.
			return {
				X = enemy.Position.X,
				Z = enemy.Position.Z,
				DirX = enemy.Facing.X,
				DirZ = enemy.Facing.Z,
				Target = target.Player,
			}
		end
	end
	return nil
end

-- The member it chases: the one who set it off while they're still a
-- target, else the nearest.
local function chased(enemy, attack, context)
	local nearest, nearestDistance = nil, math.huge
	for _, target in context.Targets do
		if target.Player == attack.Plan.Target then
			return target
		end
		local distance = ((target.Root.Position - enemy.Position) * FLAT).Magnitude
		if distance < nearestDistance then
			nearest, nearestDistance = target, distance
		end
	end
	return nearest
end

-- Keeps it facing the way it started for the whole attack (EnemyBrain would
-- turn it to the nearest player, and the spin would lurch with them). It
-- stands on its spot through the pause, chases from the first hit to the
-- last, and after that hits can shove it again.
function Spin.Step(enemy, attack, now: number, context)
	local plan = attack.Plan
	enemy.Facing = Vector3.new(plan.DirX, 0, plan.DirZ)
	local dt = now - (attack.SpinStepAt or now)
	attack.SpinStepAt = now
	if attack.TicksLeft == 0 then
		return
	end
	if now < attack.LandsAt then
		enemy.Position = Vector3.new(plan.X, enemy.Position.Y, plan.Z)
		return
	end

	local target = chased(enemy, attack, context)
	local toward = if target then (target.Root.Position - enemy.Position) * FLAT else Vector3.zero
	local distance = toward.Magnitude
	if distance > 0.01 then
		local step = math.min(attack.Config.FollowSpeed * dt, distance)
		enemy.Position = EnemyBrain.ClampToBounds(enemy.Position + toward.Unit * step, context.Bounds)
	end
end

------------------------------------------------------------------------
-- Both
------------------------------------------------------------------------

function Spin.Hazards(attack, follow)
	local config = attack.Config
	return {
		{
			Shape = "Circle",
			Center = follow,
			Radius = config.Radius,
			From = attack.LandsAt,
			To = attack.LandsAt + EnemiesConfig.HitWindow(config),
			Damage = config.Damage,
			Rehit = config.RehitDelay,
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

-- One hit of the spin, as the local player hears and sees it: a whoosh that
-- climbs with each tick, straw off both arms, and a shake that fades to
-- nothing at ImpactRange.
local function swish(enemy, config, tick: number)
	for _, name in ARM_NAMES do
		local arm = enemy.Model:FindFirstChild(name)
		if arm and arm:IsA("BasePart") then
			Effects.Burst(arm.Position, get(config, "StrawColor"), get(config, "StrawParticles"))
		end
	end
	local range = get(config, "ImpactRange")
	local distance = Impact.DistanceTo(enemy.Root.Position)
	if distance < range then
		local pitch = math.min(1 + get(config, "SpinPitchStep") * (tick - 1), get(config, "SpinPitchMax"))
		JuiceDirector.PlaySound(get(config, "SpinSound"), 0.05, pitch)
		JuiceDirector.Shake(get(config, "SpinShake") * (1 - distance / range))
	end
end

-- Where the circle goes: under the enemy as it was last drawn, so it travels
-- with the chase. The ground's height is found again only once it has moved
-- REGROUND_DISTANCE, not with a raycast every frame.
local function groundUnder(enemy, plan, state): Vector3
	local at = enemy.RenderPosition or Vector3.new(plan.X, 0, plan.Z)
	local last = state.GroundAt
	if not last or ((at - last) * FLAT).Magnitude >= REGROUND_DISTANCE then
		last = Vector3.new(at.X, enemy:GroundAt(at.X, at.Z), at.Z)
		state.GroundAt = last
	end
	return Vector3.new(at.X, last.Y, at.Z)
end

function Spin.Draw(enemy, attack, clock: number, now: number): (CFrame?, boolean)
	local config, plan, state = attack.Config, attack.Plan, attack.State
	local window = EnemiesConfig.HitWindow(config)

	-- The fill goes by the server's time: it's full the moment the first hit
	-- lands, and the circle stays until the last.
	if not state.Telegraphed then
		state.Telegraphed = true
		local ground = Vector3.new(plan.X, enemy:GroundAt(plan.X, plan.Z), plan.Z)
		state.Circle = GroundCircle.new(config, ground, config.Radius)
		if Impact.DistanceTo(ground) < get(config, "ImpactRange") then
			JuiceDirector.PlaySound(get(config, "WindupSound"), 0.05)
		end
	end
	if state.Circle then
		if now >= attack.LandsAt + window then
			removeTelegraph(state)
		else
			state.Circle:MoveTo(groundUnder(enemy, plan, state))
			state.Circle:SetProgress((now - attack.StartAt) / math.max(attack.LandsAt - attack.StartAt, 0.01))
		end
	end

	-- Each tick, on the clock the body is drawn at, so the whoosh and straw
	-- come as the arms whip round rather than a moment before.
	if clock >= attack.LandsAt then
		local interval = config.TickInterval or math.huge
		local due = math.min(math.floor((clock - attack.LandsAt) / interval) + 1, config.Ticks or 1)
		for tick = (state.Swished or 0) + 1, due do
			swish(enemy, config, tick)
		end
		state.Swished = due
	end

	local glowing = WindupGlow.Update(enemy, attack, clock)
	local offset, finished = Whirl.Draw(enemy, state, config, clock, attack.StartAt, attack.LandsAt, attack.LandsAt + window)
	return offset, finished and not glowing
end

function Spin.Stop(enemy, attack)
	removeTelegraph(attack.State)
	Whirl.Stop(attack.State)
	WindupGlow.Stop(enemy)
end

return Spin
