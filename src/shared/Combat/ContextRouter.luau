--[[
	ContextRouter

	Client-side: holds the combat context the local player is fighting in and
	passes every attack to it. Weapons and fire modes only ever talk to this,
	never to a context directly.

	The default context (the party's encounters) is always there; a context set
	with Set (the world boss) takes over while it's set, and clearing it hands
	attacks back to the default.

	Fire modes (Combat/FireModes) decide what an attack touched; contexts own
	the targets and what a hit does. A context implements:
	  GetTargets() -> { target }      what auto-attack may pick from
	  GetHittable() -> { Instance }   what a fire mode's overlaps and casts
	                                  include (target parts need CanQuery)
	  TargetOf(part) -> target?       the living, hittable target a part is of
	  ApplyHits(intent, contacts) -> { hit }
	    contacts are { Target, Position }, where Position is the point it was
	    struck; a target may be listed more than once (a shotgun's pellets).
	    A blast's contacts (FireModes/Explosive) also carry Scale (its share
	    of the damage) and Blast (the point it burst at, which goes to the
	    server). Each call for the same intent.Seq adds to that attack (a gun's
	    projectiles land over several frames). Returns one hit per target:
	    { Target, Damage, Count, Position, Contact, Blast?, Killed, Confirmed }.

	A hit with Confirmed = false is only the client's prediction; the context
	calls hit.OnConfirmed() (set by whoever received the hit) once the server
	agrees, and never calls it if the server doesn't.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Signal = require(ReplicatedStorage.Shared.Packages.Signal)

local ContextRouter = {}

local default = nil
local override = nil

ContextRouter.Changed = Signal.new()

local function current()
	return override or default
end

local function update(previous)
	local now = current()
	if now ~= previous then
		ContextRouter.Changed:Fire(now)
	end
end

function ContextRouter.SetDefault(context)
	local previous = current()
	default = context
	update(previous)
end

-- Takes over from the default until cleared with Set(nil).
function ContextRouter.Set(context)
	local previous = current()
	override = context
	update(previous)
end

-- The override, if one is set (not the default).
function ContextRouter.Get()
	return override
end

function ContextRouter.GetTargets(): { any }
	local context = current()
	return if context then context:GetTargets() else {}
end

-- With no context a swing still plays; it just can't hit anything.
function ContextRouter.GetHittable(): { Instance }
	local context = current()
	return if context then context:GetHittable() else {}
end

function ContextRouter.TargetOf(part: BasePart): any?
	local context = current()
	return if context then context:TargetOf(part) else nil
end

function ContextRouter.ApplyHits(intent, contacts: { any }): { any }
	local context = current()
	if not context or #contacts == 0 then
		return {}
	end
	return context:ApplyHits(intent, contacts)
end

return ContextRouter
