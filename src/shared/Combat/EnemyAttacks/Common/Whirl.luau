--[[
	Whirl

	How an enemy spins on the spot with its arms held out (Spin, StrawBurst):
	from the attack's start it lifts its arms ArmRaise degrees out to its
	sides over ArmRaiseTime (Common/Arms) and twists WindBack degrees back.
	From `spinFrom` it whips round at TurnsPerSecond until `spinTo`, then
	slows to a stop and drops its arms over SettleTime. The turn is rounded
	to whole turns, so it ends facing the way it started. All look values,
	read from the attack (EnemyAttacksConfig.Get).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local Arms = require(script.Parent.Arms)

local get = EnemyAttacksConfig.Get

local Whirl = {}

-- Checks a kind's whirl values at load; `windup` is the seconds from the
-- start to `spinFrom`.
function Whirl.Validate(config, where: string, windup: number)
	local raiseTime = get(config, "ArmRaiseTime")
	if raiseTime <= 0 or raiseTime > windup then
		error(`{where}: its ArmRaiseTime must be above 0 and no longer than its wind-up before it spins`)
	end
	if get(config, "SettleTime") <= 0 or get(config, "TurnsPerSecond") <= 0 then
		error(`{where}: its SettleTime and TurnsPerSecond must be above 0`)
	end
end

-- Seconds of turning at full speed's worth: the spin, plus half the slowdown.
local function turnTime(config, window: number): number
	return window + get(config, "SettleTime") / 2
end

-- How far through its whole turn it is (0 to 1), `elapsed` seconds after
-- `spinFrom`: at full speed through the spin, then slowing evenly to a stop
-- over SettleTime.
local function turnProgress(config, window: number, elapsed: number): number
	local settle = get(config, "SettleTime")
	local speed = 1 / turnTime(config, window)
	if elapsed <= window then
		return speed * elapsed
	end
	local slowing = math.min(elapsed - window, settle)
	return speed * (window + slowing - slowing * slowing / (2 * settle))
end

-- The pose for `clock` (applied in the model's own space) and whether it's
-- done. `state` is the attack's State, where the arms are kept.
function Whirl.Draw(enemy, state, config, clock: number, startAt: number, spinFrom: number, spinTo: number): (CFrame?, boolean)
	if clock < startAt then
		return nil, false
	end
	local raise = get(config, "ArmRaise")
	local windBack = math.rad(get(config, "WindBack"))
	if clock < spinFrom then
		-- The pause: arms pop up early, the body twists back the whole way.
		local alpha = (clock - startAt) / math.max(spinFrom - startAt, 0.01)
		local lift = math.clamp((clock - startAt) / get(config, "ArmRaiseTime"), 0, 1)
		local popped = TweenService:GetValue(lift, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		state.Arms = Arms.Raise(enemy.Model, state.Arms, raise * popped, popped)
		return CFrame.Angles(0, windBack * (1 - (1 - alpha) ^ 2), 0), false
	end

	local window = spinTo - spinFrom
	local settle = get(config, "SettleTime")
	local elapsed = clock - spinFrom
	if elapsed >= window + settle then
		Arms.Lower(state.Arms)
		return nil, true
	end
	-- From twisted back, round a whole number of turns to where it started;
	-- the arms come down as it slows.
	local lowering = math.clamp((elapsed - window) / settle, 0, 1)
	local held = 1 - lowering * lowering * (3 - 2 * lowering)
	state.Arms = Arms.Raise(enemy.Model, state.Arms, raise * held, held)
	local turns = math.max(1, math.round(get(config, "TurnsPerSecond") * turnTime(config, window)))
	local swept = (windBack + turns * 2 * math.pi) * turnProgress(config, window, elapsed)
	return CFrame.Angles(0, windBack - swept, 0), false
end

function Whirl.Stop(state)
	Arms.Lower(state.Arms)
end

return Whirl
