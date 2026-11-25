--[[
	CagesController

	The cage reward, all on this client. When the server says the local player
	cleared an area (Cages.Dropped, from CageService), CagesConfig.CAGE_COUNT
	cages drop from the sky into the middle of the area, facing the player,
	each with its animal standing inside and its name, rarity and income over
	it, while the camera looks up and follows them down. The middle, not in
	front of the player: someone at the edge looking out would get cages
	behind the area's wall, out of reach. The drop waits CUTSCENE.START_DELAY
	first, so the clear's slow motion and banner play out. Main.CageSkip asks
	for any press to skip the camera's part (the cages land at once); with the
	CageCutscene setting off there's no camera at all, just a short fall onto
	the same spots. Each cage's
	OpenPrompt (authored on Assets.Cage) opens it: the other cages shrink away,
	the picked one builds up to the reveal for longer the rarer its animal
	(CagesConfig.REVEAL: it glows the rarity's color and shakes to a quickening
	beat, the camera pushes in, a beam of light rises for the rarest), then
	pops up a little bigger and its parts burst outward, and the animal spins,
	glowing its rarity's color, then pops up and homes into the player like
	the kill orbs (Juice/Homing), following them if they move.

	The other cages (CagesConfig.REST): after the pick they wait in place
	until the server says what becomes of them (Cages.Rest). "Offer": they
	lock (a gold glow that pulses, a padlock over each, the RestCagesOffer
	billboard with what's inside and a countdown) and their "Open the rest"
	prompts sell them all at once (Cages.BuyRest); unbought they shrink away when it runs out.
	"Open" (the offer bought): once the picked
	cage's reveal is over they open one after another, each with a shorter
	reveal. "None", or no answer in time: they shrink away as before.

	The server already decided what's in every cage; the pick is the only thing
	sent back, and the server grants the animal once it has reached the player
	(CagesConfig.GetOpenTime). Everything here is local, so nobody else sees
	these cages. If the run ends with them unopened, the server opens one for
	the player and Cages.Removed takes them down.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local ClaimShowcaseConfig = require(ReplicatedStorage.Shared.Configs.ClaimShowcaseConfig)
local CagesConfig = require(ReplicatedStorage.Shared.Configs.CagesConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local AnimalStatsGui = require(ReplicatedStorage.Shared.Packages.AnimalStatsGui)
local MovementLock = require(ReplicatedStorage.Shared.Packages.MovementLock)
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local ScriptedCamera = require(ReplicatedStorage.Shared.Packages.ScriptedCamera)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Combat
local Effects = require(ReplicatedStorage.Shared.Combat.Juice.Effects)
local Homing = require(ReplicatedStorage.Shared.Combat.Juice.Homing)
local GroundLift = require(ReplicatedStorage.Shared.Combat.EnemyAttacks.Common.GroundLift)
local JuiceDirector = require(ReplicatedStorage.Shared.Combat.Juice.JuiceDirector)
local Tint = require(ReplicatedStorage.Shared.Combat.Juice.Tint)

--//Controllers
local ClaimShowcaseController = require(script.Parent.Parent.UI.ClaimShowcaseController)
local NotificationController = require(script.Parent.Parent.UI.NotificationController)
local PressPrompt = require(script.Parent.Parent.UI.PressPrompt)
local SettingsClient = require(script.Parent.Parent.Settings.SettingsClient)
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local localPlayer = Players.LocalPlayer

local CUTSCENE = CagesConfig.CUTSCENE
local OPEN = CagesConfig.OPEN
local REVEAL = CagesConfig.REVEAL
local REST = CagesConfig.REST
local CAMERA_STEP = "CageCutsceneCamera"
-- The SettingsConfig key that turns the camera's part of the drop off.
local CUTSCENE_SETTING = "CageCutscene"
-- Bounce Out easing first touches down at this point of its curve.
local FIRST_BOUNCE = 1 / 2.75
-- How far above and below the area's floor a cage looks for the ground, so it
-- lands on the floor rather than on top of a prop.
local GROUND_PROBE = 4
local FLAT = Vector3.new(1, 0, 1)
-- A bounding box's eight corners, as fractions of its size from its centre.
local BOX_CORNERS = {}
for _, x in { -0.5, 0.5 } do
	for _, y in { -0.5, 0.5 } do
		for _, z in { -0.5, 0.5 } do
			table.insert(BOX_CORNERS, Vector3.new(x, y, z))
		end
	end
end

type Shown = { Animal: string, Size: string, MoneyPerSecond: number }
type Drop = {
	Info: Shown,
	Cage: Model,
	Animal: Model,
	Prompt: ProximityPrompt?,
	-- Where the cage's bottom centre rests, facing the player.
	Rest: CFrame,
	-- Each model's pivot relative to Rest.
	CageOffset: CFrame,
	AnimalOffset: CFrame,
	Landed: boolean,
	-- One of the rest, waiting or for sale after the pick.
	Locked: boolean?,
}

-- The cages not picked, from the pick until they're opened or gone.
type Rest = {
	Id: string,
	Session: number,
	Drops: { Drop },
	-- The server's answer (Cages.Rest): "Offer", "Open" or "None".
	Mode: string?,
	EndsAt: number?,
	PickedDone: boolean,
	Finished: boolean,
	Parts: { Instance },
}

local CagesController = {}

local session = 0
-- The id of the cages on show (Cages.Dropped), so Cages.Removed takes down
-- only those.
local shownId: string? = nil
local folder: Folder? = nil
local drops: { Drop } = {}
local cameraTarget: CFrame? = nil
local rest: Rest? = nil
-- What each drop's cages held, by id, for a rest bought after they're gone.
local restInfos: { [string]: { Shown } } = {}

local fill = TextTemplate.Fill

-- Defined below layOut, which calls it.
local placeLabel: (drop: Drop, inCage: boolean) -> ()

local skipPrompt = PressPrompt.new({
	Text = CUTSCENE.SKIP_TEXT,
	TouchText = CUTSCENE.SKIP_TEXT_TOUCH,
	FadeTime = CUTSCENE.SKIP_FADE_TIME,
	PulseSpeed = CUTSCENE.SKIP_PULSE_SPEED,
	PulseSize = CUTSCENE.SKIP_PULSE_SIZE,
	Sound = CUTSCENE.SKIP_SOUND,
})

-- A name or "Folder/Name" path under SoundService.SFX.
local function playSound(name: string)
	SoundController.PlayLocalSound(name)
end

local function eased(alpha: number, style: Enum.EasingStyle, direction: Enum.EasingDirection?): number
	return TweenService:GetValue(alpha, style, direction or Enum.EasingDirection.Out)
end

-- Calls step(alpha) every frame for `duration` seconds, alpha 0 to 1, and
-- returns once it has run with 1. Stops early (returning false) if a newer
-- drop has replaced this one, or `stop` says so (a skip).
local function animate(mySession: number, duration: number, step: (number) -> (), stop: (() -> boolean)?): boolean
	local start = os.clock()
	while true do
		if session ~= mySession or (stop and stop()) then
			return false
		end
		local alpha = if duration > 0 then math.min(1, (os.clock() - start) / duration) else 1
		step(alpha)
		if alpha >= 1 then
			return true
		end
		RunService.RenderStepped:Wait()
	end
end

local function livingRoot(): BasePart?
	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function prepare(model: Model)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
		end
	end
end

-- The model's bottom centre, as a CFrame facing the way its pivot faces.
local function bottomOf(model: Model): CFrame
	local box, size = model:GetBoundingBox()
	return box * CFrame.new(0, -size.Y / 2, 0)
end

------------------------------------------------------------------------
-- Movement and camera
------------------------------------------------------------------------

local function lockMovement()
	MovementLock.Lock(CAMERA_STEP)
end

local function unlockMovement()
	MovementLock.Unlock(CAMERA_STEP)
end

-- The cutscene writes cameraTarget; ScriptedCamera puts it on the camera.
local function takeCamera()
	cameraTarget = Workspace.CurrentCamera.CFrame
	ScriptedCamera.Bind(CAMERA_STEP, function()
		return cameraTarget
	end)
end

local function releaseCamera()
	ScriptedCamera.Unbind(CAMERA_STEP)
	cameraTarget = nil
end

------------------------------------------------------------------------
-- Building
------------------------------------------------------------------------

local function clear()
	session += 1
	rest = nil
	skipPrompt:Hide()
	if cameraTarget then
		releaseCamera()
	end
	unlockMovement()
	if folder then
		folder:Destroy()
		folder = nil
	end
	table.clear(drops)
end

local function build(info: Shown, parent: Instance): Drop?
	local animalTemplate = ReplicatedStorage.Shared.Assets.Animals:FindFirstChild(info.Animal)
	local cageTemplate = ReplicatedStorage.Shared.Assets:FindFirstChild("Cage")
	if not (animalTemplate and animalTemplate:IsA("Model") and cageTemplate and cageTemplate:IsA("Model")) then
		warn(`CagesController: missing model for {info.Animal} or Assets.Cage`)
		return nil
	end

	local animal = animalTemplate:Clone()
	prepare(animal)
	animal:ScaleTo(AnimalsConfig.GetModelScale(info.Animal, info.Size))
	local humanoid = animal:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
	animal:SetAttribute("MoneyPerSecond", info.MoneyPerSecond)

	local cage = cageTemplate:Clone()
	prepare(cage)
	local _, animalSize = animal:GetBoundingBox()
	local _, cageSize = cage:GetBoundingBox()
	cage:ScaleTo(cage:GetScale() * CagesConfig.CageScaleFor(animalSize, cageSize))

	cage.Parent = parent
	animal.Parent = parent

	return {
		Info = info,
		Cage = cage,
		Animal = animal,
		Prompt = cage:FindFirstChild("OpenPrompt", true) :: ProximityPrompt?,
		Rest = CFrame.new(),
		CageOffset = CFrame.new(),
		AnimalOffset = CFrame.new(),
		Landed = false,
	}
end

-- Grows the label with the animal's size (LABEL.SIZE_SCALES). It's attached
-- after the animal was scaled, so ScaleTo never scaled it.
local function sizeLabel(root: Part, size: string)
	local billboard = root:FindFirstChildOfClass("BillboardGui")
	local scale = CagesConfig.LABEL.SIZE_SCALES[size] or 1
	if billboard and scale ~= 1 then
		local current = billboard.Size
		billboard.Size = UDim2.new(current.X.Scale * scale, current.X.Offset, current.Y.Scale * scale, current.Y.Offset)
	end
end

-- Lines the cages up side by side across `spot` (the middle of the area's
-- floor), standing on the ground and facing the player, and works out where
-- each model sits relative to its spot. Returns the flat direction from the
-- player to the cages.
local function layOut(root: BasePart, spot: Vector3?): Vector3
	local centre = spot or root.Position
	local forward = (centre - root.Position) * FLAT
	if forward.Magnitude < 0.01 then
		-- Standing on the spot: line them up across where the player looks.
		forward = root.CFrame.LookVector * FLAT
	end
	if forward.Magnitude < 0.01 then
		forward = Vector3.new(0, 0, -1)
	end
	forward = forward.Unit
	local right = forward:Cross(Vector3.yAxis)

	local widths = {}
	local total = 0
	for i, drop in drops do
		local _, size = drop.Cage:GetBoundingBox()
		widths[i] = math.max(size.X, size.Z)
		total += widths[i]
	end
	total += CagesConfig.SPACING * (#drops - 1)

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = { folder :: Instance }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	params.FilterDescendantsInstances = exclude

	local cursor = -total / 2
	for i, drop in drops do
		local along = cursor + widths[i] / 2
		cursor += widths[i] + CagesConfig.SPACING
		local position = centre + right * along
		local hit = Workspace:Raycast(position + Vector3.yAxis * GROUND_PROBE, Vector3.yAxis * -GROUND_PROBE * 2, params)
		local ground = if hit then hit.Position else position
		-- On the highest ground under the whole cage, so one standing half on
		-- the path down the area's middle isn't sunk into it.
		local footprint = GroundLift.Rectangle(ground, forward, widths[i], widths[i])
		ground += Vector3.yAxis * GroundLift.Over(footprint, ground.Y)
		local facing = Vector3.new(root.Position.X, ground.Y, root.Position.Z)
		drop.Rest = if (facing - ground).Magnitude > 0.01 then CFrame.lookAt(ground, facing) else CFrame.new(ground)

		-- Cage on its spot, then the animal standing on the cage's floor.
		local cageBottom = bottomOf(drop.Cage)
		drop.Cage:PivotTo(drop.Rest * cageBottom:ToObjectSpace(drop.Cage:GetPivot()))
		local floorPart = drop.Cage:FindFirstChild("Bottom") :: BasePart?
		local floorTop = if floorPart then floorPart.Position.Y + floorPart.Size.Y / 2 else drop.Rest.Y
		local animalBottom = bottomOf(drop.Animal)
		local animalRest = drop.Rest.Rotation + Vector3.new(drop.Rest.X, floorTop, drop.Rest.Z)
		drop.Animal:PivotTo(animalRest * animalBottom:ToObjectSpace(drop.Animal:GetPivot()))

		drop.CageOffset = drop.Rest:ToObjectSpace(drop.Cage:GetPivot())
		drop.AnimalOffset = drop.Rest:ToObjectSpace(drop.Animal:GetPivot())

		-- The label rides on the animal through the burst and the spin, until it
		-- flies to the player; placeLabel puts it above its head, or above the
		-- roof when it wouldn't fit under it.
		local animalAnchor = drop.Animal.PrimaryPart or drop.Animal:FindFirstChildWhichIsA("BasePart", true)
		local labelRoot = AnimalStatsGui.Attach(drop.Animal, drop.Info.Animal, drop.Info.Size, drop.Animal, animalAnchor)
		sizeLabel(labelRoot, drop.Info.Size)
		placeLabel(drop, true)
	end
	return forward
end

-- Lifts the animal's label (its billboard sits on the StatsGuiRoot at the top
-- of the animal) so the whole label clears the animal's head by LABEL.GAP, and
-- while `inCage`, the roof too: when the label wouldn't fit between the head
-- and the roof, it goes LABEL.GAP above the roof instead.
placeLabel = function(drop: Drop, inCage: boolean)
	local root = drop.Animal:FindFirstChild("StatsGuiRoot", true)
	local billboard = root and root:FindFirstChildOfClass("BillboardGui")
	if not (root and root:IsA("BasePart") and billboard) then
		return
	end
	local half = billboard.Size.Y.Scale / 2
	local head = root.Position.Y
	local lift = CagesConfig.LABEL.GAP + half
	if inCage then
		local roof = drop.Cage:FindFirstChild("Top")
		local roofBottom, roofTop
		if roof and roof:IsA("BasePart") then
			roofBottom, roofTop = roof.Position.Y - roof.Size.Y / 2, roof.Position.Y + roof.Size.Y / 2
		else
			local box, size = drop.Cage:GetBoundingBox()
			roofBottom, roofTop = box.Y + size.Y / 2, box.Y + size.Y / 2
		end
		if head + lift + half + CagesConfig.LABEL.GAP > roofBottom then
			lift = roofTop - head + CagesConfig.LABEL.GAP + half
		end
	end
	billboard.StudsOffsetWorldSpace = Vector3.new(0, lift, 0)
end

-- Where the cutscene camera sits: on the player's side of the cages (`forward`
-- points from the player to them), `centre` being the middle of their spots.
-- Further back for big cages, so it's never inside one and the whole row and
-- the tallest cage fit in view, and short of any wall in the way (see
-- CUTSCENE.CAMERA_MIN_DISTANCE). Measures the cages, so they must be on their
-- spots.
local function cameraSpot(centre: Vector3, forward: Vector3): Vector3
	local right = forward:Cross(Vector3.yAxis)
	-- From the middle: the row's half-width, how far the cages reach toward the
	-- camera, and how tall the tallest one stands.
	local halfWidth, reach, height = 0, 0, 0
	for _, drop in drops do
		for _, model in { drop.Cage, drop.Animal } do
			local box, size = model:GetBoundingBox()
			for _, corner in BOX_CORNERS do
				local offset = box * (size * corner) - centre
				halfWidth = math.max(halfWidth, math.abs(offset:Dot(right)))
				reach = math.max(reach, -offset:Dot(forward))
				height = math.max(height, offset.Y)
			end
		end
	end

	local camera = Workspace.CurrentCamera
	local tanVertical = math.tan(math.rad(camera.FieldOfView) / 2)
	local aspect = camera.ViewportSize.X / math.max(camera.ViewportSize.Y, 1)
	local distance = math.max(
		CUTSCENE.CAMERA_MIN_DISTANCE,
		reach + CUTSCENE.CAMERA_CLEARANCE,
		halfWidth * CUTSCENE.FRAME_MARGIN / (tanVertical * aspect),
		-- The view ends aimed at the cages' feet, so a cage fills its top half.
		height * CUTSCENE.FRAME_MARGIN / tanVertical
	)
	local rise = CUTSCENE.CAMERA_UP * distance / CUTSCENE.CAMERA_MIN_DISTANCE
	local spot = centre - forward * distance + Vector3.yAxis * rise

	-- Short of any wall between the cages and the spot.
	local exclude = { folder :: Instance }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude
	params.RespectCanCollide = true
	local from = centre + Vector3.yAxis * rise
	local hit = Workspace:Raycast(from, spot - from, params)
	if hit then
		spot = from + (spot - from).Unit * math.max(hit.Distance - CUTSCENE.CAMERA_WALL_GAP, 0)
	end
	return spot
end

local function placeAt(drop: Drop, rest: CFrame)
	drop.Cage:PivotTo(rest * drop.CageOffset)
	drop.Animal:PivotTo(rest * drop.AnimalOffset)
end

------------------------------------------------------------------------
-- Opening
------------------------------------------------------------------------

local function addTrail(part: BasePart, lifetime: number)
	local halfHeight = part.Size.Y / 2
	local top = Instance.new("Attachment")
	top.Position = Vector3.new(0, halfHeight, 0)
	top.Parent = part
	local bottom = Instance.new("Attachment")
	bottom.Position = Vector3.new(0, -halfHeight, 0)
	bottom.Parent = part
	local trail = Instance.new("Trail")
	trail.Attachment0 = top
	trail.Attachment1 = bottom
	trail.Lifetime = lifetime
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.WidthScale = NumberSequence.new(1, 0)
	trail.Parent = part
end

local function vanish(mySession: number, drop: Drop)
	local cageScale = drop.Cage:GetScale()
	local animalScale = drop.Animal:GetScale()
	local centre = drop.Cage:GetBoundingBox().Position
	Effects.Burst(centre, OPEN.VANISH_COLOR, OPEN.VANISH_PARTICLES)
	animate(mySession, OPEN.VANISH_TIME, function(alpha)
		local scale = 1 - eased(alpha, Enum.EasingStyle.Back, Enum.EasingDirection.In) * 0.99
		drop.Cage:ScaleTo(cageScale * math.max(0.01, scale))
		drop.Animal:ScaleTo(animalScale * math.max(0.01, scale))
		placeAt(drop, drop.Rest)
	end)
	drop.Cage:Destroy()
	drop.Animal:Destroy()
end

-- A pillar of light rising from the cage, `height` tall.
local function placeBeam(beam: BasePart, base: Vector3, height: number)
	beam.Size = Vector3.new(math.max(height, 0.05), REVEAL.BEAM_WIDTH, REVEAL.BEAM_WIDTH)
	-- A cylinder runs along its X axis; turned to stand up.
	beam.CFrame = CFrame.new(base + Vector3.yAxis * height / 2) * CFrame.Angles(0, 0, math.pi / 2)
end

-- The picked cage builds up to its reveal (CagesConfig.REVEAL): it glows its
-- animal's rarity color, brighter and brighter, and shakes harder to a
-- quickening beat. Returns the beam, if this rarity raises one, and false if
-- a newer drop replaced this one.
local function buildUp(mySession: number, drop: Drop, reveal: CagesConfig.Reveal): (boolean, BasePart?)
	local cage = drop.Cage
	local centre = cage:GetBoundingBox().Position

	local beam: BasePart? = nil
	if reveal.Beam then
		local part = Instance.new("Part")
		part.Shape = Enum.PartType.Cylinder
		part.Material = Enum.Material.Neon
		part.Color = reveal.Color
		part.Transparency = REVEAL.BEAM_TRANSPARENCY
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		placeBeam(part, drop.Rest.Position, 0)
		part.Parent = folder
		beam = part
	end
	if reveal.Push then
		-- In through the build-up, held through the pop, out after the burst.
		JuiceDirector.Push(reveal.Push, reveal.BuildUp, OPEN.POP_TIME + OPEN.POP_HOLD, REVEAL.PUSH_OUT_TIME)
	end

	local nextBeat = 0
	local elapsed = 0
	local last = os.clock()
	local finished = animate(mySession, reveal.BuildUp, function(alpha)
		local now = os.clock()
		elapsed += now - last
		last = now

		Tint.SetGlow(cage, reveal.Color, 1 - (1 - REVEAL.GLOW_TRANSPARENCY) * alpha)
		local jitter = (reveal.Jitter or 0) * alpha * alpha
		local angle = math.random() * math.pi * 2
		local shove = Vector3.new(math.cos(angle), (math.random() - 0.5) * 0.5, math.sin(angle)) * jitter
		placeAt(drop, drop.Rest + shove)
		if beam then
			placeBeam(beam, drop.Rest.Position, REVEAL.BEAM_HEIGHT * eased(alpha, Enum.EasingStyle.Quad, Enum.EasingDirection.In))
		end

		if elapsed >= nextBeat then
			nextBeat = elapsed + REVEAL.BEAT_START_INTERVAL + (REVEAL.BEAT_END_INTERVAL - REVEAL.BEAT_START_INTERVAL) * alpha
			JuiceDirector.Shake((reveal.Shake or 0) * (0.5 + alpha))
			JuiceDirector.PlaySound(REVEAL.BEAT_SOUND, nil, 1 + REVEAL.BEAT_PITCH_RISE * alpha)
			Effects.Burst(centre, reveal.Color, REVEAL.BEAT_PARTICLES)
		end
	end)
	placeAt(drop, drop.Rest)
	return finished, beam
end

-- The cage's parts fly out on arcs, land around it and fade away.
local function explode(mySession: number, drop: Drop, reveal: CagesConfig.Reveal)
	local cage = drop.Cage
	local box, size = cage:GetBoundingBox()
	local scale = cage:GetScale()

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { folder :: Instance, localPlayer.Character :: Instance }

	local flights = {}
	for _, part in cage:GetDescendants() do
		if not part:IsA("BasePart") then
			continue
		end
		local start = part.CFrame
		local angle = math.random() * math.pi * 2
		local direction = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local distance = (OPEN.EXPLODE_MIN_DISTANCE + math.random() * (OPEN.EXPLODE_MAX_DISTANCE - OPEN.EXPLODE_MIN_DISTANCE)) * scale
		local landing = box.Position + direction * distance
		local hit = Workspace:Raycast(landing + Vector3.yAxis * size.Y * 2, Vector3.yAxis * -200, params)
		local ground = if hit then hit.Position else Vector3.new(landing.X, drop.Rest.Y, landing.Z)
		local peak = start.Position + direction * distance * 0.5 + Vector3.yAxis * OPEN.EXPLODE_PEAK_HEIGHT * scale
		addTrail(part, OPEN.TRAIL_LIFETIME)
		table.insert(flights, { Part = part, Start = start, Peak = peak, Ground = ground + Vector3.yAxis * part.Size.Y / 2 })
	end

	playSound(OPEN.EXPLODE_SOUND)
	playSound(OPEN.BREAK_SOUND)
	if reveal.Sound then
		JuiceDirector.PlaySound(reveal.Sound)
	end
	JuiceDirector.Shake(OPEN.EXPLODE_SHAKE + reveal.BurstShake)
	Effects.Burst(box.Position, OPEN.VANISH_COLOR, OPEN.VANISH_PARTICLES)
	Effects.Burst(box.Position, reveal.Color, OPEN.VANISH_PARTICLES)

	animate(mySession, OPEN.EXPLODE_TIME, function(alpha)
		local inverse = 1 - alpha
		for _, flight in flights do
			-- Quadratic bezier through the peak.
			local position = flight.Start.Position * (inverse * inverse)
				+ flight.Peak * (2 * inverse * alpha)
				+ flight.Ground * (alpha * alpha)
			flight.Part.CFrame = flight.Start.Rotation + position
		end
	end)
	for _, trail in cage:GetDescendants() do
		if trail:IsA("Trail") then
			trail.Enabled = false
		end
	end
	for _, flight in flights do
		TweenService:Create(flight.Part, TweenInfo.new(OPEN.EXPLODE_FADE_TIME), { Transparency = 1 }):Play()
	end
	task.delay(OPEN.EXPLODE_FADE_TIME, function()
		cage:Destroy()
	end)
end

-- The animal pops up, hangs, then homes into the player like the kill orbs
-- (Homing, OPEN.FLIGHT), spinning and shrinking as it closes in, and follows
-- them if they move. Yields until it arrives; returns where, or nil if it gave
-- up (no living player) or a newer drop replaced this one.
local function fly(mySession: number, animal: Model): Vector3?
	local settings = OPEN.FLIGHT
	local box = animal:GetBoundingBox()
	local pivotOffset = box:ToObjectSpace(animal:GetPivot())
	local baseScale = animal:GetScale()
	local primary = animal.PrimaryPart or animal:FindFirstChildWhichIsA("BasePart")
	if primary then
		addTrail(primary, OPEN.TRAIL_LIFETIME)
	end

	local root = livingRoot()
	local away = if root then (box.Position - root.Position) * FLAT else Vector3.zero
	away = if away.Magnitude > 0.01 then away.Unit else Vector3.zero
	local startedAt = os.clock()
	local result: Vector3? = nil
	local finished = false
	playSound(OPEN.FLIGHT_SOUND)
	local stop = Homing.Launch({
		Settings = settings,
		HangTime = settings.HANG_TIME,
		Position = box.Position,
		Velocity = Vector3.yAxis * settings.POP_UP_SPEED + away * settings.POP_BACK_SPEED,
		Target = function(): Vector3?
			local current = livingRoot()
			return if current then current.Position + OPEN.FLIGHT_TARGET_OFFSET else nil
		end,
		Move = function(position: Vector3, _homing: boolean, progress: number)
			if not animal.Parent then
				return
			end
			local spin = math.rad(settings.SPIN_SPEED) * (os.clock() - startedAt)
			local scale = math.max(0.01, 1 - (1 - settings.SHRINK_TO) * eased(progress, Enum.EasingStyle.Quad, Enum.EasingDirection.In))
			animal:ScaleTo(baseScale * scale)
			-- The pivot sits off the box's centre by an offset that shrinks with it.
			local offset = pivotOffset.Rotation + pivotOffset.Position * scale
			animal:PivotTo((box.Rotation + position) * CFrame.Angles(0, spin, 0) * offset)
		end,
		Arrive = function(position: Vector3)
			result = position
			finished = true
		end,
		GiveUp = function()
			finished = true
		end,
	})
	while not finished do
		if session ~= mySession then
			stop()
			return nil
		end
		RunService.RenderStepped:Wait()
	end
	return result
end

-- The animal glows its rarity's color, spins in place, then flies into the
-- player.
local function showcase(mySession: number, drop: Drop, reveal: CagesConfig.Reveal)
	local animal = drop.Animal
	local highlight = Instance.new("Highlight")
	highlight.FillColor = reveal.Color
	highlight.OutlineColor = reveal.Color
	highlight.FillTransparency = OPEN.HIGHLIGHT_FILL_TRANSPARENCY
	highlight.OutlineTransparency = 0
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.Parent = animal

	-- Measured without the label's root part (a real part on top of the head),
	-- which would lift the box's centre and make the spin wobble off-axis. Its
	-- weld comes along with it, so it goes straight back on.
	local labelRoot = animal:FindFirstChild("StatsGuiRoot", true)
	local labelParent = labelRoot and labelRoot.Parent
	if labelRoot then
		labelRoot.Parent = nil
	end
	local box = animal:GetBoundingBox()
	if labelRoot then
		labelRoot.Parent = labelParent
	end
	local offset = box:ToObjectSpace(animal:GetPivot())
	playSound(OPEN.SPIN_SOUND)
	local spun = animate(mySession, OPEN.SPIN_TIME, function(alpha)
		local angle = math.rad(OPEN.SPIN_SPEED * OPEN.SPIN_TIME) * eased(alpha, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
		animal:PivotTo(box * CFrame.Angles(0, angle, 0) * offset)
	end)
	if not spun then
		return
	end

	-- Its label comes off before it flies, so it doesn't streak across the screen.
	local label = animal:FindFirstChild("StatsGuiRoot", true)
	if label then
		label:Destroy()
	end

	local arrivedAt = fly(mySession, animal)
	animal:Destroy()
	if not arrivedAt then
		return
	end

	Effects.Burst(arrivedAt, reveal.Color, OPEN.FLIGHT.PICKUP_PARTICLES)
	Effects.Burst(arrivedAt, OPEN.VANISH_COLOR, OPEN.VANISH_PARTICLES)
	playSound(OPEN.ARRIVE_SOUND)
	-- The claim card, as it lands (CageService grants it quietly for this).
	ClaimShowcaseController.Show(ClaimShowcaseConfig.Kinds.Animal, drop.Info.Animal, drop.Info.Size)
	NotificationController.Show(OPEN.GOT_KIND, fill(OPEN.GOT_TEXT, {
		animal = AnimalsConfig.GetDisplayName(drop.Info.Animal, drop.Info.Size),
	}))
end

-- A cage's reveal from its build-up to its animal arriving: the build-up
-- (longer the rarer), the pop, the burst, the animal's spin and flight.
-- Returns false if a newer drop replaced this one.
local function revealDrop(mySession: number, drop: Drop, reveal: CagesConfig.Reveal): boolean
	local beam: BasePart? = nil
	if reveal.BuildUp > 0 then
		local finished
		finished, beam = buildUp(mySession, drop, reveal)
		if not finished then
			return false
		end
	end

	-- The cage pops up a little bigger around its floor, then bursts.
	local baseScale = drop.Cage:GetScale()
	if not animate(mySession, OPEN.POP_TIME, function(alpha)
		local grow = (OPEN.POP_SCALE - 1) * eased(alpha, Enum.EasingStyle.Back)
		drop.Cage:ScaleTo(baseScale * (1 + grow))
	end) then
		return false
	end
	task.wait(OPEN.POP_HOLD)

	if beam then
		TweenService:Create(beam, TweenInfo.new(REVEAL.BEAM_FADE_TIME), { Transparency = 1 }):Play()
	end
	-- The roof is about to go, so the label drops back to just over the head.
	placeLabel(drop, false)
	task.spawn(explode, mySession, drop, reveal)
	showcase(mySession, drop, reveal)
	return session == mySession
end

------------------------------------------------------------------------
-- The rest: the cages not picked
------------------------------------------------------------------------

-- Everything's over once the picked cage and the rest are both done.
local function maybeFinish(state: Rest)
	if rest == state and state.PickedDone and state.Finished and session == state.Session then
		clear()
	end
end

local function cleanRestParts(state: Rest)
	for _, part in state.Parts do
		part:Destroy()
	end
	table.clear(state.Parts)
end

local function letRestGo(state: Rest)
	if state.Finished then
		return
	end
	state.Finished = true
	cleanRestParts(state)
	for _, drop in state.Drops do
		if drop.Prompt then
			drop.Prompt.Enabled = false
		end
		if drop.Cage.Parent then
			task.spawn(vanish, state.Session, drop)
		end
	end
	if #state.Drops > 0 then
		playSound(OPEN.VANISH_SOUND)
	end
	task.delay(OPEN.VANISH_TIME, maybeFinish, state)
end

-- The animals in the rest, for the billboard: "Huge Panda + Big Fox".
local function restAnimals(state: Rest): string
	local names = {}
	for _, drop in state.Drops do
		table.insert(names, AnimalsConfig.GetDisplayName(drop.Info.Animal, drop.Info.Size))
	end
	return table.concat(names, " + ")
end

-- A padlock over a locked cage.
local function addPadlock(state: Rest, drop: Drop)
	local box, size = drop.Cage:GetBoundingBox()
	local anchor = Instance.new("Part")
	anchor.Name = "RestPadlock"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.CFrame = CFrame.new(box.Position + Vector3.yAxis * (size.Y * 0.05))
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(3, 3)
	-- Drawn in the world, not on top: on top it hid the cage's prompt.
	gui.AlwaysOnTop = false
	gui.LightInfluence = 0
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.TextScaled = true
	label.Text = "\u{1F512}"
	label.Parent = gui
	local scale = Instance.new("UIScale")
	scale.Scale = 0
	scale.Parent = gui
	gui.Parent = anchor
	anchor.Parent = folder
	table.insert(state.Parts, anchor)
	TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

-- The billboard over the rest, adorned to a part above the middle of them.
local function addOfferBillboard(state: Rest): Frame?
	local template = ReplicatedStorage.Shared.Assets.BillBoards:FindFirstChild(REST.BILLBOARD)
	if not (template and template:IsA("BillboardGui")) then
		warn(`CagesController: no Assets.BillBoards.{REST.BILLBOARD}`)
		return nil
	end
	local centre, top = Vector3.zero, -math.huge
	for _, drop in state.Drops do
		local box, size = drop.Cage:GetBoundingBox()
		centre += box.Position
		top = math.max(top, box.Position.Y + size.Y / 2)
	end
	centre /= #state.Drops
	local anchor = Instance.new("Part")
	anchor.Name = "RestOffer"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.CFrame = CFrame.new(Vector3.new(centre.X, top, centre.Z))
	local gui = template:Clone()
	gui.Adornee = anchor
	gui.Parent = anchor
	anchor.Parent = folder
	table.insert(state.Parts, anchor)

	local holder = gui:FindFirstChild("Holder")
	local function text(name: string, value: string)
		local label = holder and holder:FindFirstChild(name, true)
		if label and label:IsA("TextLabel") then
			label.Text = value
		end
	end
	text("Title", REST.TITLE)
	text("Subtitle", REST.SUBTITLE)
	text("Animals", fill(REST.ANIMALS, { animals = restAnimals(state) }))
	local scale = holder and holder:FindFirstChildOfClass("UIScale")
	if scale then
		scale.Scale = 0
		TweenService:Create(scale, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
	local timer = holder and holder:FindFirstChild("Timer", true)
	local fillBar = timer and timer:FindFirstChild("Fill")
	return if fillBar and fillBar:IsA("Frame") then fillBar else nil
end

-- "Offer": the rest locks and is for sale until the server's EndsAt.
local function offerRest(state: Rest)
	playSound(REST.LOCK_SOUND)
	for _, drop in state.Drops do
		drop.Locked = true
		Tint.SetGlow(drop.Cage, REST.LOCK_COLOR, REST.LOCK_GLOW)
		addPadlock(state, drop)
	end
	local fillBar = addOfferBillboard(state)

	for _, drop in state.Drops do
		local prompt = drop.Prompt
		if prompt then
			prompt.ActionText = REST.PROMPT_ACTION
			prompt.ObjectText = REST.PROMPT_OBJECT
			prompt.Enabled = true
			prompt.Triggered:Connect(function()
				if rest == state and state.Mode == "Offer" then
					Net:RemoteEvent(RemoteConfig.Cages.BuyRest.Name):FireServer(state.Id)
				end
			end)
		end
	end

	-- Pulse and count down until bought or out of time.
	local total = math.max(0.1, (state.EndsAt or 0) - Workspace:GetServerTimeNow())
	while rest == state and state.Mode == "Offer" do
		local left = (state.EndsAt or 0) - Workspace:GetServerTimeNow()
		if left <= 0 then
			letRestGo(state)
			return
		end
		if fillBar then
			fillBar.Size = UDim2.fromScale(math.clamp(left / total, 0, 1), 1)
		end
		local pulse = REST.LOCK_GLOW - REST.LOCK_PULSE * (0.5 + 0.5 * math.sin(os.clock() * REST.LOCK_PULSE_SPEED * math.pi))
		for _, drop in state.Drops do
			if drop.Cage.Parent then
				Tint.SetGlow(drop.Cage, REST.LOCK_COLOR, pulse)
			end
		end
		RunService.RenderStepped:Wait()
	end
end

-- "Open": once the picked cage's reveal is over, the rest open one after
-- another, each with a shorter build-up.
local function openRest(state: Rest)
	for _, drop in state.Drops do
		if drop.Prompt then
			drop.Prompt.Enabled = false
		end
	end
	while rest == state and not state.PickedDone do
		RunService.RenderStepped:Wait()
	end
	if rest ~= state then
		return
	end
	cleanRestParts(state)
	playSound(REST.UNLOCK_SOUND)
	local remaining = #state.Drops
	for order, drop in state.Drops do
		task.delay(REST.STAGGER * (order - 1), function()
			if rest ~= state then
				return
			end
			local reveal = table.clone(CagesConfig.GetReveal(drop.Info.Animal))
			reveal.BuildUp *= REST.BUILD_UP_SCALE
			-- One camera push at a time is enough.
			reveal.Push = nil
			revealDrop(state.Session, drop, reveal)
			remaining -= 1
			if remaining == 0 then
				state.Finished = true
				maybeFinish(state)
			end
		end)
	end
	if remaining == 0 then
		state.Finished = true
		maybeFinish(state)
	end
end

local function applyRestMode(state: Rest, mode: string, endsAt: number?)
	if state.Mode == mode or state.Finished then
		return
	end
	state.Mode = mode
	if mode == "Offer" and typeof(endsAt) == "number" then
		state.EndsAt = endsAt
		task.spawn(offerRest, state)
	elseif mode == "Open" then
		task.spawn(openRest, state)
	else
		letRestGo(state)
	end
end

-- A rest paid for after its cages are gone (a new drop replaced them): the
-- animals' cards, as the server grants them.
local function showLostRest(id: string)
	local infos = restInfos[id]
	if not infos then
		return
	end
	restInfos[id] = nil
	for _, info in infos do
		ClaimShowcaseController.Show(ClaimShowcaseConfig.Kinds.Animal, info.Animal, info.Size)
	end
end

local function onRest(id: string, mode: string, endsAt: number?)
	local state = rest
	if state and state.Id == id then
		applyRestMode(state, mode, endsAt)
	elseif mode == "Open" then
		showLostRest(id)
	end
end

local function open(mySession: number, id: string, index: number)
	for _, drop in drops do
		if drop.Prompt then
			drop.Prompt.Enabled = false
		end
	end

	-- The others wait in place for the server's word on them.
	local picked = drops[index]
	local state: Rest = {
		Id = id,
		Session = mySession,
		Drops = {},
		PickedDone = false,
		Finished = false,
		Parts = {},
	}
	local infos = {}
	for i, drop in drops do
		if i ~= index then
			drop.Locked = true
			table.insert(state.Drops, drop)
			table.insert(infos, drop.Info)
		end
	end
	-- Only the latest pick's: an older rest is long settled.
	restInfos = { [id] = infos }
	rest = state
	Net:RemoteEvent(RemoteConfig.Cages.Pick.Name):FireServer(id, index)
	task.delay(REST.ANSWER_TIMEOUT, function()
		if rest == state and not state.Mode then
			applyRestMode(state, "None")
		end
	end)
	playSound(OPEN.PICK_SOUND)

	-- The rarer the animal, the longer the build-up.
	local done = revealDrop(mySession, picked, CagesConfig.GetReveal(picked.Info.Animal))
	if done then
		state.PickedDone = true
		maybeFinish(state)
	end
end

------------------------------------------------------------------------
-- The drop
------------------------------------------------------------------------

-- Lets every cage fall `height` studs onto its spot, one after another
-- (`stagger` apart, `duration` each), bouncing, with a thump, shake and dust
-- as each lands. onFrame(aimHeight, dt) runs every frame with the average
-- height of the cages still falling. Returns false if it stopped early (a
-- newer drop, or `stop` saying so).
local function fall(
	mySession: number,
	height: number,
	duration: number,
	stagger: number,
	stop: (() -> boolean)?,
	onFrame: ((number, number) -> ())?
): boolean
	local total = duration + stagger * (#drops - 1)
	local last = os.clock()
	return animate(mySession, total, function(alpha)
		local now = os.clock()
		local dt = now - last
		last = now
		local elapsed = alpha * total
		local heights, falling = 0, 0
		for i, drop in drops do
			local progress = math.clamp((elapsed - (i - 1) * stagger) / duration, 0, 1)
			local dropHeight = height * (1 - eased(progress, Enum.EasingStyle.Bounce))
			placeAt(drop, drop.Rest + Vector3.yAxis * dropHeight)
			if progress < 1 then
				heights += dropHeight
				falling += 1
			end
			if not drop.Landed and progress >= FIRST_BOUNCE then
				drop.Landed = true
				playSound(CUTSCENE.LAND_SOUND)
				JuiceDirector.Shake(CUTSCENE.LAND_SHAKE)
				Effects.Burst(drop.Rest.Position, CUTSCENE.DUST_COLOR, CUTSCENE.DUST_PARTICLES)
			end
		end
		if onFrame then
			onFrame(if falling > 0 then heights / falling else 0, dt)
		end
	end, stop)
end

-- A skip: every cage on its spot now, the ones still in the air landing
-- together with one thump.
local function landAll()
	local landedNow = false
	for _, drop in drops do
		placeAt(drop, drop.Rest)
		if not drop.Landed then
			drop.Landed = true
			landedNow = true
			Effects.Burst(drop.Rest.Position, CUTSCENE.DUST_COLOR, CUTSCENE.DUST_PARTICLES)
		end
	end
	if landedNow then
		playSound(CUTSCENE.LAND_SOUND)
		JuiceDirector.Shake(CUTSCENE.LAND_SHAKE)
	end
end

-- The camera's part of the drop: it looks up at the sky over the cages,
-- follows them down, holds on them, then eases back to the player. A press
-- on the skip prompt cuts it short: the cages land at once and the camera
-- comes back quickly. Returns false if a newer drop replaced this one.
local function playCutscene(mySession: number, centre: Vector3, cameraPosition: Vector3): boolean
	local skipped = false
	local function isSkipped(): boolean
		return skipped
	end
	task.delay(CUTSCENE.SKIP_DELAY, function()
		if session == mySession and not skipped then
			skipPrompt:Show(function()
				skipped = true
			end)
		end
	end)

	lockMovement()
	takeCamera()
	local startCFrame = cameraTarget :: CFrame
	local sky = centre + Vector3.yAxis * CUTSCENE.DROP_HEIGHT

	-- 1. Look up at the sky above where they'll land.
	local ranOn = animate(mySession, CUTSCENE.LOOK_UP_TIME, function(alpha)
		cameraTarget = startCFrame:Lerp(CFrame.lookAt(cameraPosition, sky), eased(alpha, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut))
	end, isSkipped)

	-- 2. They fall one after another; the camera's aim follows them down.
	local aim = sky
	ranOn = ranOn
		and fall(mySession, CUTSCENE.DROP_HEIGHT, CUTSCENE.DROP_TIME, CUTSCENE.DROP_STAGGER, isSkipped, function(aimHeight, dt)
			aim = aim:Lerp(centre + Vector3.yAxis * aimHeight, math.min(1, CUTSCENE.FOLLOW_SPEED * dt))
			cameraTarget = CFrame.lookAt(cameraPosition, aim)
		end)

	-- 3. A beat on the cages, then back to the player.
	ranOn = ranOn and animate(mySession, CUTSCENE.HOLD_TIME, function() end, isSkipped)
	local fromView = cameraTarget :: CFrame
	ranOn = ranOn
		and animate(mySession, CUTSCENE.RETURN_TIME, function(alpha)
			cameraTarget = fromView:Lerp(startCFrame, eased(alpha, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut))
		end, isSkipped)

	skipPrompt:Hide()
	if session ~= mySession then
		return false
	end
	if not ranOn then
		landAll()
		local skippedView = cameraTarget :: CFrame
		if not animate(mySession, CUTSCENE.SKIP_RETURN_TIME, function(alpha)
			cameraTarget = skippedView:Lerp(startCFrame, eased(alpha, Enum.EasingStyle.Sine, Enum.EasingDirection.Out))
		end) then
			return false
		end
	end
	releaseCamera()
	unlockMovement()
	return true
end

local function enablePrompts(mySession: number, id: string)
	for index, drop in drops do
		local prompt = drop.Prompt
		if not prompt then
			continue
		end
		local _, size = drop.Cage:GetBoundingBox()
		prompt.ActionText = OPEN.PROMPT_TEXT
		prompt.ObjectText = AnimalsConfig.GetDisplayName(drop.Info.Animal, drop.Info.Size)
		prompt.MaxActivationDistance = math.max(size.X, size.Z) / 2 + OPEN.PROMPT_RANGE
		prompt.Enabled = true
		prompt.Triggered:Connect(function()
			if session == mySession and not drop.Locked and not rest then
				open(mySession, id, index)
			end
		end)
	end
end

local function onDropped(id: string, cages: { Shown }, spot: Vector3?)
	clear()
	shownId = id
	local mySession = session

	-- The clear's slow motion and banner play first.
	task.wait(CUTSCENE.START_DELAY)
	if session ~= mySession then
		return
	end

	local root = livingRoot()
	while not root do
		localPlayer.CharacterAdded:Wait()
		task.wait(1)
		if session ~= mySession then
			return
		end
		root = livingRoot()
	end

	local newFolder = Instance.new("Folder")
	newFolder.Name = "RewardCages"
	newFolder.Parent = Workspace
	folder = newFolder
	for _, info in cages do
		local drop = build(info, newFolder)
		if drop then
			table.insert(drops, drop)
		end
	end
	if #drops == 0 then
		clear()
		return
	end
	local forward = layOut(root :: BasePart, spot)

	-- Measured while the cages are still on their spots.
	local centre = Vector3.zero
	for _, drop in drops do
		centre += drop.Rest.Position
	end
	centre /= #drops

	if SettingsClient.Get(CUTSCENE_SETTING) then
		local cameraPosition = cameraSpot(centre, forward)
		for _, drop in drops do
			placeAt(drop, drop.Rest + Vector3.yAxis * CUTSCENE.DROP_HEIGHT)
		end
		if not playCutscene(mySession, centre, cameraPosition) then
			return
		end
	else
		-- Turned off in Settings: a short fall onto the same spots; the player keeps moving.
		for _, drop in drops do
			placeAt(drop, drop.Rest + Vector3.yAxis * CUTSCENE.QUICK_DROP_HEIGHT)
		end
		if not fall(mySession, CUTSCENE.QUICK_DROP_HEIGHT, CUTSCENE.QUICK_DROP_TIME, CUTSCENE.QUICK_DROP_STAGGER) then
			return
		end
	end

	enablePrompts(mySession, id)
end

-- The cages that can be opened right now (landed, prompt on), for anything
-- pointing the player at them (the tutorial). Empty once one is picked.
function CagesController.GetOpenable(): { Model }
	local openable = {}
	for _, drop in drops do
		if drop.Landed and not drop.Locked and drop.Prompt and drop.Prompt.Enabled and drop.Cage.Parent then
			table.insert(openable, drop.Cage)
		end
	end
	return openable
end

-- Whether this client has cages out (falling, waiting or being opened).
function CagesController.IsShowing(): boolean
	return #drops > 0
end

-- Studio only: warns about every animal whose Huge cages wouldn't fit
-- CAGE_COUNT to a row inside CagesConfig.ROW_MAX_WIDTH, with the NormalScale
-- that would make them fit.
local function checkCageFit()
	local assets = ReplicatedStorage.Shared.Assets
	local cageTemplate = assets:FindFirstChild("Cage")
	if not (cageTemplate and cageTemplate:IsA("Model")) then
		return
	end
	local _, cageSize = cageTemplate:GetBoundingBox()
	local cageWidth = math.max(cageSize.X, cageSize.Z)
	local biggest = "Normal"
	for size, entry in AnimalsConfig.SIZES do
		if entry.Scale > AnimalsConfig.SIZES[biggest].Scale then
			biggest = size
		end
	end
	for name, pet in AnimalsConfig.Pets do
		local template = assets.Animals:FindFirstChild(name)
		if not (template and template:IsA("Model")) then
			continue
		end
		local _, size = template:GetBoundingBox()
		local animalSize = size * (AnimalsConfig.GetModelScale(name, biggest) / template:GetScale())
		local width = cageWidth * CagesConfig.CageScaleFor(animalSize, cageSize)
		local row = CagesConfig.RowWidth(width)
		if row > CagesConfig.ROW_MAX_WIDTH then
			local fits = (CagesConfig.ROW_MAX_WIDTH - (row - width * CagesConfig.CAGE_COUNT)) / CagesConfig.CAGE_COUNT
			warn(
				`CagesController: {CagesConfig.CAGE_COUNT} {biggest} {name} cages need {math.ceil(row)} studs (max {CagesConfig.ROW_MAX_WIDTH});`
					.. ` set its NormalScale to {math.floor((pet.NormalScale or 1) * fits / width * 100) / 100}`
			)
		end
	end
end

function CagesController.Start()
	if RunService:IsStudio() then
		task.defer(checkCageFit)
	end
	-- The server opened these for the player (the run ended with them
	-- unopened): they go, unless a newer drop has replaced them.
	Net:Connect(RemoteConfig.Cages.Removed.Name, function(id: string)
		if id == shownId then
			clear()
		end
	end)
	UIRef.OnReady({ "Main", "CageSkip" }, function(label)
		skipPrompt:Attach(label :: TextLabel)
	end)
	Net:Connect(RemoteConfig.Cages.Rest.Name, function(id: string, mode: string, endsAt: number?)
		if typeof(id) == "string" and typeof(mode) == "string" then
			onRest(id, mode, if typeof(endsAt) == "number" then endsAt else nil)
		end
	end)
	Net:Connect(RemoteConfig.Cages.Dropped.Name, function(id: string, cages: { Shown }, spot: Vector3?)
		if typeof(id) == "string" and typeof(cages) == "table" then
			onDropped(id, cages, if typeof(spot) == "Vector3" then spot else nil)
		end
	end)
end

return CagesController
