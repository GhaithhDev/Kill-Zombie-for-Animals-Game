--!strict
--[[
	Tutorial kind: Stage (client)

	Fighting in the step's Stage: no arrow, just the InAreaHints line (how to
	attack, how to dodge; a keyboard player with auto-shoot on gets its
	AutoShoot line). Home in the hub with a HomeButton: that button is spotlit
	(the boss step's Battle button) with the HomeHints line. Otherwise the
	arrow leads on, by the step's LeadTo:
	- "Next" (default): to the first stage of the step's biome, up to its
	  Stage, that this run hasn't cleared yet, so it walks the player through
	  the stages before it; fighting in another stage, no arrow.
	- "Goal": to the step's Stage itself, the whole way, through the fights
	  before it too.
	PointAt "Center" points at the stage's middle instead of its entrance.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local TutorialConfig = require(ReplicatedStorage.Shared.Configs.TutorialConfig)

--//Controllers
local AutoShoot = require(script.Parent.Parent.Parent.Combat.AutoShoot)
local UIRef = require(script.Parent.Parent.Parent.UI.UIRef)

local Kind = require(script.Parent.Kind)
local TutorialWorld = require(script.Parent.Parent.TutorialWorld)

local Stage = {}

local function inStageHints(step: TutorialConfig.Step, device: string): string?
	local hints = step.InAreaHints
	local autoLine = if hints and device == "Keyboard" and AutoShoot.IsOn() then hints.AutoShoot else nil
	return autoLine or TutorialConfig.HintFor(hints, device)
end

local function homeButton(step: TutorialConfig.Step): GuiObject?
	local button = step.HomeButton and TutorialWorld.IsHome() and UIRef.Find(step.HomeButton)
	return if button and button:IsA("GuiObject") and button.Visible then button else nil
end

function Stage.Guide(step: TutorialConfig.Step, device: string): Kind.Guide
	local goal = step.Stage :: string
	local fighting = TutorialWorld.FightingIn()
	if fighting == goal then
		return { Hint = inStageHints(step, device) }
	end

	local button = homeButton(step)
	if button then
		return { Hint = TutorialConfig.HintFor(step.HomeHints, device), Button = button }
	end

	local hint = TutorialConfig.HintFor(step.Hints, device)
	local leadToGoal = step.LeadTo == "Goal"
	if fighting and not leadToGoal then
		return { Hint = hint }
	end
	local stage = if leadToGoal then goal else TutorialWorld.NextStage(goal)
	return {
		Hint = hint,
		Target = if step.PointAt == "Center" then TutorialWorld.Center(stage) else TutorialWorld.Entrance(stage),
		Label = step.Label,
	}
end

return Stage
