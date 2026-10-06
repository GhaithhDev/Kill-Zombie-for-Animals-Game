-- The Laser Rifle's beam (FireModes/Beam), on every client that sees the gun:
-- a red beam with a white-hot core from its Muzzle, level along where the
-- character faces, to where Beam.EndOf says it stops (Range, or the first
-- wall), throwing sparks and light where it lands. Its width flickers. It
-- runs while ticks keep coming (Fired) and stops a moment after the last.
-- Meanwhile the gun's glowing part (its PointLight) burns brighter, and the
-- local gun plays Sound looped.
-- Params: Color (Color3), Width (studs), Part (the glowing part, default
-- "Emitter"), Sound (looped while the local gun fires), EndSound (as it
-- stops). Either sound may be { Path = name, StartAt = seconds } (see
-- JuiceDirector.PlaySound).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local BeamMode = require(ReplicatedStorage.Shared.Combat.FireModes.Beam)
local WeaponStats = require(ReplicatedStorage.Shared.Combat.WeaponStats)

local FLAT = Vector3.new(1, 0, 1)
local SPARK_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"
local CORE_COLOR = Color3.fromRGB(255, 225, 230)
-- After the last tick the beam stays this long: a little over one tick for
-- the local gun, more for another player's, whose ticks arrive over the
-- network unevenly.
local LOCAL_LINGER = 0.15
local REMOTE_LINGER = 0.3
-- The glowing part's light while firing, and the light where the beam lands.
local FIRING_BRIGHTNESS = 3
local SPOT_RANGE = 8
-- The beam's width each frame is its Width times between these.
local FLICKER_MIN, FLICKER_MAX = 0.8, 1.15

return function(ctx, params)
	local muzzle = ctx.Model:FindFirstChild("Muzzle", true)
	if not muzzle or not muzzle:IsA("Attachment") then
		warn(`LaserBeam: {ctx.Model.Name} has no Muzzle attachment`)
		return
	end
	local color = params.Color or Color3.fromRGB(255, 30, 60)
	local width = params.Width or 0.45
	local range = WeaponStats.Get(ctx.Weapon.Config, "Range", 1)
	local linger = if ctx.IsLocal then LOCAL_LINGER else REMOTE_LINGER
	local part = ctx.Model:FindFirstChild(params.Part or "Emitter", true)
	local partLight = part and part:FindFirstChildWhichIsA("PointLight")
	local restBrightness = if partLight then partLight.Brightness else 0

	-- Where the beam lands, in the world.
	local spot = ctx.Trove:Add(Instance.new("Attachment"))
	spot.Name = "LaserSpot"

	local function newBeam(name: string, beamColor: Color3, share: number, emission: number): Beam
		local made = Instance.new("Beam")
		made.Name = name
		made.Attachment0 = muzzle
		made.Attachment1 = spot
		made.Color = ColorSequence.new(beamColor)
		made.LightEmission = emission
		made.LightInfluence = 0
		made.Transparency = NumberSequence.new(0)
		made.Width0 = width * share
		made.Width1 = width * share
		made.FaceCamera = true
		made.Segments = 1
		made.Enabled = false
		made.Parent = spot
		return made
	end
	-- Half light-emitting, so the red stays red against a bright sky (fully,
	-- it washes out to pink); the core is fully, white-hot.
	local outer = newBeam("Laser", color, 1, 0.5)
	local core = newBeam("Core", CORE_COLOR, 0.35, 1)

	local sparks = Instance.new("ParticleEmitter")
	sparks.Name = "Sparks"
	sparks.Texture = SPARK_TEXTURE
	sparks.Color = ColorSequence.new(CORE_COLOR, color)
	sparks.LightEmission = 1
	sparks.LightInfluence = 0
	sparks.Size = NumberSequence.new(0.5, 0)
	sparks.Lifetime = NumberRange.new(0.2, 0.4)
	sparks.Rate = 90
	sparks.Speed = NumberRange.new(6, 12)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Drag = 3
	sparks.Acceleration = Vector3.new(0, -20, 0)
	sparks.Enabled = false
	sparks.Parent = spot

	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = SPOT_RANGE
	light.Shadows = false
	light.Enabled = false
	light.Parent = spot

	spot.Parent = Workspace.Terrain

	local active = false
	local activeUntil = 0
	local loop: Sound? = nil

	local function rootOf(): BasePart?
		return ctx.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	end

	-- The beam's end, level along where the character faces.
	local function place(root: BasePart)
		local look = root.CFrame.LookVector * FLAT
		look = if look.Magnitude > 0.01 then look.Unit else Vector3.new(0, 0, -1)
		spot.WorldPosition = BeamMode.EndOf(root.Position, muzzle.WorldPosition, look, range)
	end

	local function setOn(on: boolean)
		outer.Enabled = on
		core.Enabled = on
		sparks.Enabled = on
		light.Enabled = on
		if partLight then
			partLight.Brightness = if on then FIRING_BRIGHTNESS else restBrightness
		end
	end

	local function start(root: BasePart)
		active = true
		place(root)
		setOn(true)
		if ctx.IsLocal and params.Sound then
			loop = ctx.Director.PlaySound(params.Sound)
			if loop then
				loop.Looped = true
			end
		end
	end

	local function stop()
		active = false
		setOn(false)
		if loop then
			loop:Destroy()
			loop = nil
		end
		if ctx.IsLocal and params.EndSound then
			ctx.Director.PlaySound(params.EndSound)
		end
	end

	ctx.Trove:Connect(ctx.Events.Fired, function()
		activeUntil = os.clock() + linger
		local root = rootOf()
		if not active and root then
			start(root)
		end
	end)
	ctx.Trove:Connect(RunService.RenderStepped, function()
		if not active then
			return
		end
		local root = rootOf()
		if not root or os.clock() > activeUntil then
			stop()
			return
		end
		place(root)
		local flicker = width * (FLICKER_MIN + (FLICKER_MAX - FLICKER_MIN) * math.random())
		outer.Width0, outer.Width1 = flicker, flicker
		core.Width0, core.Width1 = flicker * 0.35, flicker * 0.35
		light.Brightness = 2 + math.random()
		sparks.TimeScale = ctx.Director.TimeScale()
	end)
	ctx.Trove:Add(function()
		if loop then
			loop:Destroy()
		end
		if partLight and partLight.Parent then
			partLight.Brightness = restBrightness
		end
	end)
end
