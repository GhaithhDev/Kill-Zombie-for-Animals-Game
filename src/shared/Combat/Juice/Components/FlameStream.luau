-- A Stream gun's spray (FireModes/Stream), on every client that sees the gun:
-- the Flamethrower's flames or the Freeze Gun's snow (Style). A jet from its
-- Muzzle, level along where the character faces, with a haze and specks
-- carried along. It reaches the end of the cone its ticks hit (the weapon's
-- Range, measured from the HumanoidRootPart) and spreads with its ConeAngle.
-- It runs while ticks keep coming (Fired) and stops a moment after the last;
-- what's already out carries on. A flickering light rides along the jet, and
-- the local gun plays Sound looped meanwhile.
-- Params: Style ("Fire", the default, or "Snow"), Sound (looped while the
-- local gun fires), EndSound (as it stops). Either sound may be
-- { Path = name, StartAt = seconds } (see JuiceDirector.PlaySound).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local WeaponStats = require(ReplicatedStorage.Shared.Combat.WeaponStats)

local FLAT = Vector3.new(1, 0, 1)
local FIRE_TEXTURE = "rbxasset://textures/particles/fire_main.dds"
local SMOKE_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"
local SPARK_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"
-- Seconds the jet's particles live, and their Drag (Roblox's: halvings of
-- their speed per second), which slows them so they billow out at the end of
-- the cone.
local JET_LIFETIME = 0.45
local JET_DRAG = 1.5
local HAZE_DRAG = 2.5
-- After the last tick the jet keeps coming this long: a little over one tick
-- for the local gun, more for another player's, whose ticks arrive over the
-- network unevenly.
local LOCAL_LINGER = 0.15
local REMOTE_LINGER = 0.3
-- A PointLight reaches no farther.
local MAX_LIGHT_RANGE = 60

-- How each style looks. Jet: the main spray; Core: the bright jet right out of
-- the nozzle (always fully light-emitting); Haze: what rolls off it; Specks:
-- what's carried out with it. Each gets the properties given here (its Name,
-- colours, light, Transparency, Size, Acceleration, and any Rate) over the
-- shared ones.
local STYLES = {
	-- Bright, and orange for most of its life: half light-emitting and unlit,
	-- so it stays fire-coloured against a bright sky and doesn't go brown. Dark
	-- smoke rising off the far end, sparks drifting up.
	Fire = {
		Light = Color3.fromRGB(255, 140, 50),
		Jet = {
			Name = "Flames",
			Texture = FIRE_TEXTURE,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 250, 210)),
				ColorSequenceKeypoint.new(0.3, Color3.fromRGB(255, 190, 60)),
				ColorSequenceKeypoint.new(0.65, Color3.fromRGB(255, 120, 30)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(200, 60, 15)),
			}),
			LightEmission = 0.6,
			LightInfluence = 0,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.1),
				NumberSequenceKeypoint.new(0.15, 0),
				NumberSequenceKeypoint.new(0.6, 0.15),
				NumberSequenceKeypoint.new(0.85, 0.6),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.6),
				NumberSequenceKeypoint.new(0.3, 1.8),
				NumberSequenceKeypoint.new(1, 3),
			}),
			Acceleration = Vector3.new(0, 2, 0),
		},
		Core = {
			Texture = FIRE_TEXTURE,
			Color = ColorSequence.new(Color3.fromRGB(255, 250, 220), Color3.fromRGB(255, 190, 80)),
		},
		Haze = {
			Name = "Smoke",
			Color = ColorSequence.new(Color3.fromRGB(75, 65, 60), Color3.fromRGB(40, 40, 40)),
			LightEmission = 0,
			LightInfluence = 1,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.3, 0.6),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Acceleration = Vector3.new(0, 5, 0),
		},
		Specks = {
			Name = "Embers",
			Color = ColorSequence.new(Color3.fromRGB(255, 220, 120), Color3.fromRGB(255, 110, 30)),
			LightEmission = 1,
			Size = NumberSequence.new(0.3, 0.1),
			Acceleration = Vector3.new(0, 6, 0),
		},
	},
	-- White to pale blue. The smoke texture rather than the fire one: fire_main
	-- goes dark brown when it isn't fully light-emitting, and white snow can't
	-- be, or it vanishes against the sky. Cold, so the frost mist and the
	-- flakes sink.
	Snow = {
		Light = Color3.fromRGB(130, 210, 255),
		Jet = {
			Name = "Snow",
			Texture = SMOKE_TEXTURE,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(250, 253, 255)),
				ColorSequenceKeypoint.new(0.4, Color3.fromRGB(215, 238, 255)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(170, 210, 255)),
			}),
			LightEmission = 0.35,
			LightInfluence = 0,
			-- Thinner than the flames: at their rate and opacity it's one white
			-- cloud with no jet to it.
			Rate = 120,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.4),
				NumberSequenceKeypoint.new(0.15, 0.15),
				NumberSequenceKeypoint.new(0.6, 0.3),
				NumberSequenceKeypoint.new(0.85, 0.65),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.6),
				NumberSequenceKeypoint.new(0.3, 2),
				NumberSequenceKeypoint.new(1, 3.4),
			}),
			Acceleration = Vector3.new(0, -2, 0),
		},
		Core = {
			Texture = FIRE_TEXTURE,
			Color = ColorSequence.new(Color3.fromRGB(230, 250, 255), Color3.fromRGB(140, 215, 255)),
		},
		Haze = {
			Name = "Frost",
			Color = ColorSequence.new(Color3.fromRGB(225, 245, 255), Color3.fromRGB(185, 220, 255)),
			LightEmission = 0.3,
			LightInfluence = 0,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.3, 0.55),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Acceleration = Vector3.new(0, -2, 0),
		},
		Specks = {
			Name = "Flakes",
			-- Blue enough to show against the white.
			Color = ColorSequence.new(Color3.fromRGB(200, 235, 255), Color3.fromRGB(150, 210, 255)),
			LightEmission = 0.5,
			Rate = 60,
			Size = NumberSequence.new(0.3, 0.15),
			Acceleration = Vector3.new(0, -5, 0),
		},
	},
}

-- The speed a particle with `drag` must leave at to cover `distance` studs
-- over `lifetime` seconds.
local function launchSpeed(distance: number, lifetime: number, drag: number): number
	local rate = drag * math.log(2)
	return distance * rate / (1 - math.exp(-rate * lifetime))
end

-- A ParticleEmitter, off, with `look` (a style's entry) over `base`.
local function emitter(parent: Instance, base: { [string]: any }, look: { [string]: any }): ParticleEmitter
	local made = Instance.new("ParticleEmitter")
	made.Enabled = false
	made.EmissionDirection = Enum.NormalId.Top
	made.Rotation = NumberRange.new(0, 360)
	for property, value in base do
		(made :: any)[property] = value
	end
	for property, value in look do
		(made :: any)[property] = value
	end
	made.Parent = parent
	return made
end

return function(ctx, params)
	local muzzle = ctx.Model:FindFirstChild("Muzzle", true)
	if not muzzle or not muzzle:IsA("Attachment") then
		warn(`FlameStream: {ctx.Model.Name} has no Muzzle attachment`)
		return
	end
	local style = STYLES[params.Style or "Fire"]
	if not style then
		warn(`FlameStream: no style {params.Style} ({ctx.Model.Name})`)
		return
	end
	local range = WeaponStats.Get(ctx.Weapon.Config, "Range", 1)
	local coneAngle = ctx.Weapon.Config.ConeAngle or 20
	local linger = if ctx.IsLocal then LOCAL_LINGER else REMOTE_LINGER

	-- In the world rather than on the gun, so the jet stays level whatever
	-- the hold pose does to the gun, and what's already out doesn't swing
	-- with it.
	local nozzle = ctx.Trove:Add(Instance.new("Attachment"))
	nozzle.Name = "FlameStream"
	local glow = ctx.Trove:Add(Instance.new("Attachment"))
	glow.Name = "FlameGlow"

	local light = Instance.new("PointLight")
	light.Color = style.Light
	light.Shadows = false
	light.Enabled = false
	light.Parent = glow

	-- Wide across, flat up and down: the cone it hits is flat. On this
	-- attachment (+Y forward, +Z up) SpreadAngle's X fans it up and down and
	-- its Y across.
	local spread = Vector2.new(coneAngle * 0.25, coneAngle * 0.9)
	local jet = emitter(nozzle, {
		Lifetime = NumberRange.new(JET_LIFETIME * 0.85, JET_LIFETIME),
		Rate = 200,
		SpreadAngle = spread,
		RotSpeed = NumberRange.new(-120, 120),
		Drag = JET_DRAG,
	}, style.Jet)
	local core = emitter(nozzle, {
		Name = "Core",
		LightEmission = 1,
		LightInfluence = 0,
		Transparency = NumberSequence.new(0.1, 1),
		Size = NumberSequence.new(0.5, 1.6),
		Lifetime = NumberRange.new(0.12, 0.18),
		Rate = 120,
		SpreadAngle = Vector2.new(4, 4),
		Drag = JET_DRAG,
	}, style.Core)
	local haze = emitter(nozzle, {
		Texture = SMOKE_TEXTURE,
		Size = NumberSequence.new(1, 5),
		Lifetime = NumberRange.new(0.9, 1.2),
		Rate = 15,
		SpreadAngle = spread,
		RotSpeed = NumberRange.new(-40, 40),
		Drag = HAZE_DRAG,
	}, style.Haze)
	local specks = emitter(nozzle, {
		Texture = SPARK_TEXTURE,
		LightInfluence = 0,
		Transparency = NumberSequence.new(0, 1),
		Lifetime = NumberRange.new(0.5, 0.8),
		Rate = 40,
		SpreadAngle = spread,
		Drag = JET_DRAG,
	}, style.Specks)

	nozzle.Parent = Workspace.Terrain
	glow.Parent = Workspace.Terrain

	local emitters = { jet, core, haze, specks }
	local active = false
	local activeUntil = 0
	local length = range
	local loop: Sound? = nil

	local function rootOf(): BasePart?
		return ctx.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	end

	-- The jet at the nozzle, level along where the character faces.
	local function place(root: BasePart)
		local look = root.CFrame.LookVector * FLAT
		look = if look.Magnitude > 0.01 then look.Unit else Vector3.new(0, 0, -1)
		local origin = muzzle.WorldPosition
		-- Its +Y (the emitters' Top) forward.
		nozzle.WorldCFrame = CFrame.fromMatrix(origin, look:Cross(Vector3.yAxis), look)
		glow.WorldPosition = origin + look * (length / 2)
	end

	local function start(root: BasePart)
		active = true
		-- The cone is measured from the root, and the nozzle is already a way
		-- along it.
		local ahead = ((muzzle.WorldPosition - root.Position) * FLAT).Magnitude
		length = math.max(range - ahead, 4)
		local speed = launchSpeed(length, JET_LIFETIME, JET_DRAG)
		jet.Speed = NumberRange.new(speed * 0.85, speed)
		core.Speed = NumberRange.new(speed * 0.9, speed)
		haze.Speed = NumberRange.new(speed * 0.5, speed * 0.6)
		specks.Speed = NumberRange.new(speed * 0.5, speed * 0.8)
		light.Range = math.min(length, MAX_LIGHT_RANGE)
		place(root)
		for _, each in emitters do
			each.Enabled = true
		end
		light.Enabled = true
		if ctx.IsLocal and params.Sound then
			loop = ctx.Director.PlaySound(params.Sound)
			if loop then
				loop.Looped = true
			end
		end
	end

	local function stop()
		active = false
		for _, each in emitters do
			each.Enabled = false
		end
		light.Enabled = false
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
		light.Brightness = 2 + math.random()
		local timeScale = ctx.Director.TimeScale()
		for _, each in emitters do
			each.TimeScale = timeScale
		end
	end)
	ctx.Trove:Add(function()
		if loop then
			loop:Destroy()
		end
	end)
end
