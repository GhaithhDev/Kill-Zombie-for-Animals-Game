--[[
	CombatCutscene

	A short cutscene in the middle of a fight, on this client (a boss's phase:
	the camera turning to watch the Molten Colossus's volcano rise). While one
	runs, the camera follows the shot its owner sets each frame
	(ScriptedCamera, so JuiceDirector's shake lands on top), the character
	can't move (MovementLock) and the weapon doesn't fire (WeaponController
	checks IsActive), so nobody's shooting blind. Each owner begins and ends
	under its own key.
]]

--!strict

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Packages
local MovementLock = require(ReplicatedStorage.Shared.Packages.MovementLock)
local ScriptedCamera = require(ReplicatedStorage.Shared.Packages.ScriptedCamera)

local CombatCutscene = {}

local shots: { [string]: CFrame } = {}

-- Takes the camera and holds the character under `key`. Returns where the
-- camera was, for the shot to ease away from and back to, or nil (and does
-- nothing) while another cutscene has the camera (a weapon reveal).
function CombatCutscene.Begin(key: string): CFrame?
	if ScriptedCamera.IsHeld() then
		return nil
	end
	local from = Workspace.CurrentCamera.CFrame
	shots[key] = from
	MovementLock.Lock(key)
	ScriptedCamera.Bind(key, function()
		return shots[key]
	end)
	return from
end

-- Where `key`'s camera is this frame.
function CombatCutscene.SetCamera(key: string, cframe: CFrame)
	if shots[key] then
		shots[key] = cframe
	end
end

-- Gives the camera, movement and weapon back.
function CombatCutscene.End(key: string)
	if not shots[key] then
		return
	end
	shots[key] = nil
	ScriptedCamera.Unbind(key)
	MovementLock.Unlock(key)
end

function CombatCutscene.IsRunning(key: string): boolean
	return shots[key] ~= nil
end

-- Whether any is running (the weapon holds its fire).
function CombatCutscene.IsActive(): boolean
	return next(shots) ~= nil
end

return CombatCutscene
