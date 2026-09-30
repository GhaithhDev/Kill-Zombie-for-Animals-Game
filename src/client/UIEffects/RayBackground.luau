--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

--//Configs
local RayBackgroundConfig = require(ReplicatedStorage.Shared.Configs.UIEffects.RayBackground)
local Tags = require(ReplicatedStorage.Shared.Configs.Tags)

--//Packages
local TagBinder = require(script.Parent.TagBinder)

-- Spins a sunburst behind a tagged element. The container is a CanvasGroup: it
-- rasterises the rotating rays inside its own bounds and is itself unrotated, so
-- ScrollingFrames and ClipsDescendants ancestors clip it like any other element
-- (they don't clip rotated descendants directly).
local RayBackground = {}

type State = {
	container: CanvasGroup,
	spinTween: Tween,
	connections: { RBXScriptConnection },
}

local active: { [GuiObject]: State } = {}

local function bottomSiblingZIndex(ui: GuiObject): number
	local bottom = ui.ZIndex
	for _, child in ui:GetChildren() do
		if child:IsA("GuiObject") then
			bottom = math.min(bottom, child.ZIndex)
		end
	end
	return bottom
end

local function drawsOwnContent(ui: GuiObject): boolean
	return ui:IsA("ImageLabel") or ui:IsA("ImageButton") or ui:IsA("TextLabel") or ui:IsA("TextButton")
end

local function diagonal(size: Vector2, multiplier: number): number
	return math.ceil(math.sqrt(size.X * size.X + size.Y * size.Y) * multiplier)
end

local function setup(ui: GuiObject)
	local function setting(key: string)
		return TagBinder.Setting(ui, "Ray", RayBackgroundConfig, key)
	end

	local placement = ui:GetAttribute("RayPlacement") or (drawsOwnContent(ui) and "Behind" or "Child")
	local connections: { RBXScriptConnection } = {}

	local stale = ui:FindFirstChild("RayContainer")
	if stale then
		stale:Destroy()
	end

	local container = Instance.new("CanvasGroup")
	container.Name = "RayContainer"
	container.BackgroundTransparency = 1
	container.BorderSizePixel = 0
	container.Active = false

	local rays = Instance.new("ImageLabel")
	rays.Name = "Rays"
	rays.Image = setting("Image")
	rays.ImageTransparency = setting("ImageTransparency")
	rays.ImageColor3 = setting("ImageColor")
	rays.BackgroundTransparency = 1
	rays.BorderSizePixel = 0
	rays.AnchorPoint = Vector2.new(0.5, 0.5)
	rays.Position = UDim2.fromScale(0.5, 0.5)
	rays.ScaleType = Enum.ScaleType.Stretch
	rays.Size = UDim2.fromScale(1, 1)
	rays.Parent = container


	if placement == "Behind" then
		local spread = setting("Spread")
		container.AnchorPoint = Vector2.new(0.5, 0.5)
		container.ZIndex = ui.ZIndex - 1

		local function follow()
			local size = ui.AbsoluteSize
			local anchor = ui.AnchorPoint
			container.Position = ui.Position + UDim2.fromOffset(size.X * (0.5 - anchor.X), size.Y * (0.5 - anchor.Y))
			local side = diagonal(size, spread)
			container.Size = UDim2.fromOffset(side, side)
			container.Visible = ui.Visible
		end
		for _, property in { "Position", "AbsoluteSize", "AnchorPoint", "Visible" } do
			table.insert(connections, ui:GetPropertyChangedSignal(property):Connect(follow))
		end
		table.insert(connections, ui.AncestryChanged:Connect(function()
			if ui.Parent then
				container.Parent = ui.Parent
			end
		end))

		follow()
		container.Parent = ui.Parent
	else
		container.Size = UDim2.fromScale(1, 1)
		container.ZIndex = bottomSiblingZIndex(ui) - 1
		TagBinder.CloneCorner(ui, container)
		container.Parent = ui
	end

	local spinTween = TweenService:Create(
		rays,
		TweenInfo.new(setting("Period"), Enum.EasingStyle.Linear, Enum.EasingDirection.Out, -1),
		{ Rotation = 360 }
	)
	spinTween:Play()

	active[ui] = {
		container = container,
		spinTween = spinTween,
		connections = connections,
	}
end

local function cleanup(ui: GuiObject)
	local state = active[ui]
	active[ui] = nil
	if not state then
		return
	end
	state.spinTween:Cancel()
	for _, connection in state.connections do
		connection:Disconnect()
	end
	state.container:Destroy()
end

function RayBackground.Start()
	TagBinder.Bind(Tags.RayBackground, setup, cleanup)
end

return RayBackground
