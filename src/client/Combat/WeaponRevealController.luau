--[[
	WeaponRevealController

	The cutscene after buying a weapon (WeaponShopConfig.REVEAL), wherever the
	player is. Movement locks and the camera moves to look along world -Z at a
	spot on the player's +Z side, where the weapon will show; it stays still
	(apart from shakes) until the end. Then:

	  1. Charge: the world dims, the weapon appears as a dark silhouette,
	     energy is sucked into it, and it spins faster and faster to a
	     quickening, rising beat while the camera creeps in and shakes harder,
	     then freezes for a beat.
	  2. Reveal: a white flash (Main.ClearFlash), a boom and a camera kick; the
	     weapon punches up into its glowing colours with a shockwave, turning
	     light rays and a beam behind it.
	  3. Showcase: the weapon spins in the middle of the screen with
	     Main.WeaponReveal ("NEW WEAPON!" and its name) at the top. After
	     CONTINUE_DELAY, Main.WeaponRevealContinue at the bottom asks for any
	     input, and the showcase waits for it.
	  4. Finale: the weapon streaks into the player's hand, a ring bursts at
	     their feet, confetti.

	The server equips the weapon at the purchase, so the real model is already
	in hand: it's hidden on this client until the flying one lands.

	Authored in Studio: Main.WeaponReveal, a hidden CanvasGroup with a UIScale
	and Title and WeaponName TextLabels; Main.WeaponRevealContinue, a hidden
	TextLabel.

	A new purchase replaces a reveal still playing. It's skipped while another
	cutscene has the camera (the cage drop); the weapon is simply in hand.
]]

--//Services
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

--//Configs
local WeaponShopConfig = require(ReplicatedStorage.Shared.Configs.WeaponShopConfig)
local WeaponsConfig = require(ReplicatedStorage.Shared.Configs.WeaponsConfig)

--//Combat
local Effects = require(ReplicatedStorage.Shared.Combat.Juice.Effects)
local JuiceDirector = require(ReplicatedStorage.Shared.Combat.Juice.JuiceDirector)
local Tint = require(ReplicatedStorage.Shared.Combat.Juice.Tint)

--//Controllers
local ConfettiController = require(script.Parent.Parent.Confetti.ConfettiController)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local localPlayer = Players.LocalPlayer

local REVEAL = WeaponShopConfig.REVEAL
local CAMERA_STEP = "WeaponRevealCamera"
local WEAPON_ID_ATTRIBUTE = "WeaponId"
-- A weapon lies with its barrel (Handle +Y) across the view and its top up.
local DISPLAY_ROTATION = CFrame.fromMatrix(Vector3.zero, Vector3.zAxis, Vector3.xAxis, Vector3.yAxis)
local UP = Vector3.new(0, 1, 0)
-- The camera looks along -Z; things toward it are +Z.
local TOWARD_CAMERA = Vector3.new(0, 0, 1)
-- Input that counts as "anything" for the continue prompt.
local CONTINUE_INPUTS = {
	[Enum.UserInputType.Keyboard] = true,
	[Enum.UserInputType.MouseButton1] = true,
	[Enum.UserInputType.MouseButton2] = true,
	[Enum.UserInputType.Touch] = true,
}

local WeaponRevealController = {}

local session = 0
local cameraTarget: CFrame? = nil
-- Where the camera was before the first reveal took it, to ease back to.
local restoreView: CFrame? = nil
local savedMovement: { Humanoid: Humanoid, WalkSpeed: number, JumpPower: number, JumpHeight: number }? = nil
local banner: CanvasGroup? = nil
local continueLabel: TextLabel? = nil
local flash: Frame? = nil

local function eased(alpha: number, style: Enum.EasingStyle, direction: Enum.EasingDirection?): number
	return TweenService:GetValue(alpha, style, direction or Enum.EasingDirection.Out)
end

-- Calls step(alpha, dt) every frame for `duration`, alpha 0 to 1. Returns
-- false early if a newer reveal took over.
local function animate(mySession: number, duration: number, step: (number, number) -> ()): boolean
	local start = os.clock()
	local last = start
	while true do
		if session ~= mySession then
			return false
		end
		local now = os.clock()
		local alpha = if duration > 0 then math.min(1, (now - start) / duration) else 1
		step(alpha, now - last)
		last = now
		if alpha >= 1 then
			return true
		end
		RunService.RenderStepped:Wait()
	end
end

local function effectPart(shape: Enum.PartType, color: Color3, transparency: number): BasePart
	local part = Instance.new("Part")
	part.Shape = shape
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Transparency = transparency
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	return part
end

-- A flat disc that sweeps out to `size` across `normal` and fades away.
local function shockwave(parent: Instance, centre: Vector3, normal: Vector3, size: number, color: Color3, duration: number)
	local disc = effectPart(Enum.PartType.Cylinder, color, 0.15)
	-- A cylinder runs along its X axis; turned so that's the normal.
	disc.CFrame = CFrame.lookAt(centre, centre + normal) * CFrame.Angles(0, math.pi / 2, 0)
	disc.Size = Vector3.new(0.15, 1, 1)
	disc.Parent = parent
	local info = TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(disc, info, { Size = Vector3.new(0.15, size, size), Transparency = 1 }):Play()
	task.delay(duration, function()
		disc:Destroy()
	end)
end

------------------------------------------------------------------------
-- Movement, camera and the weapon in hand
------------------------------------------------------------------------

local function lockMovement(humanoid: Humanoid)
	if savedMovement then
		return
	end
	savedMovement = {
		Humanoid = humanoid,
		WalkSpeed = humanoid.WalkSpeed,
		JumpPower = humanoid.JumpPower,
		JumpHeight = humanoid.JumpHeight,
	}
	humanoid.WalkSpeed = 0
	humanoid.JumpPower = 0
	humanoid.JumpHeight = 0
end

local function unlockMovement()
	local saved = savedMovement
	savedMovement = nil
	if saved and saved.Humanoid.Parent then
		saved.Humanoid.WalkSpeed = saved.WalkSpeed
		saved.Humanoid.JumpPower = saved.JumpPower
		saved.Humanoid.JumpHeight = saved.JumpHeight
	end
end

-- At the camera's own render priority, so JuiceDirector's shake and push
-- land on top.
local function takeCamera()
	local camera = Workspace.CurrentCamera
	cameraTarget = camera.CFrame
	restoreView = camera.CFrame
	camera.CameraType = Enum.CameraType.Scriptable
	RunService:UnbindFromRenderStep(CAMERA_STEP)
	RunService:BindToRenderStep(CAMERA_STEP, Enum.RenderPriority.Camera.Value, function()
		if cameraTarget then
			Workspace.CurrentCamera.CFrame = cameraTarget
		end
	end)
end

local function releaseCamera()
	RunService:UnbindFromRenderStep(CAMERA_STEP)
	restoreView = nil
	if cameraTarget then
		cameraTarget = nil
		Workspace.CurrentCamera.CameraType = Enum.CameraType.Custom
	end
end

-- How far from `from` along `direction` before the world gets in the way
-- (characters ignored), up to `distance`.
local function clearDistance(from: Vector3, direction: Vector3, distance: number, character: Model): number
	local exclude = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	table.insert(exclude, character)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude
	params.RespectCanCollide = true
	local hit = Workspace:Raycast(from, direction * distance, params)
	return if hit then math.max(hit.Distance - REVEAL.CAMERA_WALL_GAP, 0) else distance
end

-- Hides (or shows again) this client's view of the weapon in hand.
local function setHeldHidden(character: Model, weaponId: string, hidden: boolean)
	for _, child in character:GetChildren() do
		if child:IsA("Model") and child:GetAttribute(WEAPON_ID_ATTRIBUTE) == weaponId then
			for _, part in child:GetDescendants() do
				if part:IsA("BasePart") then
					part.LocalTransparencyModifier = if hidden then 1 else 0
				end
			end
		end
	end
end

local function flashScreen()
	local frame = flash
	if not frame then
		return
	end
	frame.BackgroundTransparency = REVEAL.FLASH_TRANSPARENCY
	frame.Visible = true
	local fade = TweenService:Create(frame, TweenInfo.new(REVEAL.FLASH_FADE, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		BackgroundTransparency = 1,
	})
	fade.Completed:Once(function(state)
		if state == Enum.PlaybackState.Completed then
			frame.Visible = false
		end
	end)
	fade:Play()
end

------------------------------------------------------------------------
-- The banner and the continue prompt
------------------------------------------------------------------------

local function showBanner(mySession: number, weaponId: string)
	local current = banner
	if not current then
		return
	end
	local title = current:FindFirstChild("Title") :: TextLabel?
	local name = current:FindFirstChild("WeaponName") :: TextLabel?
	if title then
		title.Text = REVEAL.BANNER_TITLE
	end
	if name then
		name.Text = WeaponsConfig.Items[weaponId].Name
	end
	current.GroupTransparency = 0
	current.Visible = true
	local scale = current:FindFirstChildOfClass("UIScale")
	if scale then
		scale.Scale = REVEAL.BANNER_SLAM_SCALE
		TweenService:Create(scale, TweenInfo.new(REVEAL.BANNER_SLAM_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Scale = 1,
		}):Play()
	end
	task.delay(REVEAL.BANNER_SLAM_TIME * 0.5, function()
		if session == mySession then
			JuiceDirector.Shake(REVEAL.BANNER_SHAKE)
		end
	end)
end

local function hideBanner(instant: boolean)
	local current = banner
	if not current or not current.Visible then
		return
	end
	if instant then
		current.Visible = false
		return
	end
	local fade = TweenService:Create(current, TweenInfo.new(REVEAL.BANNER_FADE_TIME), { GroupTransparency = 1 })
	fade.Completed:Once(function(state)
		if state == Enum.PlaybackState.Completed then
			current.Visible = false
		end
	end)
	fade:Play()
end

local function showContinue()
	local label = continueLabel
	if not label then
		return
	end
	label.Text = if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
		then REVEAL.CONTINUE_TEXT_TOUCH
		else REVEAL.CONTINUE_TEXT
	label.TextTransparency = 1
	label.Visible = true
	TweenService:Create(label, TweenInfo.new(REVEAL.CONTINUE_FADE_TIME), { TextTransparency = 0 }):Play()
end

local function hideContinue()
	if continueLabel then
		continueLabel.Visible = false
	end
end

------------------------------------------------------------------------
-- The weapon on show
------------------------------------------------------------------------

-- A copy of the weapon to show, `size` studs along its longest side.
local function displayCopy(weaponId: string, size: number): Model?
	local config = WeaponsConfig.Items[weaponId]
	local template = config and ReplicatedStorage.Shared.Assets.Weapons:FindFirstChild(config.Model)
	if not template then
		return nil
	end
	local model = template:Clone() :: Model
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
		end
	end
	local _, extents = model:GetBoundingBox()
	local longest = math.max(extents.X, extents.Y, extents.Z)
	if longest > 0 then
		model:ScaleTo(model:GetScale() * size / longest)
	end
	return model
end

-- Energy pulled in from all round `centre` while the weapon charges.
local function chargeEmitter(parent: Instance, centre: Vector3): (BasePart, ParticleEmitter)
	local shell = Instance.new("Part")
	shell.Shape = Enum.PartType.Ball
	shell.Size = Vector3.one * REVEAL.CHARGE_RADIUS * 2
	shell.CFrame = CFrame.new(centre)
	shell.Transparency = 1
	shell.Anchored = true
	shell.CanCollide = false
	shell.CanQuery = false
	shell.CanTouch = false
	shell.Parent = parent
	local lifetime = 0.5
	local emitter = Instance.new("ParticleEmitter")
	emitter.Shape = Enum.ParticleEmitterShape.Sphere
	emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	emitter.ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward
	emitter.Color = ColorSequence.new(REVEAL.CHARGE_COLOR)
	emitter.LightEmission = 1
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(1, 0.45) })
	emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0), NumberSequenceKeypoint.new(1, 0.2) })
	emitter.Lifetime = NumberRange.new(lifetime)
	emitter.Speed = NumberRange.new(REVEAL.CHARGE_RADIUS / lifetime)
	emitter.Rate = REVEAL.CHARGE_PARTICLE_RATE
	emitter.LockedToPart = true
	emitter.Parent = shell
	return shell, emitter
end

local function makeRays(parent: Instance): { BasePart }
	local rays = {}
	for _ = 1, REVEAL.RAY_COUNT do
		local ray = effectPart(Enum.PartType.Block, REVEAL.RAY_COLOR, 1)
		ray.Size = Vector3.new(REVEAL.RAY_WIDTH, 0.05, 0.05)
		ray.Parent = parent
		table.insert(rays, ray)
	end
	return rays
end

-- The rays fan out round `centre`, across the camera's view.
local function placeRays(rays: { BasePart }, centre: Vector3, length: number, angle: number)
	local basis = CFrame.lookAt(centre, centre + TOWARD_CAMERA)
	for index, ray in rays do
		local around = angle + (index - 1) / #rays * math.pi * 2
		-- Alternating long and short, like a sunburst.
		local rayLength = length * (if index % 2 == 0 then 0.7 else 1)
		ray.Size = Vector3.new(REVEAL.RAY_WIDTH, math.max(rayLength, 0.05), 0.05)
		ray.CFrame = basis * CFrame.Angles(0, 0, around) * CFrame.new(0, rayLength / 2, 0)
	end
end

------------------------------------------------------------------------
-- The cutscene
------------------------------------------------------------------------

-- Plays the reveal of `weaponId`.
function WeaponRevealController.Play(weaponId: string)
	session += 1
	local mySession = session

	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local camera = Workspace.CurrentCamera
	-- Another cutscene (the cage drop) has the camera.
	if not character or not humanoid or humanoid.Health <= 0 or not root or (camera.CameraType == Enum.CameraType.Scriptable and not cameraTarget) then
		return
	end

	local folder = Instance.new("Folder")
	folder.Name = "WeaponReveal"
	folder.Parent = Workspace
	local dim = Instance.new("ColorCorrectionEffect")
	dim.Name = "WeaponRevealDim"
	dim.Parent = Lighting
	local display = displayCopy(weaponId, REVEAL.DISPLAY_SIZE)
	local hidingHeld = true
	local died = false
	local continued = false
	local inputConnection: RBXScriptConnection? = nil

	local heldConnection = RunService.Heartbeat:Connect(function()
		if hidingHeld and character.Parent then
			setHeldHidden(character, weaponId, true)
		end
	end)
	local diedConnection = humanoid.Died:Connect(function()
		died = true
		session += 1
	end)

	local function finish()
		heldConnection:Disconnect()
		diedConnection:Disconnect()
		if inputConnection then
			inputConnection:Disconnect()
		end
		if character.Parent then
			setHeldHidden(character, weaponId, false)
		end
		folder:Destroy()
		dim:Destroy()
		-- A newer reveal owns the camera, movement and screens now.
		if session == mySession or died then
			releaseCamera()
			unlockMovement()
			hideBanner(died)
			hideContinue()
		end
	end

	lockMovement(humanoid)
	if not cameraTarget then
		takeCamera()
	end
	local fromView = cameraTarget :: CFrame
	local startView = restoreView or fromView
	local origin = root.Position

	-- The weapon on the player's +Z side (short of a wall), the camera
	-- further along +Z looking back down -Z at it.
	local weaponAt = clearDistance(origin, TOWARD_CAMERA, REVEAL.WEAPON_DISTANCE, character)
	local weaponPosition = origin + TOWARD_CAMERA * weaponAt + UP * REVEAL.WEAPON_HEIGHT
	local cameraAt = clearDistance(weaponPosition, TOWARD_CAMERA, REVEAL.CAMERA_DISTANCE, character)
	local cameraPosition = weaponPosition + TOWARD_CAMERA * cameraAt + UP * REVEAL.CAMERA_HEIGHT
	local view = CFrame.lookAt(cameraPosition, cameraPosition - TOWARD_CAMERA)

	-- The weapon, placed each frame: spinning, at a scale of its full size.
	local spin = 0
	local fullScale = 1
	local boxOffset = CFrame.identity
	if display then
		local box = display:GetBoundingBox()
		boxOffset = box:ToObjectSpace(display:GetPivot())
		fullScale = display:GetScale()
	end
	local function place(position: Vector3, scale: number)
		if not display then
			return
		end
		local clamped = math.max(scale, 0.01)
		display:ScaleTo(fullScale * clamped)
		-- The box offset shrinks with the model.
		local offset = boxOffset.Rotation + boxOffset.Position * clamped
		display:PivotTo(CFrame.new(position) * CFrame.Angles(0, spin, 0) * DISPLAY_ROTATION * offset)
	end

	-- The camera moves to its spot, while the world dims.
	TweenService:Create(dim, TweenInfo.new(REVEAL.DIM_TIME), {
		Brightness = REVEAL.DIM_BRIGHTNESS,
		Saturation = REVEAL.DIM_SATURATION,
	}):Play()
	if not animate(mySession, REVEAL.CAMERA_IN_TIME, function(alpha)
		cameraTarget = fromView:Lerp(view, eased(alpha, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut))
	end) then
		return finish()
	end
	cameraTarget = view

	-- 1. Charge: a dark silhouette, spinning ever faster as energy pours in.
	if display then
		place(weaponPosition, 0.01)
		display.Parent = folder
		Tint.SetGlow(display, REVEAL.SILHOUETTE_COLOR, 0)
	end
	local shell, emitter = chargeEmitter(folder, weaponPosition)
	JuiceDirector.Push(REVEAL.CHARGE_PUSH, REVEAL.CHARGE_TIME, REVEAL.PEAK_HOLD, REVEAL.CAMERA_OUT_TIME)
	local nextBeat = 0
	local elapsed = 0
	if not animate(mySession, REVEAL.CHARGE_TIME, function(alpha, dt)
		elapsed += dt
		local speed = REVEAL.CHARGE_SPIN_START + (REVEAL.CHARGE_SPIN_END - REVEAL.CHARGE_SPIN_START) * alpha * alpha
		spin += math.rad(speed) * dt
		place(weaponPosition, eased(math.min(1, alpha * 4), Enum.EasingStyle.Back))
		if elapsed >= nextBeat then
			nextBeat = elapsed + REVEAL.BEAT_START + (REVEAL.BEAT_END - REVEAL.BEAT_START) * alpha
			JuiceDirector.PlaySound(REVEAL.BEAT_SOUND, nil, 1 + REVEAL.BEAT_PITCH_RISE * alpha)
			JuiceDirector.Shake(REVEAL.CHARGE_SHAKE * (0.3 + alpha))
		end
	end) then
		return finish()
	end
	emitter.Enabled = false
	task.delay(0.6, function()
		shell:Destroy()
	end)
	-- A beat of stillness at the peak, so the boom lands harder.
	if not animate(mySession, REVEAL.PEAK_HOLD, function()
		place(weaponPosition, 1)
	end) then
		return finish()
	end

	-- 2. Reveal: flash, boom, colour, the camera kicked back.
	flashScreen()
	JuiceDirector.Push(REVEAL.KICK_PUSH, REVEAL.KICK_TIME, 0, REVEAL.KICK_RECOVER)
	JuiceDirector.PlaySound(REVEAL.REVEAL_SOUND)
	JuiceDirector.PlaySound(REVEAL.REVEAL_STING)
	JuiceDirector.Shake(REVEAL.REVEAL_SHAKE)
	dim.Brightness = REVEAL.FLASH_BRIGHTNESS
	dim.Saturation = 0
	TweenService:Create(dim, TweenInfo.new(REVEAL.FADE_TIME), { Brightness = 0 }):Play()
	if display then
		Tint.SetGlow(display, REVEAL.GLOW_COLOR, REVEAL.GLOW_TRANSPARENCY)
		Tint.Flash(display, Color3.new(1, 1, 1), REVEAL.FADE_TIME)
	end
	Effects.Burst(weaponPosition, REVEAL.BURST_COLOR, REVEAL.BURST_PARTICLES)
	shockwave(folder, weaponPosition, TOWARD_CAMERA, REVEAL.SHOCKWAVE_SIZE, REVEAL.GLOW_COLOR, REVEAL.SHOCKWAVE_TIME)
	local beam = effectPart(Enum.PartType.Cylinder, REVEAL.GLOW_COLOR, REVEAL.BEAM_TRANSPARENCY)
	local beamBase = weaponPosition - TOWARD_CAMERA * 2 - UP * REVEAL.WEAPON_HEIGHT
	beam.Size = Vector3.new(REVEAL.BEAM_HEIGHT, REVEAL.BEAM_WIDTH, REVEAL.BEAM_WIDTH)
	beam.CFrame = CFrame.new(beamBase + UP * REVEAL.BEAM_HEIGHT / 2) * CFrame.Angles(0, 0, math.pi / 2)
	beam.Parent = folder
	local rays = makeRays(folder)
	local rayCentre = weaponPosition - TOWARD_CAMERA * 1.5
	for _, ray in rays do
		TweenService:Create(ray, TweenInfo.new(0.3), { Transparency = REVEAL.RAY_TRANSPARENCY }):Play()
	end

	-- 3. Showcase: the banner, then waiting on the player.
	showBanner(mySession, weaponId)
	if REVEAL.CONFETTI then
		ConfettiController.Play()
	end
	task.delay(REVEAL.CONTINUE_DELAY, function()
		if session ~= mySession then
			return
		end
		showContinue()
		inputConnection = UserInputService.InputBegan:Connect(function(input)
			if CONTINUE_INPUTS[input.UserInputType] or input.UserInputType.Name:find("^Gamepad") then
				continued = true
			end
		end)
	end)
	local shown = 0
	local rayAngle = 0
	while not continued do
		if session ~= mySession then
			return finish()
		end
		local dt = RunService.RenderStepped:Wait()
		shown += dt
		spin += math.rad(REVEAL.SHOW_SPIN_SPEED) * dt
		rayAngle += math.rad(REVEAL.RAY_SPIN_SPEED) * dt
		local bob = math.sin(os.clock() * 3) * 0.2
		-- Punched up big by the reveal, snapping back to size.
		local popped = math.min(1, shown / REVEAL.POP_TIME)
		local scale = REVEAL.POP_SCALE + (1 - REVEAL.POP_SCALE) * eased(popped, Enum.EasingStyle.Back)
		place(weaponPosition + UP * bob, scale)
		placeRays(rays, rayCentre, REVEAL.RAY_LENGTH * eased(math.min(1, shown / 0.3), Enum.EasingStyle.Back), rayAngle)
	end

	-- 4. Finale: it streaks into the hand, where the real one appears.
	hideBanner(false)
	hideContinue()
	for _, part in { beam, table.unpack(rays) } do
		TweenService:Create(part, TweenInfo.new(REVEAL.FADE_TIME), { Transparency = 1 }):Play()
	end
	local trailPart = display and display.PrimaryPart
	if trailPart then
		local a0 = Instance.new("Attachment")
		a0.Position = Vector3.new(0, trailPart.Size.Y / 2, 0)
		a0.Parent = trailPart
		local a1 = Instance.new("Attachment")
		a1.Position = Vector3.new(0, -trailPart.Size.Y / 2, 0)
		a1.Parent = trailPart
		local trail = Instance.new("Trail")
		trail.Attachment0 = a0
		trail.Attachment1 = a1
		trail.Color = ColorSequence.new(REVEAL.GLOW_COLOR)
		trail.LightEmission = 1
		trail.Lifetime = REVEAL.TRAIL_LIFETIME
		trail.Transparency = NumberSequence.new(0.2, 1)
		trail.MinLength = 0
		trail.Parent = trailPart
	end
	local hand = character:FindFirstChild("RightHand") :: BasePart?
	if not animate(mySession, REVEAL.FLY_TIME, function(alpha, dt)
		spin += math.rad(REVEAL.CHARGE_SPIN_END) * dt
		local target = if hand and hand.Parent then hand.Position else origin
		local t = eased(alpha, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		place(weaponPosition:Lerp(target, t), 1 - 0.75 * t)
	end) then
		return finish()
	end
	if display then
		display:Destroy()
	end
	hidingHeld = false
	setHeldHidden(character, weaponId, false)
	local landAt = if hand then hand.Position else origin
	Effects.Burst(landAt, REVEAL.BURST_COLOR, REVEAL.LAND_PARTICLES)
	local feet = origin - UP * (root.Size.Y / 2 + humanoid.HipHeight)
	-- In the Workspace: the folder goes before the ring has spread.
	shockwave(Workspace, feet, UP, REVEAL.LAND_RING_SIZE, REVEAL.GLOW_COLOR, REVEAL.SHOCKWAVE_TIME)
	JuiceDirector.PlaySound(REVEAL.LAND_SOUND)
	JuiceDirector.Shake(REVEAL.LAND_SHAKE)
	Tint.Flash(character, REVEAL.LAND_FLASH_COLOR, REVEAL.LAND_FLASH_TIME)

	-- The camera eases back to where it was.
	animate(mySession, REVEAL.CAMERA_OUT_TIME, function(alpha)
		cameraTarget = view:Lerp(startView, eased(alpha, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut))
	end)
	finish()
end

function WeaponRevealController.Start()
	UIRef.OnReady({ "Main", "WeaponReveal" }, function(resolved)
		banner = resolved :: CanvasGroup
		banner.Visible = false
	end)
	UIRef.OnReady({ "Main", "WeaponRevealContinue" }, function(resolved)
		continueLabel = resolved :: TextLabel
		continueLabel.Visible = false
	end)
	UIRef.OnReady({ "Main", "ClearFlash" }, function(resolved)
		flash = resolved :: Frame
	end)

	-- Keeps the continue prompt pulsing (its UIScale) while it's up.
	RunService.RenderStepped:Connect(function()
		local label = continueLabel
		local scale = label and label.Visible and label:FindFirstChildOfClass("UIScale")
		if scale then
			local pulse = 0.5 + 0.5 * math.sin(os.clock() * REVEAL.CONTINUE_PULSE_SPEED * math.pi)
			scale.Scale = 1 + REVEAL.CONTINUE_PULSE_SIZE * pulse
		end
	end)
end

return WeaponRevealController
