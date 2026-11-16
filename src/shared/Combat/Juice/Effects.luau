--[[
	Effects

	Hit and death effects on an enemy model, shared by the weapon juice
	components (HitFlash, DeathPop) and by EncounterContext, which plays them
	for hits other party members land. Burst is also used for the dust when a
	reward cage lands (CagesController). Death effects and new particles run on
	JuiceDirector's time scale, so they slow down with slow motion.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local EncounterConfig = require(ReplicatedStorage.Shared.Configs.EncounterConfig)

local JuiceDirector = require(script.Parent.JuiceDirector)
local Tint = require(script.Parent.Tint)
local WorldFilter = require(script.Parent.Parent.WorldFilter)

local Effects = {}

local SWELL_TIME = 0.07
local SHRINK_TIME = 0.2
local SWELL_SCALE = 1.25
local BURST_LIFETIME = 1
local UP = Vector3.new(0, 1, 0)

local FLING = EncounterConfig.JUICE.FLING

local corpses: Folder? = nil

-- Calls step(elapsed, dt) every frame with time on JuiceDirector's time
-- scale, until it returns false or `model` is gone.
local function run(model: Model, step: (number, number) -> boolean)
	local elapsed = 0
	local connection
	connection = RunService.Heartbeat:Connect(function(dt)
		if not model.Parent then
			connection:Disconnect()
			return
		end
		local scaled = dt * JuiceDirector.TimeScale()
		elapsed += scaled
		if not step(elapsed, scaled) then
			connection:Disconnect()
		end
	end)
end

-- Flashes the model `color`, fading out over `duration`, over any glow it
-- has (Tint).
function Effects.Flash(model: Model, color: Color3, duration: number)
	Tint.Flash(model, color, duration)
end

-- `count` particles of `color` bursting out from `position`.
function Effects.Burst(position: Vector3, color: Color3, count: number)
	local anchor = Instance.new("Attachment")
	anchor.WorldPosition = position
	anchor.Parent = Workspace.Terrain

	local timeScale = JuiceDirector.TimeScale()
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
	emitter.TimeScale = timeScale
	emitter.Enabled = false
	emitter.Parent = anchor
	emitter:Emit(count)

	task.delay(BURST_LIFETIME / timeScale, function()
		anchor:Destroy()
	end)
end

-- An explosion's fireball at `point`: a neon ball of `color` swelling to
-- `radius` as it fades over `duration` seconds, lighting what's around it,
-- with `particles` sparks bursting out. Shared by explosive shells
-- (Explosives) and enemy attacks that explode (Spokes' Explode style).
function Effects.Fireball(point: Vector3, radius: number, color: Color3, duration: number, particles: number)
	local ball = Instance.new("Part")
	ball.Name = "Fireball"
	ball.Shape = Enum.PartType.Ball
	ball.Anchored = true
	ball.CanCollide = false
	ball.CanQuery = false
	ball.CanTouch = false
	ball.CastShadow = false
	ball.Material = Enum.Material.Neon
	ball.Color = color
	ball.Transparency = 0.2
	ball.Size = Vector3.one
	ball.CFrame = CFrame.new(point)

	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = radius * 2
	light.Brightness = 4
	light.Parent = ball
	ball.Parent = WorldFilter.PropsFolder()

	local tweenInfo = TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(ball, tweenInfo, { Size = Vector3.one * radius * 2, Transparency = 1 }):Play()
	TweenService:Create(light, tweenInfo, { Brightness = 0 }):Play()
	task.delay(duration, function()
		ball:Destroy()
	end)
	Effects.Burst(point, color, particles)
end

-- The model swells, shrinks away and bursts into `count` particles at
-- `position`.
function Effects.DeathPop(model: Model, position: Vector3, color: Color3, count: number)
	if not model.Parent then
		return
	end
	Effects.Burst(position, color, count)

	local baseScale = model:GetScale()
	run(model, function(elapsed)
		local scale
		if elapsed < SWELL_TIME then
			scale = 1 + (SWELL_SCALE - 1) * (elapsed / SWELL_TIME)
		else
			local alpha = math.min(1, (elapsed - SWELL_TIME) / SHRINK_TIME)
			scale = SWELL_SCALE * (1 - alpha) + 0.01 * alpha
		end
		model:ScaleTo(baseScale * scale)
		return elapsed < SWELL_TIME + SHRINK_TIME
	end)
end

-- A copy of the model flies off away from `from`, tumbling, lands and sinks
-- into the ground (EncounterConfig.JUICE.FLING); the model itself is hidden,
-- so whoever owns it can still remove it as usual. `options` may set Speed,
-- Lift and Spin.
function Effects.Fling(model: Model, from: Vector3, color: Color3, options: { [string]: any }?)
	if not model.Parent then
		return
	end
	local speed = options and options.Speed or FLING.SPEED
	local lift = options and options.Lift or FLING.LIFT
	local spin = math.rad(options and options.Spin or FLING.SPIN)

	if not corpses or not corpses.Parent then
		local folder = Instance.new("Folder")
		folder.Name = "FlungCorpses"
		folder.Parent = Workspace
		corpses = folder
	end

	-- Frozen in the pose it died in: every part anchored where it is, and
	-- nothing left that would move or tint it.
	local corpse = model:Clone()
	for _, item in corpse:GetDescendants() do
		if item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
		elseif item:IsA("JointInstance") or item:IsA("WeldConstraint") or item:IsA("AnimationController") or item:IsA("Highlight") then
			item:Destroy()
		end
	end
	corpse.Parent = corpses
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			item.LocalTransparencyModifier = 1
		elseif item:IsA("Highlight") then
			item.Enabled = false
		end
	end

	local box, size = corpse:GetBoundingBox()
	local start = corpse:GetPivot()
	local pivotOffset = box:ToObjectSpace(start)
	local halfHeight = size.Y / 2

	local away = (box.Position - from) * Vector3.new(1, 0, 1)
	away = if away.Magnitude > 0.01 then away.Unit else Vector3.new(0, 0, -1)
	local velocity = away * speed + Vector3.yAxis * lift
	-- Tumbles backward, head over heels away from the killer.
	local axis = UP:Cross(away)

	local exclude = WorldFilter.Exclude({ corpses :: Instance, model.Parent :: Instance })
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude
	params.RespectCanCollide = true
	local hit = Workspace:Raycast(box.Position, Vector3.yAxis * -(halfHeight + 50), params)
	local groundY = if hit then hit.Position.Y else box.Position.Y - halfHeight

	Effects.Burst(box.Position, color, FLING.LAUNCH_PARTICLES)

	local parts = {}
	for _, part in corpse:GetDescendants() do
		if part:IsA("BasePart") then
			table.insert(parts, { Part = part, Transparency = part.Transparency })
		end
	end

	local landedAt: number? = nil
	local landedCFrame = box
	run(corpse, function(elapsed)
		if not landedAt then
			local t = math.min(elapsed, FLING.MAX_FLIGHT)
			local position = box.Position + velocity * t + Vector3.yAxis * (-0.5 * FLING.GRAVITY * t * t)
			local falling = velocity.Y - FLING.GRAVITY * t < 0
			local placed = CFrame.new(position) * CFrame.fromAxisAngle(axis, spin * t) * box.Rotation
			if (falling and position.Y - halfHeight <= groundY) or elapsed >= FLING.MAX_FLIGHT then
				if falling and position.Y - halfHeight <= groundY then
					placed = placed + Vector3.yAxis * (groundY + halfHeight - position.Y)
					Effects.Burst(Vector3.new(position.X, groundY, position.Z), FLING.DUST_COLOR, FLING.DUST_PARTICLES)
				end
				landedAt = elapsed
				landedCFrame = placed
			end
			corpse:PivotTo(placed * pivotOffset)
			return true
		end

		-- Sinks into the ground and fades.
		local alpha = math.min(1, (elapsed - landedAt) / FLING.SINK_TIME)
		corpse:PivotTo((landedCFrame - Vector3.yAxis * size.Y * alpha) * pivotOffset)
		for _, entry in parts do
			entry.Part.Transparency = entry.Transparency + (1 - entry.Transparency) * alpha
		end
		if alpha >= 1 then
			corpse:Destroy()
			return false
		end
		return true
	end)
end

return Effects
