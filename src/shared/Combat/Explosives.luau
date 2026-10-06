--[[
	Explosives

	Flies Explosive guns' shells on the client (FireModes/Explosive) and bursts
	them. A shell is aimed at a Landing point on the ground and flies there on
	a set path (Plan): lobbed when it has Gravity, taking its distance across
	the ground over Speed (at least EXPLOSIVE.MIN_ARC_TIME), or straight at
	Speed. It bursts at the first thing it touches on the way:
	  - an enemy: the active context's hittable parts (ContextRouter), swept
	    with a sphere of HitRadius
	  - the world: any part that collides and can be queried, or terrain,
	    along a thin ray. Characters are ignored, and so are invisible parts.
	or at its Landing point if nothing gets in the way. Every client that
	draws the shot draws the burst; only the shooter's (OnBlast) decides what
	it hurt.

	A shell is a copy of its Template (a part of the gun's model, like the
	Grenade Launcher's grenade) flying front first, or a small neon ball. The
	Template's ParticleEmitters and Trails (the Rocket Launcher's smoke), off
	on the gun, run while the copy flies; when it bursts they stop, and the
	hidden copy stays until what they left has faded. The shooter's own shells
	put a ring on the ground where they'll land (ShowRing), as wide as the
	blast.

	Hit-stop (JuiceDirector.Frozen) holds shells in the air, and slow motion
	(JuiceDirector.TimeScale) slows them, like Projectiles.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)

local ContextRouter = require(script.Parent.ContextRouter)
local Effects = require(script.Parent.Juice.Effects)
local JuiceDirector = require(script.Parent.Juice.JuiceDirector)

local EXPLOSIVE = CombatConfig.EXPLOSIVE
local FLAT = Vector3.new(1, 0, 1)
-- How far past an invisible part a ray moves before looking again, and how
-- many looks one ray may take.
local SKIP_DISTANCE = 0.05
local MAX_WORLD_CASTS = 8
-- A world part at least this transparent (an invisible wall) doesn't stop a
-- shell.
local INVISIBLE = 0.9
-- Studs above a point the ground is looked for from, and below it.
local GROUND_PROBE_UP = 12
local GROUND_PROBE_DOWN = 60
-- Turns a CFrame.lookAt so a template's +Y points along it and its +Z up.
local TEMPLATE_TURN = CFrame.Angles(-math.pi / 2, 0, 0)
-- A shell without a Template: a neon ball this many times its Width across.
local BALL_SCALE = 3
local BURST_PARTICLES = 24
-- The ring floats this far above the ground so it isn't lost in it.
local RING_LIFT = 0.06

export type Spec = {
	Origin: Vector3,
	Landing: Vector3,
	-- Studs per second: across the ground for a lob, along its path otherwise.
	Speed: number,
	-- Studs per second squared; 0 flies straight.
	Gravity: number,
	HitRadius: number,
	BlastRadius: number,
	Template: BasePart?,
	-- The neon ball without a Template.
	Width: number,
	Color: Color3,
	ShowRing: boolean,
	-- Gets the point it burst at (the shooter's own shell).
	OnBlast: ((Vector3) -> ())?,
}

type Shell = {
	Spec: Spec,
	Part: BasePart,
	Ring: BasePart?,
	-- Its velocity as it leaves, and how long it takes to its Landing.
	Velocity: Vector3,
	Duration: number,
	Elapsed: number,
	Position: Vector3,
}

local Explosives = {}

local active: { Shell } = {}
local folder: Folder? = nil
local connection: RBXScriptConnection? = nil
local lastSoundAt = -math.huge

local castParams = RaycastParams.new()
castParams.FilterType = Enum.RaycastFilterType.Include
-- The world: everything but the hittable parts (castParams' job), characters
-- and these effects.
local worldParams = RaycastParams.new()
worldParams.FilterType = Enum.RaycastFilterType.Exclude
worldParams.RespectCanCollide = true
worldParams.IgnoreWater = true

local function getFolder(): Folder
	if not folder or not folder.Parent then
		folder = Instance.new("Folder")
		folder.Name = "Explosives"
		folder.Parent = Workspace
	end
	return folder :: Folder
end

local function refreshWorldFilter()
	local exclude = table.clone(ContextRouter.GetHittable())
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	table.insert(exclude, getFolder())
	worldParams.FilterDescendantsInstances = exclude
end

-- How far along `travel` from `from` the world stops a shell, if it does.
local function worldStop(from: Vector3, travel: Vector3): number?
	local covered = 0
	for _ = 1, MAX_WORLD_CASTS do
		local result = Workspace:Raycast(from, travel, worldParams)
		if not result then
			return nil
		end
		local part = result.Instance
		if part:IsA("Terrain") or (part :: BasePart).Transparency < INVISIBLE then
			return covered + result.Distance
		end
		-- An invisible wall: on past it.
		local past = result.Distance + SKIP_DISTANCE
		if past >= travel.Magnitude then
			return nil
		end
		covered += past
		from += travel.Unit * past
		travel = travel.Unit * (travel.Magnitude - past)
	end
	return nil
end

-- Where the ground is under `point`, or `point` itself if there's none.
function Explosives.GroundUnder(point: Vector3): Vector3
	refreshWorldFilter()
	local from = point + Vector3.yAxis * GROUND_PROBE_UP
	local distance = worldStop(from, Vector3.yAxis * -(GROUND_PROBE_UP + GROUND_PROBE_DOWN))
	return if distance then from - Vector3.yAxis * distance else point
end

-- How long a shell takes from `origin` to `landing`, and its velocity as it
-- leaves.
function Explosives.Plan(origin: Vector3, landing: Vector3, speed: number, gravity: number): (number, Vector3)
	local delta = landing - origin
	if gravity > 0 then
		local time = math.max(EXPLOSIVE.MIN_ARC_TIME, (delta * FLAT).Magnitude / speed)
		return time, delta / time + Vector3.yAxis * (0.5 * gravity * time)
	end
	local distance = delta.Magnitude
	if distance < 1e-3 then
		return 0, Vector3.zero
	end
	return distance / speed, delta / distance * speed
end

local function positionAt(shell: Shell, t: number): Vector3
	return shell.Spec.Origin + shell.Velocity * t - Vector3.yAxis * (0.5 * shell.Spec.Gravity * t * t)
end

local function draw(shell: Shell)
	local part = shell.Part
	if not shell.Spec.Template then
		part.CFrame = CFrame.new(shell.Position)
		return
	end
	local heading = shell.Velocity - Vector3.yAxis * (shell.Spec.Gravity * shell.Elapsed)
	if heading.Magnitude < 1e-3 then
		return
	end
	heading = heading.Unit
	local center = shell.Position - heading * (part.Size.Y / 2)
	part.CFrame = CFrame.lookAt(center, center + heading) * TEMPLATE_TURN
end

local function newPart(spec: Spec): BasePart
	local template = spec.Template
	if template then
		local part = template:Clone()
		-- Free of the joints that held it to the gun.
		for _, item in part:GetDescendants() do
			if item:IsA("JointInstance") or item:IsA("WeldConstraint") or item:IsA("Constraint") then
				item:Destroy()
			end
		end
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		for _, item in part:GetDescendants() do
			if item:IsA("ParticleEmitter") or item:IsA("Trail") then
				item.Enabled = true
			end
		end
		return part
	end
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Ball
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = spec.Color
	part.Size = Vector3.one * spec.Width * BALL_SCALE
	return part
end

-- A ring on the ground at the shell's Landing, as wide as its blast.
local function newRing(spec: Spec): BasePart
	local holder = Instance.new("Part")
	holder.Name = "LandingRing"
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Transparency = 1
	holder.Size = Vector3.one * 0.2
	holder.CFrame = CFrame.new(spec.Landing + Vector3.yAxis * RING_LIFT)

	local ring = Instance.new("CylinderHandleAdornment")
	ring.Adornee = holder
	-- A cylinder's height runs along its Z: stood on end, it lies flat.
	ring.CFrame = CFrame.Angles(math.pi / 2, 0, 0)
	ring.Height = 0.05
	ring.Radius = spec.BlastRadius
	ring.InnerRadius = math.max(spec.BlastRadius - EXPLOSIVE.RING_WIDTH, 0)
	ring.Color3 = EXPLOSIVE.RING_COLOR
	ring.Transparency = EXPLOSIVE.RING_TRANSPARENCY
	ring.Parent = holder
	holder.Parent = getFolder()
	return holder
end

-- The burst: a fireball swelling to the blast's size as it fades, sparks and
-- its sound.
local function burst(point: Vector3, radius: number)
	local ball = Instance.new("Part")
	ball.Shape = Enum.PartType.Ball
	ball.Anchored = true
	ball.CanCollide = false
	ball.CanQuery = false
	ball.CanTouch = false
	ball.CastShadow = false
	ball.Material = Enum.Material.Neon
	ball.Color = EXPLOSIVE.BLAST_COLOR
	ball.Transparency = 0.2
	ball.Size = Vector3.one
	ball.CFrame = CFrame.new(point)

	local light = Instance.new("PointLight")
	light.Color = EXPLOSIVE.BLAST_COLOR
	light.Range = radius * 2
	light.Brightness = 4
	light.Parent = ball
	ball.Parent = getFolder()

	local tweenInfo = TweenInfo.new(EXPLOSIVE.BLAST_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(ball, tweenInfo, { Size = Vector3.one * radius * 2, Transparency = 1 }):Play()
	TweenService:Create(light, tweenInfo, { Brightness = 0 }):Play()
	task.delay(EXPLOSIVE.BLAST_TIME, function()
		ball:Destroy()
	end)

	Effects.Burst(point, EXPLOSIVE.BLAST_COLOR, BURST_PARTICLES)
	if os.clock() - lastSoundAt >= EXPLOSIVE.BLAST_SOUND_GAP then
		lastSoundAt = os.clock()
		JuiceDirector.PlaySound(EXPLOSIVE.BLAST_SOUND)
	end
end

-- A shell that's burst: gone, but its smoke stays in the air to fade, so its
-- effects stop and it hides until the longest-lived of what they left is gone.
local function retire(part: BasePart)
	local linger = 0
	for _, item in part:GetDescendants() do
		if item:IsA("ParticleEmitter") then
			item.Enabled = false
			linger = math.max(linger, item.Lifetime.Max)
		elseif item:IsA("Trail") then
			item.Enabled = false
			linger = math.max(linger, item.Lifetime)
		end
	end
	if linger <= 0 then
		part:Destroy()
		return
	end
	part.Transparency = 1
	task.delay(linger, function()
		part:Destroy()
	end)
end

local function detonate(index: number, point: Vector3)
	local shell = active[index]
	retire(shell.Part)
	if shell.Ring then
		shell.Ring:Destroy()
	end
	active[index] = active[#active]
	active[#active] = nil

	burst(point, shell.Spec.BlastRadius)
	if shell.Spec.OnBlast then
		shell.Spec.OnBlast(point)
	end
end

-- Where along `travel` from `from` a shell first touches an enemy or the
-- world, if it does.
local function firstContact(from: Vector3, travel: Vector3, radius: number): Vector3?
	if travel.Magnitude < 1e-4 then
		return nil
	end
	local distance = worldStop(from, travel)
	local result = Workspace:Spherecast(from, radius, travel, castParams)
	if result and (not distance or result.Distance < distance) then
		distance = result.Distance
	end
	return if distance then from + travel.Unit * distance else nil
end

local function step(dt: number)
	if JuiceDirector.IsFrozen() then
		return
	end
	dt *= JuiceDirector.TimeScale()
	castParams.FilterDescendantsInstances = ContextRouter.GetHittable()
	refreshWorldFilter()

	for index = #active, 1, -1 do
		local shell = active[index]
		local spec = shell.Spec
		local t = math.min(shell.Elapsed + dt, shell.Duration)
		local arrived = t >= shell.Duration
		local nextPosition = if arrived then spec.Landing else positionAt(shell, t)
		local contact = firstContact(shell.Position, nextPosition - shell.Position, spec.HitRadius)
		if contact then
			detonate(index, contact)
		elseif arrived then
			detonate(index, spec.Landing)
		else
			shell.Elapsed = t
			shell.Position = nextPosition
			draw(shell)
		end
	end

	if #active == 0 and connection then
		connection:Disconnect()
		connection = nil
	end
end

function Explosives.Fire(spec: Spec)
	local duration, velocity = Explosives.Plan(spec.Origin, spec.Landing, spec.Speed, spec.Gravity)
	local shell: Shell = {
		Spec = spec,
		Part = newPart(spec),
		Ring = if spec.ShowRing then newRing(spec) else nil,
		Velocity = velocity,
		Duration = duration,
		Elapsed = 0,
		Position = spec.Origin,
	}
	draw(shell)
	shell.Part.Parent = getFolder()
	table.insert(active, shell)

	if not connection then
		connection = RunService.Heartbeat:Connect(step)
	end
end

return Explosives
