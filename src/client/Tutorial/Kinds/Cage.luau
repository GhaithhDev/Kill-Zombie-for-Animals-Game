--!strict
--[[
	Tutorial kind: Cage (client)

	Points at the nearest cage that can be opened now (CagesController.GetOpenable:
	landed, its prompt on). While they're still falling, or once one is picked,
	there's nothing to point at and only the banner shows. A player with no
	cage coming (they missed the drop: dead or outside when a teammate cleared
	the stage) is led on to the next stage to clear (the step's CageStage).
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local TutorialConfig = require(ReplicatedStorage.Shared.Configs.TutorialConfig)

--//Controllers
local CagesController = require(script.Parent.Parent.Parent.Cages.CagesController)

local Kind = require(script.Parent.Kind)
local TutorialWorld = require(script.Parent.Parent.TutorialWorld)

local Cage = {}

function Cage.Guide(step: TutorialConfig.Step, device: string): Kind.Guide
	local hint = TutorialConfig.HintFor(step.Hints, device)
	local cage = TutorialWorld.Nearest(CagesController.GetOpenable())
	if cage then
		return { Hint = hint, Target = cage, Label = step.Label }
	end
	if step.CageStage and not CagesController.IsShowing() and not TutorialWorld.FightingIn() then
		return { Hint = hint, Target = TutorialWorld.Entrance(TutorialWorld.NextStage(step.CageStage)) }
	end
	return { Hint = hint }
end

return Cage
