--[[
	LockpickController

	The lockpicking minigame on screen (LockpickService starts a session when
	the player triggers a lock's prompt). An arrow runs round a ring of
	segments; the yellow ones are the zone, the green ones its PERFECT
	middle. Space, a click or tap, or gamepad A stops it: the result pops over
	the ring and the bar fills (or drops on a miss), then a new zone appears
	and the arrow runs the other way, a little faster. At 100% the lock opens.

	Every press is judged here at once by the same rules as the server
	(Shared.Combat.Lockpick), so the feedback has no delay; the server's
	judgement (Judged) then settles the progress and the next round.
	Movement and attacks are held while picking (MovementLock and
	WeaponController.SetBusy, key "Lockpick"); X,
	Backspace or gamepad B gives up. Settings: LockpickConfig.

	Reads from StarterGui.Lockpick (Studio):
	  TapArea                  a full-screen transparent button (taps, clicks)
	  Panel { UIScale, Title, Result { UIScale }, Ring { SegmentTemplate,
	          Pivot { Needle } }, Bar { Fill }, Percent, Gain, Hint, Close }
	SegmentTemplate is cloned once per segment round the ring.
]]

--//Services
local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

--//Configs
local LockpickConfig = require(ReplicatedStorage.Shared.Configs.LockpickConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local GuiScaleUtils = require(ReplicatedStorage.Shared.Packages.GuiScaleUtils)
local HapticUtils = require(ReplicatedStorage.Shared.Packages.HapticUtils)
local InputDevice = require(ReplicatedStorage.Shared.Packages.InputDevice)
local MovementLock = require(ReplicatedStorage.Shared.Packages.MovementLock)
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Modules
local JuiceDirector = require(ReplicatedStorage.Shared.Combat.Juice.JuiceDirector)
local Lockpick = require(ReplicatedStorage.Shared.Combat.Lockpick)

--//Controllers
local UIRef = require(script.Parent.Parent.UI.UIRef)
local WeaponController = require(script.Parent.Parent.Combat.WeaponController)

local UI = LockpickConfig.UI
local REMOTES = RemoteConfig.Lockpick
local LOCK_KEY = "Lockpick"
local PRESS_ACTION = "LockpickPress"
local CANCEL_ACTION = "LockpickCancel"

type Session = {
	Id: string,
	Settings: any,
	Seed: number,
	Round: Lockpick.Round,
	Progress: number,
	-- The zone the ring is coloured for (a round's index).
	Painted: number,
	Closing: boolean,
}

local LockpickController = {}

local session: Session? = nil
local gui: ScreenGui
local panel: Frame
local segments: { Frame } = {}
local pivot: GuiObject
local fill: Frame
local percent: TextLabel
local gain: TextLabel
local result: TextLabel
local hint: TextLabel
local title: TextLabel
local tapArea: GuiButton
local ringScale: UIScale

local function serverNow(): number
	return Workspace:GetServerTimeNow()
end

local function angleGap(a: number, b: number): number
	local d = (a - b) % 360
	return math.min(d, 360 - d)
end

local function buildRing(ring: Frame)
	local template = ring:WaitForChild("SegmentTemplate") :: Frame
	for i = 1, UI.SEGMENTS do
		local angle = (i - 0.5) / UI.SEGMENTS * 360
		local radians = math.rad(angle)
		local segment = template:Clone()
		segment.Name = `Segment{i}`
		segment.AnchorPoint = Vector2.new(0.5, 0.5)
		segment.Position = UDim2.fromScale(0.5 + math.sin(radians) * UI.RING_RADIUS, 0.5 - math.cos(radians) * UI.RING_RADIUS)
		segment.Rotation = angle
		segment.Visible = true
		segment.Parent = ring
		segments[i] = segment
	end
end

-- Colours the ring for `round`'s zone.
local function paint(round: Lockpick.Round, settings)
	for i, segment in segments do
		local angle = (i - 0.5) / UI.SEGMENTS * 360
		local off = angleGap(angle, round.ZoneCenter)
		segment.BackgroundColor3 = if off <= settings.PerfectWidth / 2
			then UI.RESULT_COLOR.Perfect
			elseif off <= settings.GoodWidth / 2 then UI.RESULT_COLOR.Good
			else UI.IDLE_COLOR
	end
end

local function showProgress(progress: number)
	TweenService:Create(fill, TweenInfo.new(UI.FILL_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = UDim2.fromScale(math.clamp(progress, 0, 1), 1),
	}):Play()
	percent.Text = `{math.floor(progress * 100 + 0.5)}%`
end

local function showResult(outcome: Lockpick.Outcome, change: number)
	local color = UI.RESULT_COLOR[outcome]
	result.Text = UI.RESULT_TEXT[outcome]
	result.TextColor3 = color
	result.Visible = true
	GuiScaleUtils.Pop(result, UI.RESULT_POP_FROM, UI.RESULT_POP_TIME)
	local amount = math.floor(math.abs(change) * 100 + 0.5)
	gain.Text = TextTemplate.Fill(if change >= 0 then UI.GAIN_TEXT else UI.LOSS_TEXT, { amount = amount })
	gain.TextColor3 = color
	gain.Visible = true
	ringScale.Scale = UI.PRESS_PUNCH
	TweenService:Create(ringScale, TweenInfo.new(UI.PRESS_PUNCH_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

local function close()
	local current = session
	if not current or current.Closing then
		return
	end
	current.Closing = true
	ContextActionService:UnbindAction(PRESS_ACTION)
	ContextActionService:UnbindAction(CANCEL_ACTION)
	MovementLock.Unlock(LOCK_KEY)
	WeaponController.SetBusy(LOCK_KEY, false)
	tapArea.Visible = false
	local scale = GuiScaleUtils.Ensure(panel)
	local tween = TweenService:Create(scale, TweenInfo.new(UI.CLOSE_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Scale = 0 })
	tween:Play()
	tween.Completed:Connect(function()
		if session == current then
			session = nil
			panel.Visible = false
		end
	end)
end

local function press()
	local current = session
	if not current or current.Closing then
		return
	end
	local now = serverNow()
	local round = current.Round
	if now < round.Start then
		return
	end
	local settings = current.Settings
	local outcome = Lockpick.Judge(settings, round, now)
	local before = current.Progress
	current.Progress = Lockpick.Apply(settings, before, outcome)
	current.Round = Lockpick.Next(settings, current.Seed, round, now, current.Progress)
	Net:RemoteEvent(REMOTES.Press.Name):FireServer(current.Id, now)

	showResult(outcome, current.Progress - before)
	showProgress(current.Progress)
	JuiceDirector.Shake(UI.SHAKE[outcome])
	JuiceDirector.PlaySound(UI.PRESS_SOUND)
	if outcome == "Perfect" then
		local pitch = UI.PERFECT_PITCH.Min + (UI.PERFECT_PITCH.Max - UI.PERFECT_PITCH.Min) * current.Progress
		JuiceDirector.PlaySound(UI.RESULT_SOUND.Perfect, 0, pitch)
	else
		JuiceDirector.PlaySound(UI.RESULT_SOUND[outcome])
	end
	HapticUtils.Play(if outcome == "Miss" then UI.HAPTIC.Miss else UI.HAPTIC.Hit)
end

local function cancel()
	local current = session
	if current and not current.Closing then
		Net:RemoteEvent(REMOTES.Cancel.Name):FireServer(current.Id)
		close()
	end
end

local function onStarted(id: string, kind: string, seed: number, startedAt: number, progress: number)
	local settings = LockpickConfig.Get(kind)
	local round = Lockpick.First(settings, seed, startedAt, progress)
	session = { Id = id, Settings = settings, Seed = seed, Round = round, Progress = progress, Painted = 0, Closing = false }

	title.Text = settings.Title
	hint.Text = UI.HINT_TEXT[InputDevice.Current()]
	result.Visible = false
	gain.Visible = false
	fill.Size = UDim2.fromScale(progress, 1)
	percent.Text = `{math.floor(progress * 100 + 0.5)}%`
	panel.Visible = true
	tapArea.Visible = true
	GuiScaleUtils.Pop(panel, UI.POP_FROM, UI.POP_TIME)
	MovementLock.Lock(LOCK_KEY)
	-- No attacking while the hands are on the lock (a click is a press here).
	WeaponController.SetBusy(LOCK_KEY, true)

	-- Above the character's jump and the weapon's attack while it's open.
	ContextActionService:BindActionAtPriority(PRESS_ACTION, function(_, state)
		if state == Enum.UserInputState.Begin then
			press()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value + 100, Enum.KeyCode.Space, Enum.KeyCode.ButtonA)
	ContextActionService:BindActionAtPriority(CANCEL_ACTION, function(_, state)
		if state == Enum.UserInputState.Begin then
			cancel()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value + 100, Enum.KeyCode.Backspace, Enum.KeyCode.ButtonB)
end

local function onJudged(id: string, _outcome: string, progress: number, _at: number, index: number, start: number, startAngle: number)
	local current = session
	-- A late answer to an earlier press (a slow connection, pressed again
	-- since) would set the arrow back.
	if not current or current.Id ~= id or index < current.Round.Index then
		return
	end
	-- The server's word: the same as guessed unless a press was clamped.
	current.Progress = progress
	current.Round = Lockpick.Round(current.Settings, current.Seed, index, start, startAngle, progress)
	showProgress(progress)
end

local function onEnded(id: string, reason: string)
	local current = session
	if not current or current.Id ~= id then
		return
	end
	if reason == "Unlocked" then
		showProgress(1)
		JuiceDirector.PlaySound(UI.UNLOCK_SOUND)
		task.delay(UI.UNLOCKED_HOLD, function()
			if session == current then
				close()
			end
		end)
	else
		close()
	end
end

local function step()
	local current = session
	if not current then
		return
	end
	local now = serverNow()
	local round = current.Round
	pivot.Rotation = Lockpick.AngleAt(round, now)
	-- The new zone shows as its round starts; the last one stays through the
	-- pause, so the stopped arrow reads against it.
	if now >= round.Start and current.Painted ~= round.Index then
		current.Painted = round.Index
		paint(round, current.Settings)
		result.Visible = false
		gain.Visible = false
	end
end

-- Whether the local player is in the middle of picking a lock.
function LockpickController.IsPicking(): boolean
	return session ~= nil
end

function LockpickController.Start()
	UIRef.OnReady({ "Lockpick" }, function(resolved)
		gui = resolved :: ScreenGui
		tapArea = gui:WaitForChild("TapArea") :: GuiButton
		panel = gui:WaitForChild("Panel") :: Frame
		title = panel:WaitForChild("Title") :: TextLabel
		result = panel:WaitForChild("Result") :: TextLabel
		local ring = panel:WaitForChild("Ring") :: Frame
		pivot = ring:WaitForChild("Pivot") :: GuiObject
		ringScale = GuiScaleUtils.Ensure(ring)
		fill = panel:WaitForChild("Bar"):WaitForChild("Fill") :: Frame
		percent = panel:WaitForChild("Percent") :: TextLabel
		gain = panel:WaitForChild("Gain") :: TextLabel
		hint = panel:WaitForChild("Hint") :: TextLabel
		local closeButton = panel:WaitForChild("Close") :: GuiButton
		buildRing(ring)
		panel.Visible = false
		tapArea.Visible = false

		tapArea.Activated:Connect(press)
		closeButton.Activated:Connect(cancel)
		Net:Connect(REMOTES.Started.Name, onStarted)
		Net:Connect(REMOTES.Judged.Name, onJudged)
		Net:Connect(REMOTES.Ended.Name, onEnded)
		RunService.RenderStepped:Connect(step)
	end)
end

return LockpickController
