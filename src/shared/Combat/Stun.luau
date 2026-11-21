--[[
	Stun

	The local player's stun, on their own client: while it lasts the
	character can't walk, jump or attack. Every source goes through here (a
	throw or pull, LocalKnockback, including the server's throws that
	StunController passes on; a grab, GrabHold), and the Stun controllers
	show it: the bar that fills until the player can move again
	(StunController) and, for a throw, the character sitting dazed with stars
	round its head (StunPoseController, StunStarsController).

	Every stun lasts at least STUN.MIN_SECONDS, whatever its source asked for.
	A player locked in a cage (Shared.Combat.Trap) can't be stunned.

	Movement is held through MovementLock under the "Stun" key, so a stun and
	a cutscene overlapping can't free the character early. A later stun that
	ends later pushes the end out; one that ends sooner changes nothing.
	Dying or respawning clears it (Clear, from StunController).

	Options per stun:
	  Bar = false   no stun bar: something else shows how long it lasts (a
	                grab's escape bar, GrabHold). Whichever stun ends last
	                decides whether the bar shows.
	  Pose = true   the dazed sit (a throw). Once a stun running asked for it,
	                the pose holds until the stun ends.
]]

--!strict

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)

--//Modules
local Trap = require(script.Parent.Trap)

--//Packages
local MovementLock = require(ReplicatedStorage.Shared.Packages.MovementLock)
local Signal = require(ReplicatedStorage.Shared.Packages.Signal)

export type Options = { Bar: boolean?, Pose: boolean? }

local LOCK_KEY = "Stun"

local Stun = {}

-- Fires (startedAt, endsAt, barHidden, posed) in os.clock() time when a stun
-- starts or is pushed out, and (0, 0, false, false) when it ends.
Stun.Changed = Signal.new()

local startedAt = 0
local endsAt = 0
-- The stun that ends last asked for no bar.
local barHidden = false
-- Some stun running asked for the dazed pose.
local posed = false
-- Bumped whenever the end moves, so only the timer of the latest end ends it
-- (a timer can wake a hair before os.clock() reaches its goal).
local generation = 0

local function finish()
	if endsAt == 0 then
		return
	end
	startedAt, endsAt = 0, 0
	barHidden, posed = false, false
	generation += 1
	MovementLock.Unlock(LOCK_KEY)
	Stun.Changed:Fire(0, 0, false, false)
end

-- Stuns the local player for `seconds` from now (or until a stun already
-- running ends, if that's later).
function Stun.Apply(seconds: number, options: Options?)
	if seconds <= 0 or Trap.IsTrapped() then
		return
	end
	seconds = math.max(seconds, CombatConfig.STUN.MIN_SECONDS)
	local now = os.clock()
	local goal = now + seconds
	local wantsPose = options ~= nil and options.Pose == true
	if goal <= endsAt then
		-- Ends sooner than the one running, but may still sit the player down.
		if wantsPose and not posed then
			posed = true
			Stun.Changed:Fire(startedAt, endsAt, barHidden, posed)
		end
		return
	end
	-- Whichever stun ends last decides whether the bar shows; a bar coming
	-- back fills from now.
	local hidden = options ~= nil and options.Bar == false
	if endsAt <= now or hidden ~= barHidden then
		startedAt = now
	end
	barHidden = hidden
	posed = posed or wantsPose
	endsAt = goal
	generation += 1
	local mine = generation
	MovementLock.Lock(LOCK_KEY)
	Stun.Changed:Fire(startedAt, endsAt, barHidden, posed)
	task.delay(seconds, function()
		-- A later stun pushed the end out; its own delay ends it.
		if generation == mine then
			finish()
		end
	end)
end

function Stun.IsStunned(): boolean
	return endsAt ~= 0 and os.clock() < endsAt
end

-- (startedAt, endsAt) of the stun running, or (0, 0).
function Stun.Window(): (number, number)
	return startedAt, endsAt
end

-- Ends any stun at once (the character died or respawned, or a grab let go).
function Stun.Clear()
	finish()
end

return Stun
