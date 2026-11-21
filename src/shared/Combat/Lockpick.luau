--[[
	Lockpick

	The rules of the lockpicking minigame, the same on the server
	(LockpickService, which decides) and the picker's client
	(LockpickController, which shows the result at once and takes the
	server's word when it comes).

	A session is a run of rounds. In each, the arrow starts at StartAngle at
	server time Start and turns at Speed degrees a second (Direction +1 or
	-1); a zone sits ZoneCenter degrees round the ring. A press at time t
	stops the arrow at AngleAt(t) and is judged against the zone. The next
	round starts where the arrow stopped, ResultPause later, with a new zone
	picked from the session's seed, so both sides lay out the same rounds
	without sending them. Angles are degrees, clockwise from the top.
	Settings: LockpickConfig.
]]

--!strict

local Lockpick = {}

export type Outcome = "Perfect" | "Good" | "Miss"

export type Round = {
	Index: number,
	Start: number,
	StartAngle: number,
	Direction: number,
	Speed: number,
	ZoneCenter: number,
}

-- How far apart two angles are round the ring (0 to 180).
local function gap(a: number, b: number): number
	local d = (a - b) % 360
	return math.min(d, 360 - d)
end

-- Round `index`, starting at `start` from `startAngle`, at `progress`.
function Lockpick.Round(settings, seed: number, index: number, start: number, startAngle: number, progress: number): Round
	local random = Random.new(seed + index * 7919)
	local direction = if index % 2 == 1 then 1 else -1
	local ahead = random:NextNumber(settings.MinAhead, settings.MaxAhead)
	return {
		Index = index,
		Start = start,
		StartAngle = startAngle % 360,
		Direction = direction,
		Speed = settings.Speed + settings.SpeedPerProgress * math.clamp(progress, 0, 1),
		ZoneCenter = (startAngle + direction * ahead) % 360,
	}
end

-- The first round of a session that began at `startedAt`.
function Lockpick.First(settings, seed: number, startedAt: number, progress: number): Round
	return Lockpick.Round(settings, seed, 1, startedAt, 0, progress)
end

-- Where the arrow points at server time `t` (it waits at StartAngle until
-- the round starts).
function Lockpick.AngleAt(round: Round, t: number): number
	local elapsed = math.max(t - round.Start, 0)
	return (round.StartAngle + round.Direction * round.Speed * elapsed) % 360
end

function Lockpick.Judge(settings, round: Round, t: number): Outcome
	local off = gap(Lockpick.AngleAt(round, t), round.ZoneCenter)
	if off <= settings.PerfectWidth / 2 then
		return "Perfect"
	elseif off <= settings.GoodWidth / 2 then
		return "Good"
	end
	return "Miss"
end

-- Progress after `outcome`, from 0 to 1.
function Lockpick.Apply(settings, progress: number, outcome: Outcome): number
	if outcome == "Perfect" then
		return math.min(progress + settings.PerfectGain, 1)
	elseif outcome == "Good" then
		return math.min(progress + settings.GoodGain, 1)
	end
	return math.max(progress - settings.MissLoss, 0)
end

-- The round after a press at `pressedAt` that left the lock at `progress`:
-- from where the arrow stopped, ResultPause after `heardAt` (when the
-- server heard the press; the press itself on the client's guess).
function Lockpick.Next(settings, seed: number, round: Round, pressedAt: number, progress: number, heardAt: number?): Round
	local start = math.max(heardAt or pressedAt, pressedAt) + settings.ResultPause
	return Lockpick.Round(settings, seed, round.Index + 1, start, Lockpick.AngleAt(round, pressedAt), progress)
end

return Lockpick
