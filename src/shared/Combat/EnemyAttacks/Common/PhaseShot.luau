--[[
	PhaseShot

	The camera for a boss's phase moment (the volcano rising, the Sunken
	Captain looking up in rage), for a player standing in the area it's
	fighting in (CombatCutscene: the camera, their movement and their weapon
	held). Its kind gives the shot it wants each frame; this eases from where
	the camera was into it from the attack's start, and back out so it's home
	by `endsAt` less the drawing delay (the next attack's word arrives about
	then). Skipped while another cutscene has the camera, and for players
	not standing in that fight's area (Common/InArea).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EncounterConfig = require(ReplicatedStorage.Shared.Configs.EncounterConfig)

local CombatCutscene = require(ReplicatedStorage.Shared.Combat.CombatCutscene)
local ease = require(script.Parent.Ease)
local InArea = require(script.Parent.InArea)

-- Each attack films under its own CombatCutscene key, so one ending never
-- ends another's.
local KEY_PREFIX = "PhaseShot"

local PhaseShot = {}

-- One frame of the shot, by the render clock. `shot(clock, from)` gives the
-- camera's CFrame for the moment (`from` is where it was before); it eases
-- in over `easeTime` from the attack's start and back out before `endsAt`.
-- Keeps its own state on attack.State.
function PhaseShot.Update(enemy, attack, clock: number, endsAt: number, easeTime: number, shot: (number, CFrame) -> CFrame)
	local state = attack.State
	local shotEnds = endsAt - EncounterConfig.INTERPOLATION_DELAY
	if state.Filmed == nil then
		state.Filmed = false
		if InArea.LocalPlayerIn(enemy) and clock < shotEnds then
			state.ShotKey = `{KEY_PREFIX}{enemy.Id}@{attack.StartAt}`
			state.ShotFrom = CombatCutscene.Begin(state.ShotKey)
			state.Filmed = state.ShotFrom ~= nil
		end
	end
	if not state.Filmed or not CombatCutscene.IsRunning(state.ShotKey) then
		return
	end
	if clock >= shotEnds then
		PhaseShot.Stop(attack)
		return
	end
	local from = state.ShotFrom :: CFrame
	local into = ease((clock - attack.StartAt) / easeTime, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	local back = ease((clock - (shotEnds - easeTime)) / easeTime, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	CombatCutscene.SetCamera(state.ShotKey, from:Lerp(shot(clock, from), into):Lerp(from, back))
end

-- Gives the camera back if this attack has it (it ended or was called off).
-- Once: a Background attack calls this every frame.
function PhaseShot.Stop(attack)
	local state = attack.State
	if state.Filmed then
		state.Filmed = false
		CombatCutscene.End(state.ShotKey)
	end
end

return PhaseShot
