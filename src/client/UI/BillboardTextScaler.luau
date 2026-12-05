--!strict
--[[
	BillboardTextScaler

	Every BillboardGui sized in studs that holds text (animal labels, the "+$X"
	popups, enemy health bars, pad and hub signs) is redrawn here in pixels,
	snapped to steps (TextRenderConfig.BILLBOARD). In studs, its auto-scaled
	text came out at a new pixel size almost every frame the camera moved,
	which overflows the font atlas on phones and makes text flicker. In steps,
	each label has a few sizes in all, and it still grows as you walk up to it.

	How big it should be isn't worked out here: each one gets an invisible twin
	(same place, same size in studs, an empty frame) and Roblox sizes that twin
	exactly as it would have sized the original, on every device. The original
	takes the twin's size, snapped to a step.

	Finds them wherever they appear (Workspace or PlayerGui, from Studio, the
	server or a script), by the text inside: a BillboardGui with only images
	(the target reticle) keeps its studs. Whoever owns one may keep changing its
	Size in studs (Model:ScaleTo, the money popup): a Size this module didn't
	write becomes its new size in studs.

	Opt out: the BillboardGui's KeepStudSize attribute.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

--//Configs
local TextRenderConfig = require(ReplicatedStorage.Shared.Configs.TextRenderConfig)

local BILLBOARD = TextRenderConfig.BILLBOARD
local LOG_STEP = math.log(BILLBOARD.STEP_RATIO)
local TWIN_NAME = "TextScalerTwin"

local BillboardTextScaler = {}

type Entry = {
	-- The authored size: Scale parts in studs, Offset parts in pixels.
	Base: UDim2,
	-- The last Size written here, to tell our writes from the owner's.
	Written: UDim2?,
	-- The step it's drawn at (log of pixels per stud, in steps), or nil before the first.
	Step: number?,
	-- Tallest line of text per pixel-per-stud, measured after each resize,
	-- so the letters can be held under MAX_TEXT_PIXELS. nil until measured.
	TextPerPixel: number?,
	-- The pixels per stud last written, and whether its text is still to be measured.
	WrittenPixels: number?,
	NeedsMeasure: boolean,
	-- The invisible copy in studs Roblox sizes for us, and its empty frame.
	Twin: BillboardGui,
	TwinFrame: Frame,
	Connections: { RBXScriptConnection },
}

local entries: { [BillboardGui]: Entry } = {}

local function isStudSized(size: UDim2): boolean
	return size.X.Scale ~= 0 or size.Y.Scale ~= 0
end

-- The twin only needs the Scale parts: its frame's height over its studs is
-- the pixels per stud the original would be drawn at.
local function twinSize(base: UDim2): UDim2
	local studs = if base.Y.Scale ~= 0 then base.Y.Scale else base.X.Scale
	return UDim2.fromScale(studs, studs)
end

-- Twins live together in PlayerGui, not beside their originals, so nothing
-- that looks for "the BillboardGui" in a model (the cage reveal) finds a twin.
local twinFolder: Folder? = nil
local playerGuiRef: Instance? = nil

-- The twins' folder, made again if something cleared it (PlayerGui can be
-- emptied on respawn, which destroys the folder and every twin in it).
local function getFolder(): Folder?
	local folder = twinFolder
	if folder and folder.Parent == playerGuiRef then
		return folder
	end
	if not playerGuiRef then
		return nil
	end
	local fresh = Instance.new("Folder")
	fresh.Name = "BillboardTextTwins"
	fresh.Parent = playerGuiRef
	twinFolder = fresh
	return fresh
end

-- What the original is drawn over: its Adornee, else its parent.
local function adorneeOf(gui: BillboardGui): Instance?
	if gui.Adornee then
		return gui.Adornee
	end
	local parent = gui.Parent
	if parent and (parent:IsA("BasePart") or parent:IsA("Attachment") or parent:IsA("Model")) then
		return parent
	end
	return nil
end

local makeTwin: (gui: BillboardGui, base: UDim2) -> (BillboardGui, Frame)

-- Keeps the twin where the original is and as visible as it is. A twin that
-- was destroyed (its folder cleared) can't be parented again: it's replaced.
local function syncTwin(gui: BillboardGui, entry: Entry)
	local folder = getFolder()
	local twin = entry.Twin
	if twin.Parent ~= folder then
		local ok = pcall(function()
			twin.Parent = folder
		end)
		if not ok then
			twin, entry.TwinFrame = makeTwin(gui, entry.Base)
			entry.Twin = twin
			entry.Step = nil
			twin.Parent = folder
		end
	end
	local adornee = adorneeOf(gui)
	if twin.Adornee ~= adornee then
		twin.Adornee = adornee
	end
	if twin.Enabled ~= gui.Enabled then
		twin.Enabled = gui.Enabled
	end
	if twin.StudsOffset ~= gui.StudsOffset then
		twin.StudsOffset = gui.StudsOffset
	end
	if twin.StudsOffsetWorldSpace ~= gui.StudsOffsetWorldSpace then
		twin.StudsOffsetWorldSpace = gui.StudsOffsetWorldSpace
	end
end

function makeTwin(gui: BillboardGui, base: UDim2): (BillboardGui, Frame)
	local twin = Instance.new("BillboardGui")
	twin.Name = TWIN_NAME
	twin.Size = twinSize(base)
	twin.MaxDistance = gui.MaxDistance
	twin.AlwaysOnTop = false
	twin.ResetOnSpawn = false
	twin.ClipsDescendants = false
	twin.ExtentsOffset = gui.ExtentsOffset
	twin.ExtentsOffsetWorldSpace = gui.ExtentsOffsetWorldSpace
	twin.SizeOffset = gui.SizeOffset
	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundTransparency = 1
	frame.Parent = twin
	return twin, frame
end

local function unbind(gui: BillboardGui)
	local entry = entries[gui]
	if not entry then
		return
	end
	entries[gui] = nil
	for _, connection in entry.Connections do
		connection:Disconnect()
	end
	entry.Twin:Destroy()
	-- Still around (moved somewhere we don't watch): give its studs back.
	if gui.Parent and entry.Written and gui.Size == entry.Written then
		gui.Size = entry.Base
	end
end

local function bind(gui: BillboardGui)
	if entries[gui] or gui.Name == TWIN_NAME or gui:GetAttribute(BILLBOARD.OPT_OUT_ATTRIBUTE) then
		return
	end
	if not isStudSized(gui.Size) then
		return
	end
	local twin, frame = makeTwin(gui, gui.Size)
	local entry: Entry = {
		Base = gui.Size,
		Written = nil,
		Step = nil,
		TextPerPixel = nil,
		WrittenPixels = nil,
		NeedsMeasure = false,
		Twin = twin,
		TwinFrame = frame,
		Connections = {},
	}
	entries[gui] = entry
	syncTwin(gui, entry)

	table.insert(
		entry.Connections,
		gui:GetPropertyChangedSignal("Size"):Connect(function()
			if gui.Size == entry.Written then
				return
			end
			if isStudSized(gui.Size) then
				-- The owner resized it in studs: that's the new size to step.
				entry.Base = gui.Size
				entry.Written = nil
				entry.Step = nil
				entry.TextPerPixel = nil
				twin.Size = twinSize(gui.Size)
			else
				-- The owner sized it in pixels itself: leave it alone.
				unbind(gui)
			end
		end)
	)
	table.insert(
		entry.Connections,
		gui.AncestryChanged:Connect(function()
			if not gui:IsDescendantOf(game) then
				unbind(gui)
			end
		end)
	)
	table.insert(
		entry.Connections,
		gui.Destroying:Connect(function()
			unbind(gui)
		end)
	)
end

-- A text object turned up: step the billboard it's drawn in, if that one is in studs.
local function onDescendant(instance: Instance)
	if not (instance:IsA("TextLabel") or instance:IsA("TextButton") or instance:IsA("TextBox")) then
		return
	end
	local gui = instance:FindFirstAncestorWhichIsA("LayerCollector")
	if gui and gui:IsA("BillboardGui") then
		bind(gui)
	end
end

-- Whether Roblox has laid the billboard out at `written` yet. It lays out a
-- billboard's contents only when it draws it, so one written while off screen
-- keeps its old layout: its labels' AbsoluteSize stays 0 and their TextBounds
-- stay what they were, which can't be measured against the new size.
local function isLaidOutAt(gui: BillboardGui, written: UDim2): boolean
	local size = gui.AbsoluteSize
	if math.abs(size.X - written.X.Offset) > 1 or math.abs(size.Y - written.Y.Offset) > 1 then
		return false
	end
	for _, label in gui:GetDescendants() do
		if (label:IsA("TextLabel") or label:IsA("TextButton")) and label.Text ~= "" then
			if label.AbsoluteSize.X <= 0 or label.AbsoluteSize.Y <= 0 then
				return false
			end
		end
	end
	return true
end

-- The tallest line of text it draws now, in pixels.
local function tallestLine(gui: BillboardGui): number
	local tallest = 0
	for _, label in gui:GetDescendants() do
		if (label:IsA("TextLabel") or label:IsA("TextButton")) and label.Text ~= "" then
			local _, breaks = string.gsub(label.ContentText, "\n", "")
			tallest = math.max(tallest, label.TextBounds.Y / (breaks + 1))
		end
	end
	return tallest
end

local function stepOne(gui: BillboardGui, entry: Entry)
	syncTwin(gui, entry)
	if not gui.Enabled then
		return
	end
	-- What Roblox drew the twin at last frame: 0 when it isn't drawn
	-- (past MaxDistance, behind the camera, nothing to stand on).
	local studs = entry.Twin.Size.Y.Scale
	local height = entry.TwinFrame.AbsoluteSize.Y
	if studs <= 0 or height <= 0 then
		return
	end

	-- Last resize's text, once laid out: how tall it came out per pixel per stud.
	-- Until Roblox lays it out at that size nothing changes, because measuring
	-- the old layout against the new size would read the letters as too big,
	-- and each shrink would make the next reading worse until the sign was 0
	-- pixels (the hub's Fuse sign, written while off screen).
	if entry.NeedsMeasure and entry.WrittenPixels and entry.Written then
		if not isLaidOutAt(gui, entry.Written) then
			return
		end
		entry.NeedsMeasure = false
		local tallest = tallestLine(gui)
		if tallest > 0 then
			entry.TextPerPixel = tallest / entry.WrittenPixels
		end
	end

	local pixelsPerStud = math.min(height / studs, BILLBOARD.MAX_PIXELS_PER_STUD)
	if entry.TextPerPixel then
		pixelsPerStud = math.min(pixelsPerStud, BILLBOARD.MAX_TEXT_PIXELS / entry.TextPerPixel)
	end
	local exact = math.log(pixelsPerStud) / LOG_STEP
	local current = entry.Step
	if current and math.abs(exact - current) <= 0.5 + BILLBOARD.HYSTERESIS then
		return
	end
	local snapped = math.floor(exact + 0.5)
	entry.Step = snapped

	local scale = BILLBOARD.STEP_RATIO ^ snapped
	local base = entry.Base
	local size = UDim2.fromOffset(
		math.round(base.X.Scale * scale + base.X.Offset),
		math.round(base.Y.Scale * scale + base.Y.Offset)
	)
	entry.Written = size
	entry.WrittenPixels = scale
	entry.NeedsMeasure = true
	gui.Size = size
end

-- One billboard failing (an instance gone mid-frame) mustn't stop the rest
-- or repeat every frame: it's dropped, with one warning.
local function step()
	for gui, entry in entries do
		local ok, err = pcall(stepOne, gui, entry)
		if not ok then
			warn(`BillboardTextScaler: dropped {gui:GetFullName()}: {err}`)
			entries[gui] = nil
			pcall(function()
				entry.Twin:Destroy()
			end)
			for _, connection in entry.Connections do
				connection:Disconnect()
			end
		end
	end
end

function BillboardTextScaler.Start()
	if not BILLBOARD.ENABLED then
		return
	end

	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	playerGuiRef = playerGui
	getFolder()

	playerGui.DescendantAdded:Connect(onDescendant)
	for _, descendant in playerGui:GetDescendants() do
		onDescendant(descendant)
	end

	Workspace.DescendantAdded:Connect(onDescendant)
	for _, descendant in Workspace:GetDescendants() do
		onDescendant(descendant)
	end

	RunService:BindToRenderStep("BillboardTextScaler", Enum.RenderPriority.Camera.Value + 10, step)
end

return BillboardTextScaler
