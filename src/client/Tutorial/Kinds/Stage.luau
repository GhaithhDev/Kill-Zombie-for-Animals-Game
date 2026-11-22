--!strict
--[[
	Tutorial kind: Stage (client)

	Fighting in the step's Stage: no arrow, just the InAreaHints line (how to
	attack, how to dodge; a keyboard player with auto-shoot on gets its
	AutoShoot line). Fighting in another stage: no arrow, the step's Hints.
	Anywhere else: the arrow leads to the entrance of the first stage
	of the step's biome, up to its Stage, that this run hasn't cleared yet, so
	the Boss step walks the player through Green Fields I and II on the way.
	With PointAt "Center" it points at that stage's middle instead (the first
	step, whose player spawns right outside it).
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local TutorialConfig = require(ReplicatedStorage.Shared.Configs.TutorialConfig)

--//Controllers
local AutoShoot = require(script.Parent.Parent.Parent.Combat.AutoShoot)

local Kind = require(script.Parent.Kind)
local TutorialWorld = require(script.Parent.Parent.TutorialWorld)

local Stage = {}

function Stage.Guide(step: TutorialConfig.Step, device: string): Kind.Guide
	local fighting = TutorialWorld.FightingIn()
	if fighting == step.Stage then
		local hints = step.InAreaHints
		local autoLine = if hints and device == "Keyboard" and AutoShoot.IsOn() then hints.AutoShoot else nil
		return { Hint = autoLine or TutorialConfig.HintFor(hints, device) }
	elseif fighting then
		return { Hint = TutorialConfig.HintFor(step.Hints, device) }
	end
	local stage = TutorialWorld.NextStage(step.Stage :: string)
	return {
		Hint = TutorialConfig.HintFor(step.Hints, device),
		Target = if step.PointAt == "Center" then TutorialWorld.Center(stage) else TutorialWorld.Entrance(stage),
		Label = step.Label,
	}
end

return Stage
