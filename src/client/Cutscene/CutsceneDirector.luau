--[[
	CutsceneDirector

	Runs a cutscene: takes the camera and the screen, plays shots, fades, sounds
	and Skip, and gives everything back afterwards. Whatever a scene makes goes in
	director.Trove (or through Spawn, for background loops), so skipping can stop
	it wherever it has got to.

	Scenes just run in order and yield; Skip cancels their thread.

	Reads from StarterGui.Cutscene (each waited for at most Screen.GuiTimeout):
	  TopBar, BottomBar  letterbox bars
	  Fader              full-screen black for fades
	  Dust               the tan crash dust
	  SkipFrame          holds UIScale (its pop-in) and Skip (the button)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local CutsceneConfig = require(ReplicatedStorage.Shared.Configs.CutsceneConfig)
local TopBarPlusIcon = require(ReplicatedStorage.Shared.Packages.topbarplus)
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)
local HideHUDController = require(script.Parent.Parent.UI.HideHUDController)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local CAMERA_STEP = "CutsceneCamera"
local Screen = CutsceneConfig.Screen
local LocalPlayer = Players.LocalPlayer

local CutsceneDirector = {}
CutsceneDirector.__index = CutsceneDirector

-- `parent`'s child `name`, waiting at most Screen.GuiTimeout. Errors when it never
-- comes, so a missing piece of the Studio UI fails the cutscene instead of
-- hanging it.
local function requireChild(parent: Instance, name: string): any
	local child = parent:WaitForChild(name, Screen.GuiTimeout)
	if not child then
		error(`[Cutscene] {parent:GetFullName()}.{name} never arrived (is StarterGui.{Screen.GuiName} saved in the place?)`)
	end
	return child
end

-- Errors if StarterGui.Cutscene or one of its parts is missing; see requireChild.
function CutsceneDirector.new()
	local gui = requireChild(UIRef.PlayerGui(), Screen.GuiName)
	local skipFrame = requireChild(gui, "SkipFrame")
	local self = setmetatable({
		Gui = gui,
		Trove = Trove.new(),
		Origin = CutsceneConfig.Stage.Origin,
		TopBar = requireChild(gui, "TopBar"),
		BottomBar = requireChild(gui, "BottomBar"),
		Fader = requireChild(gui, "Fader"),
		Dust = requireChild(gui, "Dust"),
		SkipFrame = skipFrame,
		SkipScale = requireChild(skipFrame, "UIScale"),
		SkipButton = requireChild(skipFrame, "Skip"),
		Sounds = {},
		Shot = nil,
		ShotStartedAt = 0,
		Skipped = false,
		Finished = false,
		Thread = nil,
		DoneEvent = Instance.new("BindableEvent"),
	}, CutsceneDirector)
	return self
end

------------------------------------------------------------------------
-- Holding the game back
------------------------------------------------------------------------

function CutsceneDirector:_hideGame()
	self.HiddenCoreGui = {}
	for _, coreGuiType in Screen.HiddenCoreGui do
		if StarterGui:GetCoreGuiEnabled(coreGuiType) then
			StarterGui:SetCoreGuiEnabled(coreGuiType, false)
			table.insert(self.HiddenCoreGui, coreGuiType)
		end
	end

	HideHUDController.SetHold(Screen.HudHoldKey, true)
	TopBarPlusIcon.setTopbarEnabled(false)

	local backpack = UIRef.PlayerGui():FindFirstChild(Screen.BackpackGuiName)
	if backpack and backpack:IsA("ScreenGui") and backpack.Enabled then
		backpack.Enabled = false
		self.HiddenBackpack = backpack
	end

	local character = LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		self.SavedMovement = {
			Humanoid = humanoid,
			WalkSpeed = humanoid.WalkSpeed,
			JumpPower = humanoid.JumpPower,
			JumpHeight = humanoid.JumpHeight,
		}
		humanoid.WalkSpeed = 0
		humanoid.JumpPower = 0
		humanoid.JumpHeight = 0
	end
end

function CutsceneDirector:_restoreGame()
	for _, coreGuiType in self.HiddenCoreGui or {} do
		StarterGui:SetCoreGuiEnabled(coreGuiType, true)
	end
	HideHUDController.SetHold(Screen.HudHoldKey, false)
	TopBarPlusIcon.setTopbarEnabled(true)
	if self.HiddenBackpack then
		self.HiddenBackpack.Enabled = true
	end

	local saved = self.SavedMovement
	if saved and saved.Humanoid.Parent then
		saved.Humanoid.WalkSpeed = saved.WalkSpeed
		saved.Humanoid.JumpPower = saved.JumpPower
		saved.Humanoid.JumpHeight = saved.JumpHeight
	end
end

------------------------------------------------------------------------
-- Camera
------------------------------------------------------------------------

local function reviewSpeed(): number
	return if RunService:IsStudio() then CutsceneConfig.ReviewSpeed else 1
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

function CutsceneDirector:_evaluateShot(shot, alpha: number): (CFrame, number)
	local style = Enum.EasingStyle[shot.Easing or "Linear"]
	local direction = Enum.EasingDirection[shot.Direction or "InOut"]
	local eased = TweenService:GetValue(math.clamp(alpha, 0, 1), style, direction)

	local from, to = shot.From, shot.To
	if shot.Follow and self.FollowPart then
		local target = self.FollowPart.Position
		return CFrame.lookAt(target + from.Eye:Lerp(to.Eye, eased), target + from.Look:Lerp(to.Look, eased)),
			lerp(from.Fov, to.Fov, eased)
	end
	local origin = if shot.Crash then CutsceneConfig.Stage.CrashOrigin else self.Origin

	local eye
	if shot.Orbit then
		-- Round the point on a cylinder, so the camera never cuts across it.
		local fromOffset = from.Eye - shot.Orbit
		local toOffset = to.Eye - shot.Orbit
		local fromAngle = math.atan2(fromOffset.X, fromOffset.Z)
		local toAngle = math.atan2(toOffset.X, toOffset.Z)
		local angle = lerp(fromAngle, toAngle, eased)
		local radius = lerp(Vector2.new(fromOffset.X, fromOffset.Z).Magnitude, Vector2.new(toOffset.X, toOffset.Z).Magnitude, eased)
		eye = shot.Orbit + Vector3.new(math.sin(angle) * radius, lerp(fromOffset.Y, toOffset.Y, eased), math.cos(angle) * radius)
	else
		eye = from.Eye:Lerp(to.Eye, eased)
	end

	local look = from.Look:Lerp(to.Look, eased)
	return CFrame.lookAt(origin + eye, origin + look), lerp(from.Fov, to.Fov, eased)
end

function CutsceneDirector:_takeCamera()
	local camera = Workspace.CurrentCamera
	self.SavedFov = camera.FieldOfView
	camera.CameraType = Enum.CameraType.Scriptable
	RunService:UnbindFromRenderStep(CAMERA_STEP)
	RunService:BindToRenderStep(CAMERA_STEP, Enum.RenderPriority.Camera.Value, function()
		local shot = self.Shot
		if not shot then
			return
		end
		local cf, fov = self:_evaluateShot(shot, (os.clock() - self.ShotStartedAt) / (shot.Duration * reviewSpeed()))
		local current = Workspace.CurrentCamera
		current.CFrame = cf
		current.FieldOfView = fov
	end)
end

-- Back to the player's own camera, on whichever character they have now: after
-- a respawn mid-cutscene the camera's subject is still the old, destroyed
-- humanoid, and it wouldn't follow the new one.
function CutsceneDirector:_releaseCamera()
	RunService:UnbindFromRenderStep(CAMERA_STEP)
	local camera = Workspace.CurrentCamera
	local character = LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		camera.CameraSubject = humanoid
	end
	camera.CameraType = Enum.CameraType.Custom
	if self.SavedFov then
		camera.FieldOfView = self.SavedFov
	end
end

-- Cuts to the shot, without waiting for it.
function CutsceneDirector:StartShot(shot)
	self.Shot = shot
	self.ShotStartedAt = os.clock()
	if RunService:IsStudio() then
		LocalPlayer:SetAttribute("CutsceneShot", shot.Name)
	end
end

-- Yields until the shot started last has run its length.
function CutsceneDirector:FinishShot()
	local shot = self.Shot
	local remaining = shot.Duration * reviewSpeed() - (os.clock() - self.ShotStartedAt)
	if remaining > 0 then
		task.wait(remaining)
	end
end

function CutsceneDirector:PlayShot(shot)
	self:StartShot(shot)
	self:FinishShot()
end

-- Scene time to real time: the same as the shots, so action stays in sync with
-- them at any ReviewSpeed.
function CutsceneDirector:T(seconds: number): number
	return seconds * reviewSpeed()
end

function CutsceneDirector:Wait(seconds: number)
	task.wait(self:T(seconds))
end

------------------------------------------------------------------------
-- Screen
------------------------------------------------------------------------

function CutsceneDirector:_tween(instance: Instance, seconds: number, goal, style: Enum.EasingStyle?): Tween
	local tween = TweenService:Create(instance, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), goal)
	tween:Play()
	return tween
end

function CutsceneDirector:FadeIn()
	self:_tween(self.Fader, Screen.FadeTime, { BackgroundTransparency = 1 })
end

function CutsceneDirector:FadeOut()
	local tween = self:_tween(self.Fader, Screen.FadeTime, { BackgroundTransparency = 0 })
	tween.Completed:Wait()
end

-- The tan dust that fills the screen when the hero crashes.
function CutsceneDirector:SetDust(transparency: number, seconds: number)
	self:_tween(self.Dust, seconds, { BackgroundTransparency = transparency })
end

function CutsceneDirector:_setBars(height: number, seconds: number)
	self:_tween(self.TopBar, seconds, { Size = UDim2.fromScale(1, height) })
	self:_tween(self.BottomBar, seconds, { Size = UDim2.fromScale(1, height) })
end

function CutsceneDirector:_connectSkip()
	self.Trove:Connect(self.SkipButton.Activated, function()
		self:Skip()
	end)
	self.Trove:Connect(UserInputService.InputBegan, function(input, gameProcessed)
		if not gameProcessed and table.find(Screen.SkipKeys, input.KeyCode) and self.SkipFrame.Visible then
			self:Skip()
		end
	end)
	self:Spawn(function()
		task.wait(Screen.SkipDelay)
		self.SkipScale.Scale = 0
		self.SkipFrame.Visible = true
		TweenService:Create(
			self.SkipScale,
			TweenInfo.new(Screen.SkipPopTime, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Scale = 1 }
		):Play()
	end)
end

------------------------------------------------------------------------
-- Sound
------------------------------------------------------------------------

function CutsceneDirector:_newSound(name: string): Sound
	local spec = CutsceneConfig.Sounds[name]
	local source: Instance? = SoundService:FindFirstChild("SFX")
	for _, part in string.split(spec.Sfx, "/") do
		source = source and source:FindFirstChild(part)
	end
	local sound
	if source and source:IsA("Sound") then
		sound = source:Clone()
	else
		warn(`[Cutscene] no sound at SoundService.SFX.{spec.Sfx}`)
		sound = Instance.new("Sound")
	end
	sound.Name = `Cutscene{name}`
	sound.Volume = spec.Volume or 1
	sound.PlaybackSpeed = spec.Pitch or 1
	sound.Looped = spec.Looped == true
	sound.Parent = SoundService
	self.Trove:Add(sound)
	return sound
end

-- A looping sound is one Sound, so StopSound can find it. A one-shot gets its own
-- copy every time: replaying a single Sound restarts it and cuts off the last play.
function CutsceneDirector:PlaySound(name: string)
	local spec = CutsceneConfig.Sounds[name]
	if spec.Looped then
		local loop = self.Sounds[name] or self:_newSound(name)
		self.Sounds[name] = loop
		loop:Play()
		return
	end

	local sound = self:_newSound(name)
	if spec.PitchVariation then
		sound.PlaybackSpeed = (spec.Pitch or 1) + (math.random() * 2 - 1) * spec.PitchVariation
	end
	sound.Ended:Once(function()
		sound:Destroy()
	end)
	sound:Play()
end

function CutsceneDirector:StopSound(name: string)
	local sound = self.Sounds[name]
	if sound then
		sound:Stop()
	end
end

------------------------------------------------------------------------
-- Running
------------------------------------------------------------------------

-- For loops that run beside the shots; stopped with everything else.
function CutsceneDirector:Spawn(callback: () -> ()): thread
	local thread = task.spawn(callback)
	self.Trove:Add(thread)
	return thread
end

function CutsceneDirector:Skip()
	if self.Skipped or self.Finished then
		return
	end
	self.Skipped = true
	if self.Thread then
		task.cancel(self.Thread)
	end
	self.DoneEvent:Fire()
end

-- Everything that must be up before the first frame shows.
function CutsceneDirector:Prepare()
	self.Gui.Enabled = true
	self.Fader.BackgroundTransparency = 0
	self:_hideGame()
	self:_takeCamera()
	self:_setBars(Screen.BarHeight, Screen.BarTime)
	self:_connectSkip()
end

-- Plays `sequence` and yields until it ends or is skipped. A scene that errors
-- (a missing asset, a rig without a RightHand) ends the cutscene early as if it
-- had finished, with a warning, instead of leaving the player on a frozen shot.
function CutsceneDirector:Run(sequence: () -> ())
	if self.Skipped then -- pressed while the set was still being built
		return
	end
	self.Thread = task.spawn(function()
		local ok, err = xpcall(sequence, debug.traceback)
		if not ok then
			warn(`[Cutscene] a scene errored, ending the cutscene early: {err}`)
		end
		self.Finished = true
		self.DoneEvent:Fire()
	end)
	if not self.Finished and not self.Skipped then
		self.DoneEvent.Event:Wait()
	end
end

-- Gives everything back behind a fade. Safe to call after an error.
function CutsceneDirector:Close()
	self.SkipFrame.Visible = false
	self:FadeOut()
	self.Trove:Clean()
	self.Shot = nil
	self:_releaseCamera()
	self:_setBars(0, 0)
	self.Dust.BackgroundTransparency = 1
	self:_restoreGame()
	self:FadeIn()
	task.wait(Screen.FadeTime)
	self.Gui.Enabled = false
	self.DoneEvent:Destroy()
end

return CutsceneDirector
