--[[
	ContextRouter

	Client-side: holds the one combat context the local player is fighting in
	(a solo encounter or the world boss) and passes every attack to it.
	Weapons only ever talk to this, never to a context directly.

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

local active = nil

ContextRouter.Changed = Signal.new()

function ContextRouter.Set(context)
	if active == context then
		return
	end
	active = context
	ContextRouter.Changed:Fire(context)
end

function ContextRouter.Get()
	return active
end

function ContextRouter.GetTargets(): { any }
	return if active then active:GetTargets() else {}
end

-- With no active context a swing still plays; it just can't hit anything.
function ContextRouter.ResolveAttack(intent, query): { any }
	return if active then active:ResolveAttack(intent, query) else {}
end

return ContextRouter
