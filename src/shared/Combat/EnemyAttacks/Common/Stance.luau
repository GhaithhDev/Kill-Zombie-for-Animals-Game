--[[
	Stance

	How far through a raise-then-strike pose an enemy is, for kinds that act
	an attack out by hand when they have no animation for it (Eruption's
	slam, DropRain's summon): arms come up, maybe strike down at the hit,
	hold, then settle back. A kind turns the three weights into its own
	angles, e.g. forward = (raised * up + (struck - raised) * down) * (1 - settle).

	  up      0 to 1 over RaiseTime from the attack's start (Back Out, so it
	          overshoots a little).
	  down    0 to 1 over SlamTime, ending at the hit (Quad In, a strike
	          that speeds up). 0 throughout with no SlamTime.
	  settle  0 to 1 over SettleTime from `holdUntil` (Sine InOut).

	Slam is the whole raise-then-slam pose most bosses use (Eruption, Spokes,
	Volcano, Temple), from the attack's RaisedForward, SlamForward,
	RearLean, SlamLean, SlamDrop and ArmRig.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local Arms = require(script.Parent.Arms)
local ease = require(script.Parent.Ease)
local Lean = require(script.Parent.Lean)

local get = EnemyAttacksConfig.Get

local Stance = {}

-- The three weights at `clock`. `raiseTime`, `slamTime` and `settleTime`
-- are seconds; `holdUntil` is when it starts settling (render clock).
function Stance.Weights(attack, clock: number, raiseTime: number, slamTime: number, holdUntil: number, settleTime: number): (number, number, number)
	local up = ease((clock - attack.StartAt) / math.max(raiseTime, 0.01), Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	local down = 0
	if slamTime > 0 then
		down = ease((clock - (attack.LandsAt - slamTime)) / slamTime, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	end
	local settle = ease((clock - holdUntil) / math.max(settleTime, 0.01), Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	return up, down, settle
end

-- The raise-then-slam pose at `clock`: fists up and reared back through
-- the wind-up, slammed down at Windup (dropping SlamDrop studs, plus
-- `extraDrop`), held until `holdUntil`, then back over SettleTime. Poses the
-- arms (kept on attack.State.Arms; Arms.Lower them when done) and returns
-- the body's offset.
function Stance.Slam(enemy, attack, clock: number, holdUntil: number, extraDrop: number?): CFrame
	local config, state = attack.Config, attack.State
	local up, down, settle = Stance.Weights(attack, clock, get(config, "RaiseTime"), get(config, "SlamTime"), holdUntil, get(config, "SettleTime"))
	local raised, slammed = get(config, "RaisedForward"), get(config, "SlamForward")
	local forward = (raised * up + (slammed - raised) * down) * (1 - settle)
	local rear = get(config, "RearLean")
	local lean = (-rear * up + (rear + get(config, "SlamLean")) * down) * (1 - settle)
	local drop = get(config, "SlamDrop") * down * (1 - settle) + (extraDrop or 0)
	state.Arms = Arms.Pose(enemy.Model, state.Arms, forward, 0, 1, get(config, "ArmRig"))
	return Lean.Pose(enemy, 0, lean) * CFrame.new(0, -drop, 0)
end

return Stance
