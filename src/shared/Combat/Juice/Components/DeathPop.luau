-- On a kill, the target swells, shrinks away and bursts into particles.
-- Params: Color (Color3), Particles (count).

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local SWELL_TIME = 0.07
local SHRINK_TIME = 0.2
local SWELL_SCALE = 1.25

local function burst(position: Vector3, color: Color3, count: number)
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

return function(ctx, params)
	local color = params.Color or Color3.fromRGB(120, 200, 90)
	local count = params.Particles or 24

	ctx.Trove:Connect(ctx.Events.Kill, function(hit)
		local model = hit.Target.Model :: Model?
		if not model or not model.Parent then
			return
		end
		burst(hit.Target:GetPosition(), color, count)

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
	end)
end
