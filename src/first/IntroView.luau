--[[
	IntroView

	Drives ReplicatedFirst.IntroScreen: the bar, the tips, the Skip button, the
	fades and the "Presents" screen. It knows nothing about what is loading;
	init.client.luau tells it what to show. The loading screen's
	Loading.RescueArtwork.RescueScene is a ViewportFrame of Green Fields,
	framed by a camera made here (IntroConfig.Loading.RescueCamera): a
	Camera placed in Studio never reaches the client.
]]

local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local IntroView = {}
IntroView.__index = IntroView

local function fadeText(label: TextLabel, transparency: number, seconds: number)
	local info = TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(label, info, { TextTransparency = transparency }):Play()
	local stroke = label:FindFirstChildOfClass("UIStroke")
	if stroke then
		TweenService:Create(stroke, info, { Transparency = transparency }):Play()
	end
end

local function setTextTransparency(label: TextLabel, transparency: number)
	label.TextTransparency = transparency
	local stroke = label:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Transparency = transparency
	end
end

local function waitFor(parent: Instance, ...: string): any
	local node = parent
	for _, name in { ... } do
		node = node:WaitForChild(name)
	end
	return node
end

function IntroView.new(gui: ScreenGui, config)
	local self = setmetatable({
		Gui = gui,
		Config = config,
		Elapsed = 0,
		Target = 0,
		Displayed = 0,
		Tipping = true,
		Pulsing = false,
		PulseTime = 0,
		SkipListeners = {},
		SkipUsed = false,
	}, IntroView)

	self.Backdrop = waitFor(gui, "Backdrop")
	self.Fader = waitFor(gui, "Fader")
	self.Loading = waitFor(gui, "Loading")
	self.Title = waitFor(self.Loading, "GameTitle")
	self.TitleScale = waitFor(self.Title, "UIScale")
	self:_frameRescueScene(waitFor(self.Loading, "RescueArtwork", "RescueScene"))
	self.Status = waitFor(self.Loading, "Progress", "Status")
	self.Bar = waitFor(self.Loading, "Progress", "Bar")
	self.Fill = waitFor(self.Bar, "Fill")
	self.FillGradient = waitFor(self.Fill, "Color")
	self.Percent = waitFor(self.Bar, "Percent")
	self.Tip = waitFor(self.Loading, "Progress", "Tip")
	self.SkipFrame = waitFor(self.Loading, "SkipFrame")
	self.SkipScale = waitFor(self.SkipFrame, "UIScale")
	self.SkipButton = waitFor(self.SkipFrame, "Skip")
	self.SkipHover = waitFor(self.SkipButton, "Hovered", "Frame")

	self.Presents = waitFor(gui, "Presents")
	self.Logo = waitFor(self.Presents, "Logo")
	self.LogoScale = waitFor(self.Logo, "UIScale")
	self.PresentsText = waitFor(self.Presents, "PresentsText")
	self.Prompt = waitFor(self.Presents, "Prompt")
	self.PromptScale = waitFor(self.Prompt, "UIScale")

	self:_applyConfig()
	self:_connectSkip()

	self.Connection = RunService.Heartbeat:Connect(function(dt)
		self:_step(dt)
	end)
	task.spawn(self._runTips, self)

	return self
end

-- Gives the rescue scene its camera. It's made in code because Roblox
-- doesn't replicate Camera objects, so one authored in Studio is missing on
-- the client.
function IntroView:_frameRescueScene(viewport: ViewportFrame)
	local framing = self.Config.Loading.RescueCamera
	local camera = Instance.new("Camera")
	camera.Name = "RescueCamera"
	camera.FieldOfView = framing.FieldOfView
	camera.CFrame = CFrame.lookAt(framing.Eye, framing.Look)
	camera.Parent = viewport
	viewport.CurrentCamera = camera
end

function IntroView:_applyConfig()
	local config = self.Config
	local shine = config.Loading.BarShine

	self.Title.Text = config.Text.GameTitle
	waitFor(self.SkipButton, "Main", "TextLabel").Text = config.Text.Skip
	self.PresentsText.Text = config.Text.Presents
	self.Logo.Image = config.Logo.Image
	self.Logo.Visible = config.Logo.Image ~= ""

	local background = waitFor(self.Loading, "BackgroundImage")
	background.Image = config.Loading.BackgroundImage
	background.Visible = config.Loading.BackgroundImage ~= ""

	self.Fill.Size = UDim2.fromScale(0, 1)
	self.Percent.Text = "0%"
	self.Status.Text = ""
	self.Tip.Text = ""
	self.SkipFrame.Visible = false

	-- A band of light on a flat base, scrolled across the fill in _step.
	self.FillGradient.Rotation = shine.Rotation
	self.FillGradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, shine.Base),
		ColorSequenceKeypoint.new(0.4, shine.Base),
		ColorSequenceKeypoint.new(0.5, shine.Bright),
		ColorSequenceKeypoint.new(0.6, shine.Base),
		ColorSequenceKeypoint.new(1, shine.Base),
	})
end

function IntroView:_playSound(name: string?)
	if not name then
		return
	end
	local folder = SoundService:FindFirstChild("SFX")
	local sound = folder and folder:FindFirstChild(name)
	if sound and sound:IsA("Sound") then
		SoundService:PlayLocalSound(sound)
	end
end

function IntroView:_connectSkip()
	self.SkipButton.MouseEnter:Connect(function()
		self.SkipHover.Visible = true
		self:_playSound(self.Config.Sounds.SkipHover)
	end)
	self.SkipButton.MouseLeave:Connect(function()
		self.SkipHover.Visible = false
	end)
	self.SkipButton.Activated:Connect(function()
		self:TriggerSkip()
	end)
end

function IntroView:_step(dt: number)
	self.Elapsed += dt
	local loading = self.Config.Loading

	local alpha = 1 - math.exp(-loading.BarSpeed * dt)
	self.Displayed += (self.Target - self.Displayed) * alpha
	self.Fill.Size = UDim2.fromScale(math.clamp(self.Displayed, 0, 1), 1)
	self.Percent.Text = `{math.floor(math.clamp(self.Displayed, 0, 1) * 100 + 0.5)}%`

	-- Off the fill on one side, to off it on the other.
	local sweep = (self.Elapsed % loading.BarShine.Seconds) / loading.BarShine.Seconds
	self.FillGradient.Offset = Vector2.new(sweep * 2 - 1, 0)

	local breathe = loading.TitleBreathe
	self.TitleScale.Scale = 1 + math.sin(self.Elapsed * breathe.Speed) * breathe.Amplitude

	if self.Pulsing then
		self.PulseTime += dt
		local pulse = self.Config.Presents.PromptPulse
		self.PromptScale.Scale = 1 + math.sin(self.PulseTime * pulse.Speed) * pulse.Amplitude
	end
end

function IntroView:_runTips()
	local loading = self.Config.Loading
	local tips = loading.Tips
	if #tips == 0 then
		return
	end
	local index = math.random(1, #tips)
	while self.Tipping do
		self.Tip.Text = tips[index]
		setTextTransparency(self.Tip, 1)
		fadeText(self.Tip, 0, loading.TipFadeTime)
		task.wait(loading.TipSeconds)
		if not self.Tipping then
			break
		end
		fadeText(self.Tip, 1, loading.TipFadeTime)
		task.wait(loading.TipFadeTime)
		index = index % #tips + 1
	end
end

-- Real progress, 0 to 1. The bar never goes backwards.
function IntroView:SetProgress(fraction: number)
	self.Target = math.max(self.Target, math.clamp(fraction, 0, 1))
end

function IntroView:SetStatus(text: string)
	if self.Status.Text ~= text then
		self.Status.Text = text
	end
end

function IntroView:OnSkip(listener: () -> ())
	table.insert(self.SkipListeners, listener)
end

function IntroView:TriggerSkip()
	if self.SkipUsed or not self.SkipFrame.Visible then
		return
	end
	self.SkipUsed = true
	self:_playSound(self.Config.Sounds.Skip)
	for _, listener in self.SkipListeners do
		task.spawn(listener)
	end
end

function IntroView:ShowSkip()
	if self.SkipFrame.Visible then
		return
	end
	self.SkipFrame.Visible = true
	self.SkipScale.Scale = 0
	TweenService:Create(
		self.SkipScale,
		TweenInfo.new(self.Config.Skip.PopTime, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Scale = 1 }
	):Play()
end

-- Waits until the bar has visibly reached the end, or BarSettleTimeout.
function IntroView:SettleBar()
	self.Target = 1
	local deadline = os.clock() + self.Config.Loading.BarSettleTimeout
	while self.Displayed < 0.995 and os.clock() < deadline do
		RunService.Heartbeat:Wait()
	end
end

function IntroView:_fade(transparency: number)
	local tween = TweenService:Create(
		self.Fader,
		TweenInfo.new(self.Config.Presents.FadeTime, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut),
		{ BackgroundTransparency = transparency }
	)
	tween:Play()
	tween.Completed:Wait()
end

-- Fades through black to the logo. Returns once the logo and text are showing.
-- promptWillBeReady skips "Getting ready..." when the game is already ready.
function IntroView:ShowPresents(promptWillBeReady: boolean)
	local config = self.Config

	self:_fade(0)
	self.Tipping = false
	self.Loading.Visible = false

	self.Logo.ImageTransparency = 1
	self.LogoScale.Scale = config.Logo.PopFrom
	setTextTransparency(self.PresentsText, 1)
	setTextTransparency(self.Prompt, 1)
	self.Prompt.Text = config.Text.GettingReady
	self.Presents.Visible = true

	self:_fade(1)

	local logoInfo = TweenInfo.new(config.Logo.PopTime, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	TweenService:Create(self.LogoScale, logoInfo, { Scale = 1 }):Play()
	TweenService:Create(
		self.Logo,
		TweenInfo.new(config.Logo.PopTime * 0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ ImageTransparency = 0 }
	):Play()
	self:_playSound(config.Sounds.Logo)

	task.wait(config.Presents.TextDelay)
	fadeText(self.PresentsText, 0, config.Presents.TextFadeTime)
	task.wait(config.Presents.TextFadeTime)

	if not promptWillBeReady then
		fadeText(self.Prompt, config.Presents.PromptWaitingTransparency, config.Presents.PromptFadeTime)
	end
end

function IntroView:ShowPromptReady()
	local presents = self.Config.Presents
	self.Prompt.Text = self.Config.Text.PressToStart
	fadeText(self.Prompt, 0, presents.PromptFadeTime)
	self.PulseTime = 0
	self.Pulsing = true
end

-- Fades to black, calls whenBlack (hand the game back there), then reveals it.
function IntroView:Close(whenBlack: () -> ())
	self:_playSound(self.Config.Sounds.Start)
	self.Pulsing = false
	self:_fade(0)

	self.Presents.Visible = false
	self.Loading.Visible = false
	self.Backdrop.Visible = false
	whenBlack()

	self:_fade(1)
	self:Destroy()
end

function IntroView:Destroy()
	self.Tipping = false
	if self.Connection then
		self.Connection:Disconnect()
		self.Connection = nil
	end
	self.Gui:Destroy()
end

return IntroView
