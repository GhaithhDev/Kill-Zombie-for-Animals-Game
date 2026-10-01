--[[
	Effects

	Hit and death effects on an enemy model, shared by the weapon juice
	components (HitFlash, DeathPop) and by EncounterContext, which plays them
	for hits other party members land. Burst is also used for the dust when a
	reward cage lands (CagesController).
]]

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Effects = {}

local SWELL_TIME = 0.07
local SHRINK_TIME = 0.2
local SWELL_SCALE = 1.25

-- Flashes the model `color`, fading out over `duration`.
function Effects.Flash(model: Model, color: Color3, duration: number)
	if not model.Parent then
		return
	end
	-- One Highlight per model, reused, since Roblox caps how many can render at
	-- once.
	local highlight = model:FindFirstChild("HitFlash") :: Highlight?
	if not highlight then
		highlight = Instance.new("Highlight")
		highlight.Name = "HitFlash"
		highlight.OutlineTransparency = 1
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight.Parent = model
	end
	highlight.FillColor = color
	highlight.FillTransparency = 0
	TweenService:Create(highlight, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		FillTransparency = 1,
	}):Play()
end

-- `count` particles of `color` bursting out from `position`.
function Effects.Burst(position: Vector3, color: Color3, count: number)
	local anchor = Instance.new("Attachment")
	anchor.WorldPosition = position
	anchor.Parent = Workspace.Terrain

	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(color)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.6),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Lifetime = NumberRange.new(0.35, 0.6)
	emitter.Speed = NumberRange.new(12, 22)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Drag = 4
	emitter.LightEmission = 0.3
	emitter.Enabled = false
	emitter.Parent = anchor
	emitter:Emit(count)

	task.delay(1, function()
		anchor:Destroy()
	end)
end

-- The model swells, shrinks away and bursts into `count` particles at
-- `position`.
function Effects.DeathPop(model: Model, position: Vector3, color: Color3, count: number)
	if not model.Parent then
		return
	end
	Effects.Burst(position, color, count)

	local baseScale = model:GetScale()
	local start = os.clock()
	local connection
	connection = RunService.Heartbeat:Connect(function()
		if not model.Parent then
			connection:Disconnect()
			return
		end
		local elapsed = os.clock() - start
		local scale
		if elapsed < SWELL_TIME then
			scale = 1 + (SWELL_SCALE - 1) * (elapsed / SWELL_TIME)
		else
			local alpha = math.min(1, (elapsed - SWELL_TIME) / SHRINK_TIME)
			scale = SWELL_SCALE * (1 - alpha) + 0.01 * alpha
		end
		model:ScaleTo(baseScale * scale)
		if elapsed >= SWELL_TIME + SHRINK_TIME then
			connection:Disconnect()
		end
	end)
end

return Effects
