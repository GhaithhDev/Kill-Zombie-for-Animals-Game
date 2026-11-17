--[[
	JuiceDirector

	Client-side owner of the effects that every hit would otherwise pile on at
	once: camera shake and push, hit-stop, slow motion, sounds and damage
	numbers. Juice components ask it for an effect and it caps, blends and
	merges them, so auto-attacking into a crowd stays readable instead of
	shaking the screen apart.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

--//Packages
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local Signal = require(ReplicatedStorage.Shared.Packages.Signal)
local SoundUtils = require(ReplicatedStorage.Shared.Packages.SoundUtils)

local JuiceDirector = {}

------------------------------------------------------------------------
-- Screen shake
------------------------------------------------------------------------

-- Shake is "trauma" from 0 to 1: every request adds to it, it drains over
-- time, and the camera moves by trauma squared, so small shakes stay subtle
-- and stacked ones are capped instead of multiplying.
local MAX_TRAUMA = 1
local TRAUMA_DECAY = 2.5 -- per second
local MAX_SHAKE_ANGLE = math.rad(2.5)
local SHAKE_FREQUENCY = 22

local trauma = 0
local cameraBound = false

-- The camera push (Push): studs forward, and when it eases in, holds and
-- eases out.
local push = { Studs = 0, Start = 0, In = 0, Hold = 0, Out = 0 }
-- Studs the camera was pushed forward this frame (AppliedPush).
local appliedPush = 0

local function pushAmount(now: number): number
	local elapsed = now - push.Start
	if push.Studs == 0 or elapsed < 0 then
		return 0
	end
	if elapsed < push.In then
		return push.Studs * TweenService:GetValue(elapsed / push.In, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	end
	elapsed -= push.In + push.Hold
	if elapsed <= 0 then
		return push.Studs
	end
	if elapsed >= push.Out then
		push.Studs = 0
		return 0
	end
	return push.Studs * (1 - TweenService:GetValue(elapsed / push.Out, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut))
end

local function updateCamera(dt: number)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local forward = pushAmount(os.clock())
	appliedPush = forward
	if forward ~= 0 then
		camera.CFrame += camera.CFrame.LookVector * forward
	end

	if trauma <= 0 then
		return
	end
	trauma = math.max(0, trauma - TRAUMA_DECAY * dt)
	local strength = trauma * trauma * MAX_SHAKE_ANGLE
	local t = os.clock() * SHAKE_FREQUENCY
	camera.CFrame *= CFrame.Angles(
		strength * math.noise(t, 1.3),
		strength * math.noise(t, 7.1),
		strength * 0.5 * math.noise(t, 13.7)
	)
end

local function bindCamera()
	if not cameraBound then
		cameraBound = true
		-- Right after the camera scripts, so the offset rides on top of this
		-- frame's camera instead of feeding into the next one.
		RunService:BindToRenderStep("JuiceDirectorCamera", Enum.RenderPriority.Camera.Value + 1, updateCamera)
	end
end

function JuiceDirector.Shake(amount: number)
	bindCamera()
	trauma = math.min(MAX_TRAUMA, trauma + amount)
end

-- Moves the camera `studs` along where it looks, easing in over inTime,
-- holding for holdTime, then easing back over outTime. A newer push replaces
-- one still running.
function JuiceDirector.Push(studs: number, inTime: number, holdTime: number, outTime: number)
	bindCamera()
	push.Studs = studs
	push.Start = os.clock()
	push.In = math.max(inTime, 0.001)
	push.Hold = holdTime
	push.Out = math.max(outTime, 0.001)
end

-- Studs this frame's push moved the camera along its look direction, for
-- code that measures the camera after it (FirstPersonView, bound later in
-- the render step) and wants where the camera scripts put it.
function JuiceDirector.AppliedPush(): number
	return appliedPush
end

------------------------------------------------------------------------
-- Slow motion
------------------------------------------------------------------------

-- Roblox can't slow the whole world, so slow motion is a time scale that the
-- effects worth slowing multiply their dt by: enemy movement, projectiles,
-- death pops and flings, kill orbs and new particles.
local slowScale = 1
local slowHoldUntil = 0
local slowEase = 0

-- Time runs at `scale` for holdTime seconds, then eases back to normal over
-- easeTime.
function JuiceDirector.SlowMo(scale: number, holdTime: number, easeTime: number)
	slowScale = scale
	slowHoldUntil = os.clock() + holdTime
	slowEase = math.max(easeTime, 0.001)
end

-- 1 normally, less during slow motion.
function JuiceDirector.TimeScale(): number
	local since = os.clock() - slowHoldUntil
	if since <= 0 then
		return slowScale
	end
	if since >= slowEase then
		return 1
	end
	return slowScale + (1 - slowScale) * TweenService:GetValue(since / slowEase, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
end

------------------------------------------------------------------------
-- Hit-stop
------------------------------------------------------------------------

local frozen = false
local frozenUntil = 0

-- Fires true when a hit-stop starts and false when it ends. Whatever should
-- pause (the swing animation, enemy movement) listens to this.
JuiceDirector.Frozen = Signal.new()

function JuiceDirector.IsFrozen(): boolean
	return frozen
end

function JuiceDirector.HitStop(duration: number)
	frozenUntil = math.max(frozenUntil, os.clock() + duration)
	if not frozen then
		frozen = true
		JuiceDirector.Frozen:Fire(true)
	end

	task.delay(duration, function()
		if frozen and os.clock() >= frozenUntil then
			frozen = false
			JuiceDirector.Frozen:Fire(false)
		end
	end)
end

------------------------------------------------------------------------
-- Sounds
------------------------------------------------------------------------

-- What SoundController.PlayLocalSound takes: a sound under SoundService.SFX
-- by name or "Folder/Name" path, or { Path = ..., StartAt = seconds,
-- Duration = seconds, FadeOut = seconds } (Duration cuts a long sound short).
export type SoundSpec = string | { Path: string, StartAt: number?, Duration: number?, FadeOut: number? }

-- Supplied by the client (SoundController.PlayLocalSound), so sounds go
-- through the same player the SFX volume setting applies to without this
-- shared module reaching into client code.
local soundPlayer: ((SoundSpec) -> Sound?)? = nil

function JuiceDirector.SetSoundPlayer(player: (SoundSpec) -> Sound?)
	soundPlayer = player
end

-- `speed` multiplies its playback speed (its pitch), before any random
-- variation. A list of sounds plays one at random, so a run of the same hit
-- doesn't repeat. Returns the playing Sound, for a caller that loops or stops
-- it (it's destroyed when it ends, so a looped one is the caller's to destroy).
function JuiceDirector.PlaySound(spec: SoundSpec | { SoundSpec }, pitchVariation: number?, speed: number?): Sound?
	if not soundPlayer then
		return nil
	end
	-- A { Path = ... } spec has no [1], so only a list is picked from.
	if typeof(spec) == "table" and (spec :: any)[1] ~= nil then
		local list = spec :: { SoundSpec }
		spec = list[math.random(#list)]
	end

	local playing = soundPlayer(spec :: SoundSpec)
	if playing and speed then
		playing.PlaybackSpeed *= speed
	end
	if playing and pitchVariation and pitchVariation > 0 then
		playing.PlaybackSpeed *= 1 + (math.random() * 2 - 1) * pitchVariation
	end
	return playing
end

-- Stops a sound PlaySound returned, fading it out over `fade` seconds, and
-- destroys it: what an effect does with its looped or long sound when the
-- effect is over. Safe with nil.
function JuiceDirector.StopSound(sound: Sound?, fade: number)
	SoundUtils.FadeOut(sound, fade)
end

------------------------------------------------------------------------
-- Damage numbers
------------------------------------------------------------------------

-- Hits on the same enemy within MERGE_WINDOW of each other add into one
-- growing number instead of stacking a new label per hit.
local MERGE_WINDOW = 0.6
local FADE_TIME = 0.45
local NORMAL_COLOR = Color3.fromRGB(255, 255, 255)
local KILL_COLOR = Color3.fromRGB(255, 205, 60)

local POP_TWEEN = TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local FADE_TWEEN = TweenInfo.new(FADE_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

type NumberEntry = {
	Anchor: Attachment,
	Gui: BillboardGui,
	Label: TextLabel,
	Stroke: UIStroke,
	Scale: UIScale,
	Total: number,
	LastAt: number,
}

local numbers: { [any]: NumberEntry } = setmetatable({}, { __mode = "k" }) :: any

local function createNumber(position: Vector3): NumberEntry
	-- Anchored to a point in the world rather than to the enemy, so the number
	-- outlives an enemy that dies on the hit that made it.
	local anchor = Instance.new("Attachment")
	anchor.WorldPosition = position + Vector3.new((math.random() - 0.5) * 1.5, 0, 0)
	anchor.Parent = Workspace.Terrain

	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(140, 50)
	gui.StudsOffset = Vector3.new(0, 1.5, 0)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 150
	gui.Parent = anchor

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = NORMAL_COLOR
	label.Parent = gui

	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2.5
	stroke.Color = Color3.new(0, 0, 0)
	stroke.Parent = label

	local scale = Instance.new("UIScale")
	scale.Parent = label

	return {
		Anchor = anchor,
		Gui = gui,
		Label = label,
		Stroke = stroke,
		Scale = scale,
		Total = 0,
		LastAt = 0,
	}
end

local function fadeNumber(key: any, entry: NumberEntry)
	if numbers[key] == entry then
		numbers[key] = nil
	end
	TweenService:Create(entry.Gui, FADE_TWEEN, { StudsOffset = entry.Gui.StudsOffset + Vector3.new(0, 2, 0) }):Play()
	TweenService:Create(entry.Label, FADE_TWEEN, { TextTransparency = 1 }):Play()
	TweenService:Create(entry.Stroke, FADE_TWEEN, { Transparency = 1 }):Play()
	task.delay(FADE_TIME, function()
		entry.Anchor:Destroy()
	end)
end

-- `key` is whatever identifies the thing that was hit (the enemy), so its
-- hits merge together.
function JuiceDirector.DamageNumber(key: any, amount: number, position: Vector3, isKill: boolean?)
	local now = os.clock()
	local entry = numbers[key]
	if not entry or now - entry.LastAt > MERGE_WINDOW then
		entry = createNumber(position)
		numbers[key] = entry
	end

	entry.Total += amount
	entry.LastAt = now
	entry.Label.Text = NumberFormat.Format(entry.Total)
	if isKill then
		entry.Label.TextColor3 = KILL_COLOR
	end

	entry.Scale.Scale = if isKill then 1.9 else 1.5
	TweenService:Create(entry.Scale, POP_TWEEN, { Scale = 1 }):Play()

	local stamp = now
	task.delay(MERGE_WINDOW, function()
		if entry.LastAt == stamp then
			fadeNumber(key, entry)
		end
	end)
end

return JuiceDirector
