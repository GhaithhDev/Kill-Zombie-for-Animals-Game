--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

--//Configs
local ShinyConfig = require(ReplicatedStorage.Shared.Configs.UIEffects.Shiny)
local Tags = require(ReplicatedStorage.Shared.Configs.Tags)

--//Packages
local TagBinder = require(script.Parent.TagBinder)

-- Sweeps a diagonal shine band across tagged elements every few seconds.
local Shiny = {}

type State = {
	overlay: Frame,
	gradient: UIGradient,
	interval: number,
	sweepTime: number,
	nextSweepAt: number,
	sweepStartedAt: number?,
}

local active: { [GuiObject]: State } = {}

local function topSiblingZIndex(ui: GuiObject): number
	local top = ui.ZIndex
	for _, child in ui:GetChildren() do
		if child:IsA("GuiObject") then
			top = math.max(top, child.ZIndex)
		end
	end
	return top
end

local function setup(ui: GuiObject)
	local function setting(key: string)
		return TagBinder.Setting(ui, "Shiny", ShinyConfig, key)
	end

	local bandWidth = setting("BandWidth")
	local halfBand = bandWidth / 2

	local stale = ui:FindFirstChild("ShinyOverlay")
	if stale then
		stale:Destroy()
	end

	local overlay = Instance.new("Frame")
	overlay.Name = "ShinyOverlay"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = setting("Color")
	overlay.BorderSizePixel = 0
	overlay.Active = false
	overlay.Visible = false
	overlay.ZIndex = topSiblingZIndex(ui) + 1
	TagBinder.CloneCorner(ui, overlay)

	local gradient = Instance.new("UIGradient")
	gradient.Rotation = setting("Angle")
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(math.max(0.5 - halfBand, 0.001), 1),
		NumberSequenceKeypoint.new(0.5, setting("BandTransparency")),
		NumberSequenceKeypoint.new(math.min(0.5 + halfBand, 0.999), 1),
		NumberSequenceKeypoint.new(1, 1),
	})
	gradient.Offset = Vector2.new(-1, 0)
	gradient.Parent = overlay

	overlay.Parent = ui

	local interval = setting("Interval")
	active[ui] = {
		overlay = overlay,
		gradient = gradient,
		interval = interval,
		sweepTime = setting("SweepTime"),
		nextSweepAt = os.clock() + math.random() * interval,
		sweepStartedAt = nil,
	}
end

local function cleanup(ui: GuiObject)
	local state = active[ui]
	active[ui] = nil
	if state then
		state.overlay:Destroy()
	end
end

local function step()
	local now = os.clock()

	for _, state in active do
		if state.sweepStartedAt then
			local alpha = (now - state.sweepStartedAt) / state.sweepTime
			if alpha >= 1 then
				state.sweepStartedAt = nil
				state.overlay.Visible = false
				state.gradient.Offset = Vector2.new(-1, 0)
				state.nextSweepAt = now + state.interval
			else
				state.gradient.Offset = Vector2.new(-1 + alpha * 2, 0)
			end
		elseif now >= state.nextSweepAt then
			state.sweepStartedAt = now
			state.gradient.Offset = Vector2.new(-1, 0)
			state.overlay.Visible = true
		end
	end
end

function Shiny.Start()
	TagBinder.Bind(Tags.Shiny, setup, cleanup)
	RunService.Heartbeat:Connect(step)
end

return Shiny
