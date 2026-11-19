--[[
	FuseRevealController

	The 3D payoff after a fuse, played locally once the server has answered:
	the three animals pop in above the fuse station, spiral into the middle
	until a flash, and the bigger one bursts out of it, spinning while its size
	flickers on the board above it until it lands on the new one. Then it arcs
	into the camera, landing as FuseService hands over its Tool.

	The stage is out in front of the fuse machine, on the side the player is
	standing, with the camera looking back at the machine. The player stands
	where the reveal plays out, so their own character is hidden for it. The
	camera goes through ScriptedCamera and the character is held through
	MovementLock, like the cage drop and the weapon reveal, framed by the
	cinematic black bars (UIEffects/BlackBars).

	Every model here is a local clone, so nobody else sees the reveal and none
	of it is real game state.

	Reads from Studio: Workspace.Functional.OpenFrames.Fuse (the station's zone),
	Shared.Assets.Animals, Shared.Assets.BillBoards.FuseResult (a BillboardGui
	with Size and AnimalName TextLabels). Tunables: FuseConfig.
	(Ported from Throw Food for Animals.)
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local FuseConfig = require(ReplicatedStorage.Shared.Configs.FuseConfig)

--//Packages
local MovementLock = require(ReplicatedStorage.Shared.Packages.MovementLock)
local ScriptedCamera = require(ReplicatedStorage.Shared.Packages.ScriptedCamera)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Controllers
local ConfettiController = require(script.Parent.Parent.Confetti.ConfettiController)
local BlackBars = require(script.Parent.Parent.UIEffects.BlackBars)
local FlashScreen = require(script.Parent.Parent.UIEffects.FlashScreen)
local HideHUDController = require(script.Parent.Parent.UI.HideHUDController)
local SoundController = require(script.Parent.Parent.Sound.SoundController)

local localPlayer = Players.LocalPlayer

local AnimalModels = ReplicatedStorage.Shared.Assets.Animals
local BillBoards = ReplicatedStorage.Shared.Assets.BillBoards

-- Keys for the HUD hold, camera step, movement lock and character hiding.
local REVEAL_KEY = "FuseReveal"
local HIDE_CHARACTER_STEP = "FuseRevealHideCharacter"

local SOUNDS = FuseConfig.SOUNDS
local TEXT = FuseConfig.TEXT

export type FuseResult = { AnimalName: string, Size: string }

type Prop = { Model: Model, FullScale: number }

local FuseRevealController = {}

local function PlaySfx(name: string)
	SoundController.PlayLocalSound(SoundService.SFX:FindFirstChild(name))
end

local function EaseOutBack(alpha: number): number
	local c1 = 1.70158
	local c3 = c1 + 1
	return 1 + c3 * (alpha - 1) ^ 3 + c1 * (alpha - 1) ^ 2
end

-- Calls step(alpha) every frame for `duration` seconds, alpha running 0 to 1,
-- and returns once it has been called with 1.
local function Animate(duration: number, step: (alpha: number) -> ())
	local startedAt = os.clock()
	while true do
		local alpha = math.min((os.clock() - startedAt) / duration, 1)
		step(alpha)
		if alpha >= 1 then
			return
		end
		RunService.RenderStepped:Wait()
	end
end

-- An anchored, inert clone sized so its longest side is `size` studs. Animal
-- templates are NPC rigs, so their Humanoid goes too - anchored parts have no
-- use for it.
local function CreateProp(template: Instance?, size: number, parent: Instance): Prop?
	if not (template and template:IsA("Model")) then
		return nil
	end

	local model = template:Clone()
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = false
			descendant.CanQuery = false
			descendant.CanTouch = false
		elseif descendant:IsA("Humanoid") or descendant:IsA("BaseScript") or descendant:IsA("ProximityPrompt") then
			descendant:Destroy()
		end
	end

	local _, extents = model:GetBoundingBox()
	local longest = math.max(extents.X, extents.Y, extents.Z)
	if longest <= 0 then
		model:Destroy()
		return nil
	end

	local fullScale = model:GetScale() * size / longest
	model:ScaleTo(fullScale * FuseConfig.REVEAL_MIN_SCALE)
	model.Parent = parent
	return { Model = model, FullScale = fullScale }
end

local function SetPropScale(prop: Prop, fraction: number)
	prop.Model:ScaleTo(math.max(prop.FullScale * fraction, prop.FullScale * FuseConfig.REVEAL_MIN_SCALE))
end

-- A white outline (and fill, faded by the caller). Local clones only, so it
-- can't hide another Tint highlight.
local function AddGlow(model: Model): Highlight
	local highlight = Instance.new("Highlight")
	highlight.FillColor = Color3.new(1, 1, 1)
	highlight.OutlineColor = Color3.new(1, 1, 1)
	highlight.FillTransparency = 1
	highlight.OutlineTransparency = 0
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Parent = model
	return highlight
end

local function IsHideable(instance: Instance): boolean
	return instance:IsA("BasePart") or instance:IsA("Decal")
end

-- Hides the local character for the reveal: the parts and decals are listed
-- once (and anything added meanwhile joins the list), then held invisible
-- every frame after the camera has run, since the camera's own transparency
-- pass would otherwise put the character back. Returns the function that
-- shows it again.
local function HideCharacter(): () -> ()
	local character = localPlayer.Character
	local hidden: { [Instance]: true } = {}
	local added: RBXScriptConnection? = nil
	if character then
		for _, descendant in character:GetDescendants() do
			if IsHideable(descendant) then
				hidden[descendant] = true
			end
		end
		added = character.DescendantAdded:Connect(function(descendant)
			if IsHideable(descendant) then
				hidden[descendant] = true
			end
		end)
	end
	RunService:BindToRenderStep(HIDE_CHARACTER_STEP, Enum.RenderPriority.Camera.Value + 1, function()
		for instance in hidden do
			(instance :: any).LocalTransparencyModifier = 1
		end
	end)
	return function()
		RunService:UnbindFromRenderStep(HIDE_CHARACTER_STEP)
		if added then
			added:Disconnect()
		end
		for instance in hidden do
			if instance.Parent then
				(instance :: any).LocalTransparencyModifier = 0
			end
		end
	end
end

-- Where the reveal plays (the stage's centre) and the way the camera looks.
local function StageSpot(rootPart: BasePart, camera: Camera): (Vector3, Vector3)
	local functional = Workspace:FindFirstChild("Functional")
	local openFrames = functional and functional:FindFirstChild("OpenFrames")
	local zone = openFrames and openFrames:FindFirstChild(FuseConfig.STATION_NAME)

	local look = camera.CFrame.LookVector * Vector3.new(1, 0, 1)
	local forward = if look.Magnitude > 0.01 then look.Unit else rootPart.CFrame.LookVector
	if not (zone and zone:IsA("BasePart")) then
		return rootPart.Position + Vector3.new(0, FuseConfig.REVEAL_STAGE_HEIGHT - 3, 0), forward
	end

	-- The machine sits on the station, so the stage goes out in front of it on
	-- whichever side the player is standing, and the camera looks back at the
	-- machine so it frames the reveal.
	local toPlayer = (rootPart.Position - zone.Position) * Vector3.new(1, 0, 1)
	local outward = if toPlayer.Magnitude > 0.5 then toPlayer.Unit else -forward
	local center = zone.Position
		- Vector3.new(0, zone.Size.Y / 2, 0)
		+ outward * FuseConfig.REVEAL_STAGE_DISTANCE
		+ Vector3.new(0, FuseConfig.REVEAL_STAGE_HEIGHT, 0)
	return center, -outward
end

local function PlayScene(folder: Folder, petNames: { string }, result: FuseResult)
	local character = localPlayer.Character
	local rootPart = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local camera = Workspace.CurrentCamera
	if not (rootPart and camera) then
		task.wait(FuseConfig.REVEAL_DURATION)
		return
	end

	local center, forward = StageSpot(rootPart, camera)
	local fromCamera = camera.CFrame
	local cameraPosition = center - forward * FuseConfig.REVEAL_CAMERA_DISTANCE + Vector3.new(0, FuseConfig.REVEAL_CAMERA_HEIGHT, 0)
	local stageCamera = CFrame.lookAt(cameraPosition, center)
	local cameraStartedAt = os.clock()
	ScriptedCamera.Bind(REVEAL_KEY, function()
		local alpha = math.min((os.clock() - cameraStartedAt) / FuseConfig.REVEAL_CAMERA_TWEEN_TIME, 1)
		local eased = TweenService:GetValue(alpha, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		return fromCamera:Lerp(stageCamera, eased)
	end)

	-- Holds the light the orbit builds up and the board over the new animal.
	local stage = Instance.new("Part")
	stage.Name = "Stage"
	stage.Anchored = true
	stage.CanCollide = false
	stage.CanQuery = false
	stage.CanTouch = false
	stage.Transparency = 1
	stage.Size = Vector3.one
	stage.Position = center
	stage.Parent = folder

	local light = Instance.new("PointLight")
	light.Color = Color3.new(1, 1, 1)
	light.Brightness = 0
	light.Range = 0
	light.Parent = stage

	local pets: { Prop } = {}
	local glows: { Highlight } = {}
	for _, petName in petNames do
		local prop = CreateProp(AnimalModels:FindFirstChild(petName), FuseConfig.REVEAL_PET_SIZE, folder)
		if prop then
			table.insert(pets, prop)
			table.insert(glows, AddGlow(prop.Model))
		end
	end

	local function PlacePets(radius: number, angle: number, bob: number)
		for index, prop in pets do
			local theta = angle + (index - 1) * (2 * math.pi / #pets)
			local position = center + Vector3.new(math.cos(theta) * radius, bob, math.sin(theta) * radius)
			prop.Model:PivotTo(CFrame.lookAt(position, Vector3.new(center.X, position.Y, center.Z)))
		end
	end

	PlaySfx(SOUNDS.Gather)
	Animate(FuseConfig.REVEAL_GATHER_TIME, function(alpha)
		for _, prop in pets do
			SetPropScale(prop, EaseOutBack(alpha))
		end
		PlacePets(FuseConfig.REVEAL_ORBIT_RADIUS, 0, 0)
	end)

	-- Squared, so the spin and the pull inward both speed up toward the flash.
	local nextTick = 0
	Animate(FuseConfig.REVEAL_ORBIT_TIME, function(alpha)
		local eased = alpha * alpha
		local radius = FuseConfig.REVEAL_ORBIT_RADIUS * (1 - eased) + FuseConfig.REVEAL_ORBIT_END_RADIUS
		PlacePets(radius, eased * FuseConfig.REVEAL_ORBIT_TURNS * 2 * math.pi, math.sin(alpha * math.pi) * FuseConfig.REVEAL_ORBIT_BOB)
		for index, prop in pets do
			SetPropScale(prop, 1 - FuseConfig.REVEAL_ORBIT_SHRINK * eased)
			glows[index].FillTransparency = 1 - eased
		end
		light.Brightness = FuseConfig.REVEAL_LIGHT_PEAK_BRIGHTNESS * eased
		light.Range = FuseConfig.REVEAL_LIGHT_RANGE_START
			+ (FuseConfig.REVEAL_LIGHT_PEAK_RANGE - FuseConfig.REVEAL_LIGHT_RANGE_START) * eased

		if alpha >= nextTick then
			nextTick += FuseConfig.REVEAL_TICK_START * (1 - alpha) + FuseConfig.REVEAL_TICK_END
			PlaySfx(SOUNDS.OrbitTick)
		end
	end)

	for _, prop in pets do
		prop.Model:Destroy()
	end
	task.spawn(FlashScreen.Flash, FuseConfig.REVEAL_FLASH)
	PlaySfx(SOUNDS.Burst)

	local fused = CreateProp(AnimalModels:FindFirstChild(result.AnimalName), FuseConfig.REVEAL_RESULT_SIZE, folder)
	local fusedGlow = fused and AddGlow(fused.Model)
	if fusedGlow then
		fusedGlow.FillTransparency = 0
		TweenService:Create(fusedGlow, TweenInfo.new(FuseConfig.REVEAL_GLOW_FADE_TIME), { FillTransparency = 1 }):Play()
	end
	TweenService:Create(light, TweenInfo.new(FuseConfig.REVEAL_LIGHT_SETTLE_TIME), {
		Brightness = FuseConfig.REVEAL_LIGHT_SETTLE_BRIGHTNESS,
		Range = FuseConfig.REVEAL_LIGHT_SETTLE_RANGE,
	}):Play()

	local spin = 0
	local function PlaceFused(position: Vector3, deltaTime: number)
		if not fused then
			return
		end
		spin += math.rad(FuseConfig.REVEAL_RESULT_SPIN_SPEED) * deltaTime
		fused.Model:PivotTo(CFrame.new(position) * CFrame.Angles(0, spin, 0))
	end

	local board = BillBoards:FindFirstChild(FuseConfig.REVEAL_BOARD_NAME)
	board = if board and board:IsA("BillboardGui") then board:Clone() else nil
	local sizeLabel = board and board:FindFirstChild("Size") :: TextLabel?
	local nameLabel = board and board:FindFirstChild("AnimalName") :: TextLabel?
	if board then
		board.StudsOffsetWorldSpace = Vector3.new(0, FuseConfig.REVEAL_BOARD_HEIGHT, 0)
		board.Adornee = stage
		board.Parent = stage
	end
	if nameLabel then
		nameLabel.Text = TEXT.FUSING
	end

	-- The size flickers through every size, then lands on the new one.
	local sizes = AnimalsConfig.SIZE_ORDER
	local lastFrame = os.clock()
	local nextRollTick = 0
	local flicker = 0
	Animate(FuseConfig.REVEAL_ROLL_TIME, function(alpha)
		local now = os.clock()
		if fused then
			SetPropScale(fused, EaseOutBack(math.min(alpha * FuseConfig.REVEAL_GROW_SPEED, 1)))
		end
		PlaceFused(center, now - lastFrame)
		lastFrame = now

		if alpha >= nextRollTick and alpha < 1 then
			nextRollTick += FuseConfig.REVEAL_ROLL_TICK / FuseConfig.REVEAL_ROLL_TIME
			flicker = flicker % #sizes + 1
			if sizeLabel then
				sizeLabel.Text = string.upper(sizes[flicker])
			end
			PlaySfx(SOUNDS.OrbitTick)
		end
	end)

	if sizeLabel then
		sizeLabel.Text = string.upper(result.Size)
		sizeLabel.TextColor3 = FuseConfig.REVEAL_SIZE_COLOR
	end
	if nameLabel then
		nameLabel.Text = TextTemplate.Fill(TEXT.REVEAL, { name = AnimalsConfig.GetDisplayName(result.AnimalName, result.Size) })
	end
	PlaySfx(SOUNDS.Result)
	if FuseConfig.REVEAL_CONFETTI_SIZES[result.Size] then
		ConfettiController.Play()
	end

	Animate(FuseConfig.REVEAL_HOLD_TIME, function()
		local now = os.clock()
		PlaceFused(center, now - lastFrame)
		lastFrame = now
	end)

	if board then
		board.Enabled = false
	end
	local target = stageCamera.Position + stageCamera.LookVector * 2 - Vector3.new(0, 1, 0)
	local peak = (center + target) / 2 + Vector3.new(0, FuseConfig.REVEAL_RESULT_SIZE, 0)
	Animate(FuseConfig.REVEAL_FLY_TIME, function(alpha)
		local now = os.clock()
		local position = center:Lerp(peak, alpha):Lerp(peak:Lerp(target, alpha), alpha)
		if fused then
			SetPropScale(fused, 1 - FuseConfig.REVEAL_FLY_SHRINK * alpha)
		end
		PlaceFused(position, (now - lastFrame) * FuseConfig.REVEAL_FLY_SPIN_MULTIPLIER)
		lastFrame = now
	end)
	PlaySfx(SOUNDS.FlyAway)
end

-- Yields until the reveal has finished and the camera, movement and HUD are back.
function FuseRevealController.Play(petNames: { string }, result: FuseResult)
	local folder = Instance.new("Folder")
	folder.Name = "FuseReveal"
	folder.Parent = Workspace

	HideHUDController.SetHold(REVEAL_KEY, true)
	BlackBars.Show()
	MovementLock.Lock(REVEAL_KEY)
	local showCharacter = HideCharacter()

	local ok, err = pcall(PlayScene, folder, petNames, result)
	if not ok then
		warn(`FuseRevealController: {err}`)
	end

	showCharacter()
	folder:Destroy()
	ScriptedCamera.Unbind(REVEAL_KEY)
	MovementLock.Unlock(REVEAL_KEY)
	BlackBars.Hide()
	HideHUDController.SetHold(REVEAL_KEY, false)
end

return FuseRevealController
