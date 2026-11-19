--!strict
--[[
	Homing

	The flight that makes a reward feel collected: something bursts out, hangs
	for a moment, then homes in on the player faster and faster, bending toward
	them as they move, until it's close enough to pick up. KillOrbs flies its
	orbs on it and the cage reveal flies the won animal on it, so both feel the
	same.

	Each flyer is a position and a velocity stepped on Heartbeat, scaled by
	JuiceDirector.TimeScale (slow motion slows it). What it looks like is up to
	the caller: `Move` places it every frame, `Arrive` runs when it reaches the
	target, `GiveUp` when the target is gone or MaxLifetime runs out.
]]

local RunService = game:GetService("RunService")

local JuiceDirector = require(script.Parent.JuiceDirector)

-- The flight's feel. Every field is a tunable from a config (see
-- EncounterConfig.JUICE.ORBS for the meaning of each).
export type Settings = {
	DRAG: number,
	GRAVITY: number,
	HOME_SPEED: number,
	HOME_ACCELERATION: number,
	TURN: number,
	PICKUP_RADIUS: number,
	MAX_LIFETIME: number,
}

export type Flight = {
	Settings: Settings,
	-- Seconds of burst before it starts homing.
	HangTime: number,
	Position: Vector3,
	Velocity: Vector3,
	-- Where it's flying to, read every frame; nil once there's nowhere to go.
	Target: () -> Vector3?,
	-- Places the flyer. `homing` is false through the burst; `progress` runs
	-- from 0 as homing starts to 1 at pickup, by distance covered.
	Move: (position: Vector3, homing: boolean, progress: number) -> (),
	Arrive: ((position: Vector3) -> ())?,
	GiveUp: (() -> ())?,
	-- Called once as homing starts (a trail turning on).
	StartHoming: (() -> ())?,
}

type Running = Flight & {
	Age: number,
	Homing: number,
	StartDistance: number?,
	Done: boolean,
}

local Homing = {}

local running: { Running } = {}
local connection: RBXScriptConnection? = nil

-- Moves one flyer. Returns false once it's done (arrived, or gave up).
local function stepFlight(flight: Running, dt: number): boolean
	local settings = flight.Settings
	flight.Age += dt
	if flight.Age > settings.MAX_LIFETIME then
		if flight.GiveUp then
			flight.GiveUp()
		end
		return false
	end

	local homing = flight.Age >= flight.HangTime
	local progress = 0
	if not homing then
		-- The burst: flung out, slowing, sagging a little.
		flight.Velocity *= math.exp(-settings.DRAG * dt)
		flight.Velocity -= Vector3.yAxis * settings.GRAVITY * dt
	else
		local target = flight.Target()
		if not target then
			if flight.GiveUp then
				flight.GiveUp()
			end
			return false
		end
		if not flight.StartDistance then
			flight.StartDistance = (target - flight.Position).Magnitude
			if flight.StartHoming then
				flight.StartHoming()
			end
		end
		flight.Homing += dt
		local toTarget = target - flight.Position
		local speed = settings.HOME_SPEED + settings.HOME_ACCELERATION * flight.Homing
		if toTarget.Magnitude <= math.max(settings.PICKUP_RADIUS, speed * dt) then
			flight.Move(target, true, 1)
			if flight.Arrive then
				flight.Arrive(target)
			end
			return false
		end
		flight.Velocity = flight.Velocity:Lerp(toTarget.Unit * speed, math.min(1, settings.TURN * dt))
		local startDistance = math.max(flight.StartDistance :: number, 0.01)
		progress = math.clamp(1 - toTarget.Magnitude / startDistance, 0, 1)
	end
	flight.Position += flight.Velocity * dt
	flight.Move(flight.Position, homing, progress)
	return true
end

local function step(dt: number)
	local scaled = dt * JuiceDirector.TimeScale()
	for index = #running, 1, -1 do
		local flight = running[index]
		local ok, keep = true, false
		-- A cancelled flight runs no more callbacks.
		if not flight.Done then
			ok, keep = pcall(stepFlight, flight, scaled)
		end
		if not ok then
			warn(`Homing: a flight's callback failed: {keep}`)
			-- Its owner may be waiting on it to end.
			if flight.GiveUp then
				pcall(flight.GiveUp)
			end
		end
		if flight.Done or not (ok and keep) then
			flight.Done = true
			running[index] = running[#running]
			running[#running] = nil
		end
	end
	if #running == 0 and connection then
		connection:Disconnect()
		connection = nil
	end
end

-- Starts a flight. Returns a function that ends it early (no callbacks run).
function Homing.Launch(flight: Flight): () -> ()
	local run = flight :: Running
	run.Age = 0
	run.Homing = 0
	run.Done = false
	table.insert(running, run)
	if not connection then
		connection = RunService.Heartbeat:Connect(step)
	end
	return function()
		run.Done = true
	end
end

return Homing
