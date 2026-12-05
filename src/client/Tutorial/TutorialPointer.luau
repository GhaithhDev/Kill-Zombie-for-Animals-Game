--!strict
--[[
	TutorialPointer

	What the tutorial points with. In the world: the ObjectiveIndicator arrow (on
	screen it hovers over the target, off screen it sits on the edge facing it)
	plus a trail of chevrons on the ground from the character to the target,
	sliding toward it (POINTER.TRAIL). On the screen: UIHighlightController's
	spotlight on a button.

	The target is one Attachment in Terrain moved to it, so no target model is
	ever changed. A point in the world (an area's entrance) is pointed at
	through that same attachment, with no box round it (there's nothing there
	to outline). Each chevron is a camera-facing billboard on its own Terrain
	attachment, turned every frame to point along the line as the camera sees
	it; the line starts at the root's RootAttachment, rebound on every Point,
	so a respawn picks up the new character.

	Reads from Studio: Shared.Assets.Tutorial.GuideChevron (a BillboardGui:
	Chevron{OutlineUpper, OutlineLower, FillUpper, FillLower}, the Fill arms
	tinted POINTER.COLOR; optional, the arrow works without it).
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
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

local TRAIL = POINTER.TRAIL

local anchor: Attachment? = nil
local warnedNoChevron = false
type Marker = { Anchor: Attachment, Gui: BillboardGui, Chevron: GuiObject }
local markers: { Marker } = {}
local trailConnection: RBXScriptConnection? = nil
local trailRoot: Attachment? = nil
local phase = 0
-- What the arrow points at now (the target, or the anchor for a world point).
local pointed: Instance? = nil
local pointedLabel: string? = nil
local pointedShowBox: boolean? = nil

-- The far end of the trail, and the arrow's target for a point in the world.
local function getAnchor(): Attachment
	if not anchor or not anchor.Parent then
		local attachment = Instance.new("Attachment")
		attachment.Name = "TutorialTarget"
		attachment.Parent = Workspace.Terrain
		anchor = attachment
	end
	return anchor :: Attachment
end

-- The chevron template, or nil (warned once: the arrow works without it).
local function chevronTemplate(): BillboardGui?
	local tutorial = ReplicatedStorage.Shared.Assets:FindFirstChild("Tutorial")
	local template = tutorial and tutorial:FindFirstChild("GuideChevron")
	if template and template:IsA("BillboardGui") then
		return template
	end
	if not warnedNoChevron then
		warnedNoChevron = true
		warn("TutorialPointer: Shared.Assets.Tutorial.GuideChevron is missing, so the tutorial shows the arrow only")
	end
	return nil
end

-- One chevron of the trail, on its own attachment in Terrain.
local function makeMarker(template: BillboardGui): Marker
	local point = Instance.new("Attachment")
	point.Name = "TutorialTrailPoint"
	point.Parent = Workspace.Terrain
	local gui = template:Clone()
	gui.Adornee = point
	gui.Enabled = false
	gui.Parent = point
	local chevron = gui:FindFirstChild("Chevron") :: GuiObject
	for _, arm in chevron:GetChildren() do
		if arm:IsA("GuiObject") and string.sub(arm.Name, 1, 4) == "Fill" then
			arm.BackgroundColor3 = POINTER.COLOR
		end
	end
	return { Anchor = point, Gui = gui, Chevron = chevron }
end

-- Places the chevrons along the line from the root to the target, each
-- turned to point along it on screen; called every frame while pointing.
local function drawTrail(dt: number)
	local camera = Workspace.CurrentCamera
	local root = trailRoot
	if not camera or not root or not root.Parent or not anchor then
		for _, marker in markers do
			marker.Gui.Enabled = false
		end
		return
	end
	local origin = root.WorldPosition - Vector3.yAxis * TRAIL.DROP
	local path = anchor.WorldPosition - origin
	local distance = path.Magnitude
	local direction = if distance > 0.01 then path.Unit else Vector3.zero
	local view = camera.CFrame
	local start = view:PointToObjectSpace(origin)
	local axis = view:VectorToObjectSpace(direction)
	-- Perspective derivative along the line, valid even if one end is behind the camera.
	local dx = axis.X * -start.Z + start.X * axis.Z
	local dy = -(axis.Y * -start.Z + start.Y * axis.Z)
	local angle = math.deg(math.atan2(dy, dx))
	phase = (phase + dt * TRAIL.SPEED) % TRAIL.SPACING
	local stop = distance - TRAIL.END_GAP
	for index, marker in markers do
		local offset = TRAIL.START + (index - 1) * TRAIL.SPACING + phase
		local visible = offset < stop and dx * dx + dy * dy > 0.0001
		marker.Gui.Enabled = visible
		if visible then
			marker.Anchor.WorldPosition = origin + direction * offset
			marker.Chevron.Rotation = angle
			local fadeIn = math.clamp((offset - TRAIL.START) / TRAIL.FADE, 0, 1)
			local last = math.min(stop, TRAIL.START + TRAIL.COUNT * TRAIL.SPACING)
			local fadeOut = math.clamp((last - offset) / TRAIL.FADE, 0, 1)
			local size = TRAIL.SIZE * math.min(fadeIn, fadeOut)
			marker.Gui.Size = UDim2.fromScale(size, size)
		end
	end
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

local function hideTrail()
	if trailConnection then
		trailConnection:Disconnect()
		trailConnection = nil
	end
	trailRoot = nil
	for _, marker in markers do
		marker.Gui.Enabled = false
	end
end

-- Points the arrow and trail at `target`; nil takes them away.
function TutorialPointer.Point(target: Kind.Target?, label: string?, showBox: boolean?)
	if not target then
		stopArrow()
		hideTrail()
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

	trailRoot = rootAttachment()
	if not trailConnection then
		local template = chevronTemplate()
		if #markers == 0 and template then
			for _ = 1, TRAIL.COUNT do
				table.insert(markers, makeMarker(template))
			end
		end
		drawTrail(0)
		trailConnection = RunService.RenderStepped:Connect(drawTrail)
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
	for _, marker in markers do
		marker.Anchor:Destroy()
	end
	table.clear(markers)
	if anchor then
		anchor:Destroy()
		anchor = nil
	end
end

return TutorialPointer
