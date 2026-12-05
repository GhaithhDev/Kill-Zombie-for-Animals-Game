--[[
	PlotController

	The local player's own base in the hub: a PenGui icon floats over it and a
	white outline (PlotHighlight) traces it while they're home and away from
	it. Both hide together within PlotConfig.ICON_EDGE_PADDING studs of the
	base. Also tells others whether the
	player stands in their base (InBaseChanged).

	Reads from ReplicatedStorage.Shared.Assets.PenGui and
	Workspace.Functional.Spawns.Plots.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local PlotConfig = require(ReplicatedStorage.Shared.Configs.PlotConfig)

local PenGuiTemplate = ReplicatedStorage.Shared.Assets.PenGui

local localPlayer = Players.LocalPlayer

local PlotController = {}

-- Fires (isInBase) whenever the local player steps into or out of their own
-- base's bounding box. Created at load, not in Start, so subscribers can
-- connect whatever order the bootstrap's Starts run in.
local inBaseChanged = Instance.new("BindableEvent")
inBaseChanged.Name = "InBaseChanged"
PlotController.InBaseChanged = inBaseChanged.Event

local isInBase = false

local playerPlot: Instance? = nil
local plotBase: Model? = nil
local plotIcon: BillboardGui? = nil
local isIconShown = false
local lastIconAction = 0

-- The base's bounding box drives the icon threshold, but the model holds 80-149
-- parts and Update runs every Heartbeat, so it's cached and only recomputed when
-- marked dirty - on setup, and on DescendantAdded, since a replicated base model
-- can reach the client before all of its parts have.
local baseBoundsCFrame: CFrame? = nil
local baseBoundsSize: Vector3? = nil
local baseBoundsDirty = false
local baseDescendantConnection: RBXScriptConnection? = nil

local function CreatePlotIcon(): BillboardGui
	local billboard = PenGuiTemplate:Clone()
	billboard.Name = "PlotIcon"
	billboard.Size = PlotConfig.ICON_HIDDEN_SIZE
	billboard.StudsOffsetWorldSpace = PlotConfig.ICON_WORLD_OFFSET

	return billboard
end

local function HideHighlight()
	local highlight = plotBase and plotBase:FindFirstChild("PlotHighlight")
	if highlight then
		highlight:Destroy()
	end
end

local function ClearPlotIcon()
	if plotIcon then
		plotIcon:Destroy()
		plotIcon = nil
	end
	HideHighlight()
	if baseDescendantConnection then
		baseDescendantConnection:Disconnect()
		baseDescendantConnection = nil
	end
	baseBoundsCFrame = nil
	baseBoundsSize = nil
	baseBoundsDirty = false
	isIconShown = false
end

local function ShowHighlight()
	if plotBase and not plotBase:FindFirstChild("PlotHighlight") then
		local highlight = Instance.new("Highlight")
		highlight.Name = "PlotHighlight"
		highlight.FillTransparency = 1
		highlight.OutlineTransparency = 0.3
		highlight.OutlineColor = Color3.new(1, 1, 1)
		highlight.Parent = plotBase
	end
end

local function ShowIcon()
	if not plotIcon then
		return
	end
	TweenService:Create(plotIcon, PlotConfig.ICON_TWEEN_INFO, { Size = PlotConfig.ICON_SIZE }):Play()
	ShowHighlight()
end

local function HideIcon()
	if not plotIcon then
		return
	end
	TweenService:Create(plotIcon, PlotConfig.ICON_TWEEN_INFO, { Size = PlotConfig.ICON_HIDDEN_SIZE }):Play()
	HideHighlight()
end

-- Within `padding` studs of the base's edge, on the ground plane.
local function IsNear(relative: Vector3, size: Vector3, padding: number): boolean
	return math.abs(relative.X) <= size.X / 2 + padding and math.abs(relative.Z) <= size.Z / 2 + padding
end

local function SetupPlot(plotFolder: Instance)
	local isOwner = plotFolder:GetAttribute(PlotConfig.OWNER_ATTRIBUTE) == localPlayer.UserId

	if not isOwner then
		if playerPlot == plotFolder then
			ClearPlotIcon()
			playerPlot = nil
			plotBase = nil
		end
		return
	end

	local base = plotFolder:FindFirstChildWhichIsA("Model")
	if not base then
		return
	end

	ClearPlotIcon()

	playerPlot = plotFolder
	plotBase = base

	baseBoundsDirty = true
	baseDescendantConnection = base.DescendantAdded:Connect(function()
		baseBoundsDirty = true
	end)

	local icon = CreatePlotIcon()
	icon.Adornee = base
	icon.Parent = base
	plotIcon = icon
end

local function SetInBase(inBase: boolean)
	if inBase == isInBase then
		return
	end
	isInBase = inBase
	inBaseChanged:Fire(inBase)
end

-- Whether the local player is standing in their own base right now.
function PlotController.IsInBase(): boolean
	return isInBase
end

local function Update()
	if not plotBase then
		SetInBase(false)
		return
	end

	local character = localPlayer.Character
	local rootPart = character and character:FindFirstChild("HumanoidRootPart")
	if not rootPart then
		return
	end

	if baseBoundsDirty then
		baseBoundsDirty = false
		baseBoundsCFrame, baseBoundsSize = plotBase:GetBoundingBox()
	end
	if not (baseBoundsCFrame and baseBoundsSize) then
		return
	end

	local relative = baseBoundsCFrame:PointToObjectSpace(rootPart.Position)

	-- Unpadded, unlike the icon below: walking up to the fence isn't being in
	-- the base. Height is checked too, so being well above it doesn't count.
	SetInBase(
		math.abs(relative.X) <= baseBoundsSize.X / 2
			and math.abs(relative.Z) <= baseBoundsSize.Z / 2
			and math.abs(relative.Y) <= baseBoundsSize.Y / 2 + PlotConfig.IN_BASE_HEIGHT_PADDING
	)

	-- Only in the hub (the AtHome attribute AreaRunService keeps): out in a
	-- fight the base's icon and outline would only clutter the screen.
	local isHome = localPlayer:GetAttribute(AreasConfig.RUN.HOME_ATTRIBUTE) == true
	local now = os.clock()

	local wantsIcon = isHome and not IsNear(relative, baseBoundsSize, PlotConfig.ICON_EDGE_PADDING)
	if wantsIcon ~= isIconShown and now - lastIconAction >= PlotConfig.ICON_ACTION_DEBOUNCE then
		lastIconAction = now
		isIconShown = wantsIcon
		if wantsIcon then
			ShowIcon()
		else
			HideIcon()
		end
	end
end

function PlotController.Start()
	local plotsFolder = Workspace:WaitForChild("Functional"):WaitForChild("Spawns"):WaitForChild("Plots")

	local function ListenToPlot(plotFolder: Instance)
		local function Refresh()
			SetupPlot(plotFolder)
		end

		Refresh()
		plotFolder:GetAttributeChangedSignal(PlotConfig.OWNER_ATTRIBUTE):Connect(Refresh)
		-- The server clears and re-clones the base model on every (re)assignment,
		-- not just on Owner changing, so the icon must reattach to the new instance.
		plotFolder.ChildAdded:Connect(Refresh)
	end

	for _, plotFolder in plotsFolder:GetChildren() do
		ListenToPlot(plotFolder)
	end
	plotsFolder.ChildAdded:Connect(ListenToPlot)

	RunService.Heartbeat:Connect(Update)
end

return PlotController
