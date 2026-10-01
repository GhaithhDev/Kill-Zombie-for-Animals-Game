--[[
	ContextRouter

	Client-side: holds the combat context the local player is fighting in and
	passes every attack to it. Weapons only ever talk to this, never to a
	context directly.

	The default context (the party's encounters) is always there; a context set
	with Set (the world boss) takes over while it's set, and clearing it hands
	attacks back to the default.

	A context implements:
	  GetTargets() -> { target }        what auto-attack may pick from
	  ResolveAttack(intent, query) -> { hit }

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
function ContextRouter.ResolveAttack(intent, query): { any }
	local context = current()
	return if context then context:ResolveAttack(intent, query) else {}
end

return ContextRouter
