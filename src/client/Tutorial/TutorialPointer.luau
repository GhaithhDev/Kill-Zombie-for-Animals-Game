--!strict
--[[
	TutorialPointer

	What the tutorial points with. In the world: the ObjectiveIndicator arrow (on
	screen it hovers over the target, off screen it sits on the edge facing it)
	plus a glowing beam from the character's root to the target
	(Shared.Assets.Tutorial.TutorialBeam, from Throw Food for Animals). On the
	screen: UIHighlightController's spotlight on a button.

	The beam's far end is one Attachment in Terrain moved to the target, so no
	target model is ever changed. A point in the world (an area's entrance) is
	pointed at through that same attachment, with no box round it (there's
	nothing there to outline). The beam's near end is the root's
	RootAttachment, so after a respawn the next Point rebinds it. The target is
	the beam's Attachment0 and the root its Attachment1: a Beam lays its
	texture's top toward Attachment0, so the chevrons point at the target.

	Reads from Studio: Shared.Assets.Tutorial.TutorialBeam (a Beam; optional,
	the arrow works without it).
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local TutorialConfig = require(ReplicatedStorage.Shared.Configs.TutorialConfig)

--//Controllers
local ObjectiveIndicatorController = require(script.Parent.Parent.UI.ObjectiveIndicatorController)
local UIHighlightController = require(script.Parent.Parent.UI.UIHighlightController)

local Kind = require(script.Parent.Kinds.Kind)

local POINTER = TutorialConfig.POINTER
local localPlayer = Players.LocalPlayer

local TutorialPointer = {}

local anchor: Attachment? = nil
local beam: Beam? = nil
local warnedNoBeam = false
-- What the arrow points at now (the target, or the anchor for a world point).
local pointed: Instance? = nil
local pointedLabel: string? = nil
local pointedShowBox: boolean? = nil

-- The far end of the beam, and the arrow's target for a point in the world.
local function getAnchor(): Attachment
	if not anchor or not anchor.Parent then
		local attachment = Instance.new("Attachment")
		attachment.Name = "TutorialTarget"
		attachment.Parent = Workspace.Terrain
		anchor = attachment
	end
	return anchor :: Attachment
end

local function getBeam(): Beam?
	if beam and beam.Parent then
		return beam
	end
	local tutorial = ReplicatedStorage.Shared.Assets:FindFirstChild("Tutorial")
	local template = tutorial and tutorial:FindFirstChild("TutorialBeam")
	if not template or not template:IsA("Beam") then
		if not warnedNoBeam then
			warnedNoBeam = true
			warn("TutorialPointer: Shared.Assets.Tutorial.TutorialBeam is missing, so the tutorial shows the arrow only")
		end
		return nil
	end
	local newBeam = template:Clone()
	newBeam.Attachment0 = getAnchor()
	newBeam.Parent = getAnchor()
	beam = newBeam
	return newBeam
end

local function positionOf(target: Kind.Target): Vector3
	if typeof(target) == "Vector3" then
		return target
	elseif target:IsA("Model") then
		return target:GetPivot().Position
	end
	return (target :: BasePart).Position
end

local function rootAttachment(): Attachment?
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local attachment = root and root:FindFirstChild("RootAttachment")
	return if attachment and attachment:IsA("Attachment") then attachment else nil
end

local function stopArrow()
	if pointed then
		ObjectiveIndicatorController.Stop(pointed :: any)
		pointed = nil
	end
end

local function hideBeam()
	if beam then
		beam.Enabled = false
	end
end

-- Points the arrow and beam at `target`; nil takes them away.
function TutorialPointer.Point(target: Kind.Target?, label: string?, showBox: boolean?)
	if not target then
		stopArrow()
		hideBeam()
		return
	end
	local attachment = getAnchor()
	attachment.WorldPosition = positionOf(target)

	local arrowTarget: Instance = if typeof(target) == "Vector3" then attachment else target :: Instance
	if arrowTarget ~= pointed or label ~= pointedLabel or showBox ~= pointedShowBox then
		if arrowTarget ~= pointed then
			stopArrow()
		end
		pointed, pointedLabel, pointedShowBox = arrowTarget, label, showBox
		ObjectiveIndicatorController.Point(arrowTarget :: any, {
			Label = label,
			-- A point in the world (a stage's entrance or middle) has nothing
			-- in it to outline, so only real things get the box by default.
			ShowBox = if showBox == nil then typeof(target) ~= "Vector3" else showBox,
			Focus = POINTER.FOCUS,
			Color = POINTER.COLOR,
		})
	end

	local currentBeam = getBeam()
	local from = rootAttachment()
	if currentBeam then
		currentBeam.Attachment1 = from
		currentBeam.Enabled = from ~= nil
	end
end

-- Spotlights `button` (dimming the rest of the screen); nil lets it go.
function TutorialPointer.Spotlight(button: GuiObject?)
	if not button then
		if UIHighlightController.IsHighlighting() then
			UIHighlightController.Clear()
		end
	elseif not UIHighlightController.IsHighlighting(button) then
		UIHighlightController.Highlight(button)
	end
end

function TutorialPointer.Clear()
	TutorialPointer.Point(nil)
	TutorialPointer.Spotlight(nil)
end

-- Once the tutorial is over, nothing it made stays behind.
function TutorialPointer.Destroy()
	TutorialPointer.Clear()
	if anchor then
		anchor:Destroy() -- the beam is inside it
		anchor, beam = nil, nil
	end
end

return TutorialPointer
