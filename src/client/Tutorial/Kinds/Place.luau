--!strict
--[[
	Tutorial kind: Place (client)

	Away from home, the arrow leads to whichever is clearly nearer: a Go Home
	pad (the far end of a cleared stage) or the base itself. Arriving at the
	base (TutorialConfig.PLACE.EQUIP_DISTANCE from its edge) takes the animal
	out of the backpack for them, once per arrival (a player who puts it away
	keeps it away), and the banner says how to put it down.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local TutorialConfig = require(ReplicatedStorage.Shared.Configs.TutorialConfig)

--//Controllers
local GoHomePadsController = require(script.Parent.Parent.Parent.Combat.GoHomePadsController)

local Kind = require(script.Parent.Kind)
local TutorialWorld = require(script.Parent.Parent.TutorialWorld)

local PLACE = TutorialConfig.PLACE
local localPlayer = Players.LocalPlayer

local Place = {}

-- Whether the player was at the base at the last refresh.
local wasAtBase = false

local function isAnimalTool(instance: Instance): boolean
	return instance:IsA("Tool") and instance:GetAttribute("AnimalId") ~= nil
end

-- Takes an animal out of the backpack unless one (or any Tool) is in hand.
local function equipAnimal()
	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local backpack = localPlayer:FindFirstChildOfClass("Backpack")
	if not humanoid or not backpack or character:FindFirstChildOfClass("Tool") then
		return
	end
	for _, tool in backpack:GetChildren() do
		if isAnimalTool(tool) then
			humanoid:EquipTool(tool :: Tool)
			return
		end
	end
end

function Place.Guide(step: TutorialConfig.Step, device: string): Kind.Guide
	local root = TutorialWorld.Root()
	local base = TutorialWorld.Base()
	if not root or not base then
		return { Hint = TutorialConfig.HintFor(step.Hints, device) }
	end

	local atBase = TutorialWorld.DistanceOutside(base, root.Position) <= PLACE.EQUIP_DISTANCE
	if atBase and not wasAtBase then
		equipAnimal()
	end
	wasAtBase = atBase
	if atBase then
		return {
			Hint = TutorialConfig.HintFor(step.InAreaHints, device),
			Target = base,
			Label = step.Label,
			ShowBox = false,
		}
	end

	local baseDistance = TutorialWorld.FlatDistance(base:GetPivot().Position, root.Position)
	local pad, padDistance = TutorialWorld.Nearest(GoHomePadsController.GetPads())
	if pad and padDistance < baseDistance * PLACE.PAD_PREFERENCE then
		return { Hint = TutorialConfig.HintFor(step.Hints, device), Target = pad, Label = step.PadLabel }
	end
	return {
		Hint = TutorialConfig.HintFor(step.Hints, device),
		Target = base,
		Label = step.Label,
		ShowBox = false,
	}
end

return Place
