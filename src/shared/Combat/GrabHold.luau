--[[
	GrabHold

	The local player held by an enemy (a Grab attack), on their own client.
	While held they can't walk, jump or attack (Shared.Combat.Stun, without
	its bar), and GrabEscapeController shows the "break free" prompt: each
	press fills a bar, and a full bar breaks the hold (Escape), which the
	attack that grabbed them sends to the server. The hold also ends when the
	attack lets go on its own (its time ran out, the enemy died or froze):
	End.

	Only one hold at a time; a second grab while held is ignored.
]]

--!strict

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Packages
local Signal = require(ReplicatedStorage.Shared.Packages.Signal)

--//Modules
local Stun = require(script.Parent.Stun)

local GrabHold = {}

-- (holdEndsAt: os.clock() it lets go on its own, presses: how many fill the
-- bar). A hold started.
GrabHold.Started = Signal.new()
-- (escaped: whether the player broke free). The hold is over.
GrabHold.Ended = Signal.new()

-- StunEndsAt: when the stun the hold set ends (Stun.Window), so a longer
-- stun that came on top of it (a pounce) isn't cut short as it ends.
type Hold = { Key: any, OnEscape: () -> (), StunEndsAt: number? }

local current: Hold? = nil

local function finish(escaped: boolean)
	local hold = current
	current = nil
	local _, endsAt = Stun.Window()
	if hold and hold.StunEndsAt and endsAt == hold.StunEndsAt then
		Stun.Clear()
	end
	GrabHold.Ended:Fire(escaped)
end

-- Holds the local player for at most `seconds`, until `presses` presses
-- break it. `key` names the attack holding them (End takes the same);
-- `onEscape` runs when they break free (tell the server).
function GrabHold.Begin(key: any, seconds: number, presses: number, onEscape: () -> ())
	if current then
		return
	end
	local _, before = Stun.Window()
	Stun.Apply(seconds, { Bar = false })
	local _, endsAt = Stun.Window()
	-- A longer stun already running (a throw) isn't the hold's to end.
	current = { Key = key, OnEscape = onEscape, StunEndsAt = if endsAt ~= before then endsAt else nil }
	GrabHold.Started:Fire(os.clock() + seconds, presses)
end

-- The prompt's bar is full: the player broke free.
function GrabHold.Escape()
	local hold = current
	if not hold then
		return
	end
	finish(true)
	hold.OnEscape()
end

-- The attack `key` let go on its own (or is gone).
function GrabHold.End(key: any)
	if current and current.Key == key then
		finish(false)
	end
end

-- Whatever holds the player lets go (they died or respawned).
function GrabHold.Clear()
	if current then
		finish(false)
	end
end

function GrabHold.IsHeld(): boolean
	return current ~= nil
end

return GrabHold
