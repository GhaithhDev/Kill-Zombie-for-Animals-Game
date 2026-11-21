--[[
	JuiceDirector

	Client-side owner of the effects that every hit would otherwise pile on at
	once: camera shake and push, hit-stop, slow motion, sounds and damage
	numbers. Juice components ask it for an effect and it caps, blends and
	merges them, so auto-attacking into a crowd stays readable instead of
	shaking the screen apart.

	A critical hit's number is its own, bigger and coloured: a clone of
	Shared.Assets.BillBoards.CritDamageNumber (Studio: a BillboardGui holding
	Holder{UIScale, Tag, Number}), styled in Studio and timed by
	CritConfig.NUMBER.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

--//Configs
local CritConfig = require(ReplicatedStorage.Shared.Configs.CritConfig)
local DamageNumberConfig = require(ReplicatedStorage.Shared.Configs.DamageNumberConfig)

--//Packages
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local Signal = require(ReplicatedStorage.Shared.Packages.Signal)
local SoundUtils = require(ReplicatedStorage.Shared.Packages.SoundUtils)

--//Modules
local NumberPlacement = require(script.Parent.NumberPlacement)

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
-- growing number instead of stacking a new label per hit. Each new number is
-- placed round the enemy's outline (NumberPlacement), not on top of it.
local MERGE_WINDOW = DamageNumberConfig.MERGE_WINDOW
local FADE_TIME = DamageNumberConfig.FADE_TIME
local KILL_COLOR = DamageNumberConfig.KILL_COLOR

local POP_TWEEN = TweenInfo.new(DamageNumberConfig.POP_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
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
	anchor.WorldPosition = position
	anchor.Parent = Workspace.Terrain

	local gui = Instance.new("BillboardGui")
	gui.Size = DamageNumberConfig.SIZE
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = DamageNumberConfig.MAX_DISTANCE
	gui.Parent = anchor

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = DamageNumberConfig.NORMAL_COLOR
	label.Parent = gui

	local stroke = Instance.new("UIStroke")
	stroke.Thickness = DamageNumberConfig.STROKE_THICKNESS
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
	TweenService:Create(entry.Gui, FADE_TWEEN, { StudsOffset = entry.Gui.StudsOffset + Vector3.new(0, DamageNumberConfig.FADE_RISE, 0) }):Play()
	TweenService:Create(entry.Label, FADE_TWEEN, { TextTransparency = 1 }):Play()
	TweenService:Create(entry.Stroke, FADE_TWEEN, { Transparency = 1 }):Play()
	task.delay(FADE_TIME, function()
		entry.Anchor:Destroy()
	end)
end

------------------------------------------------------------------------
-- Critical hit numbers
------------------------------------------------------------------------

local CRIT_NUMBER = CritConfig.NUMBER
local CRIT_POP_TWEEN = TweenInfo.new(CRIT_NUMBER.POP_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local CRIT_FADE_TWEEN = TweenInfo.new(CRIT_NUMBER.FADE_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

type CritEntry = {
	Anchor: Attachment,
	Gui: BillboardGui,
	Holder: GuiObject,
	Number: TextLabel,
	Scale: UIScale,
	Total: number,
	LastAt: number,
	-- Which way the next pop tilts (1 or -1), so a run of crits rocks.
	Side: number,
}

local critNumbers: { [any]: CritEntry } = setmetatable({}, { __mode = "k" }) :: any
local critTemplate: BillboardGui? = nil
local warnedNoCritTemplate = false

-- The Studio template, or nil (with one warning) if it's missing.
local function findCritTemplate(): BillboardGui?
	if critTemplate then
		return critTemplate
	end
	local assets = ReplicatedStorage.Shared:FindFirstChild("Assets")
	local boards = assets and assets:FindFirstChild("BillBoards")
	local found = boards and boards:FindFirstChild(CRIT_NUMBER.TEMPLATE)
	if found and found:IsA("BillboardGui") then
		critTemplate = found
		return found
	end
	if not warnedNoCritTemplate then
		warnedNoCritTemplate = true
		warn(`JuiceDirector: no Shared.Assets.BillBoards.{CRIT_NUMBER.TEMPLATE}; crits show as plain numbers`)
	end
	return nil
end

-- `position` is already placed (NumberPlacement); `placed` false means it's the
-- bare hit point, which gets the template's own lift and jitter.
local function createCritNumber(template: BillboardGui, position: Vector3, placed: boolean): CritEntry?
	local holder = template:FindFirstChild("Holder")
	local number = holder and holder:FindFirstChild("Number")
	local scale = holder and holder:FindFirstChildOfClass("UIScale")
	if not (holder and holder:IsA("GuiObject") and number and number:IsA("TextLabel") and scale) then
		return nil
	end
	-- In the world, not on the enemy, so it outlives the enemy the crit killed.
	local anchor = Instance.new("Attachment")
	anchor.WorldPosition = if placed
		then position
		else position + Vector3.new((math.random() - 0.5) * CRIT_NUMBER.JITTER, CRIT_NUMBER.HEIGHT, 0)
	anchor.Parent = Workspace.Terrain

	local gui = template:Clone()
	gui.Parent = anchor
	local clonedHolder = gui:FindFirstChild("Holder") :: GuiObject
	return {
		Anchor = anchor,
		Gui = gui,
		Holder = clonedHolder,
		Number = clonedHolder:FindFirstChild("Number") :: TextLabel,
		Scale = clonedHolder:FindFirstChildOfClass("UIScale") :: UIScale,
		Total = 0,
		LastAt = 0,
		Side = if math.random() < 0.5 then 1 else -1,
	}
end

local function fadeCritNumber(key: any, entry: CritEntry)
	if critNumbers[key] == entry then
		critNumbers[key] = nil
	end
	TweenService:Create(entry.Gui, CRIT_FADE_TWEEN, {
		StudsOffset = entry.Gui.StudsOffset + Vector3.new(0, CRIT_NUMBER.FADE_RISE, 0),
	}):Play()
	for _, item in entry.Gui:GetDescendants() do
		if item:IsA("TextLabel") then
			TweenService:Create(item, CRIT_FADE_TWEEN, { TextTransparency = 1 }):Play()
		elseif item:IsA("UIStroke") then
			TweenService:Create(item, CRIT_FADE_TWEEN, { Transparency = 1 }):Play()
		end
	end
	task.delay(CRIT_NUMBER.FADE_TIME, function()
		entry.Anchor:Destroy()
	end)
end

-- Shows a crit's damage; false if there's no template to show it with.
local function critNumber(key: any, amount: number, position: Vector3, model: Model?, isKill: boolean?): boolean
	local now = os.clock()
	local entry = critNumbers[key]
	if not entry or now - entry.LastAt > CRIT_NUMBER.MERGE_WINDOW then
		local template = findCritTemplate()
		local placed = model ~= nil and model.Parent ~= nil
		local at = if placed then NumberPlacement.Around(key, model, position) else position
		local created = template and createCritNumber(template, at, placed)
		if not created then
			return false
		end
		entry = created
		critNumbers[key] = created
	end
	local shown = entry :: CritEntry

	shown.Total += amount
	shown.LastAt = now
	shown.Number.Text = NumberFormat.Format(shown.Total)
	shown.Scale.Scale = if isKill then CRIT_NUMBER.KILL_POP_SCALE else CRIT_NUMBER.POP_SCALE
	TweenService:Create(shown.Scale, CRIT_POP_TWEEN, { Scale = 1 }):Play()
	shown.Holder.Rotation = CRIT_NUMBER.POP_TILT * shown.Side
	shown.Side = -shown.Side
	TweenService:Create(shown.Holder, CRIT_POP_TWEEN, { Rotation = 0 }):Play()

	task.delay(CRIT_NUMBER.MERGE_WINDOW, function()
		if shown.LastAt == now then
			fadeCritNumber(key, shown)
		end
	end)
	return true
end

-- `key` is whatever identifies the thing that was hit (the enemy), so its
-- hits merge together. A crit gets its own number (critNumber). `model` is the
-- enemy's body, which new numbers are placed round; without it they sit at
-- `position`.
function JuiceDirector.DamageNumber(
	key: any,
	amount: number,
	position: Vector3,
	isKill: boolean?,
	isCrit: boolean?,
	model: Model?
)
	if isCrit and critNumber(key, amount, position, model, isKill) then
		return
	end
	local now = os.clock()
	local entry = numbers[key]
	if not entry or now - entry.LastAt > MERGE_WINDOW then
		entry = createNumber(NumberPlacement.Around(key, model, position))
		numbers[key] = entry
	end

	entry.Total += amount
	entry.LastAt = now
	entry.Label.Text = NumberFormat.Format(entry.Total)
	if isKill then
		entry.Label.TextColor3 = KILL_COLOR
	end

	entry.Scale.Scale = if isKill then DamageNumberConfig.KILL_POP_SCALE else DamageNumberConfig.POP_SCALE
	TweenService:Create(entry.Scale, POP_TWEEN, { Scale = 1 }):Play()

	local stamp = now
	task.delay(MERGE_WINDOW, function()
		if entry.LastAt == stamp then
			fadeNumber(key, entry)
		end
	end)
end

return JuiceDirector
