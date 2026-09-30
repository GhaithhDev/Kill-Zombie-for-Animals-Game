--[[
	JuiceDirector

	Client-side owner of the effects that every hit would otherwise pile on at
	once: camera shake, hit-stop, sounds and damage numbers. Juice components ask it
	for an effect and it caps, blends and merges them, so auto-attacking into a
	crowd stays readable instead of shaking the screen apart.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

--//Packages
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local Signal = require(ReplicatedStorage.Shared.Packages.Signal)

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
local shakeBound = false

local function updateShake(dt: number)
	if trauma <= 0 then
		return
	end
	trauma = math.max(0, trauma - TRAUMA_DECAY * dt)

	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local strength = trauma * trauma * MAX_SHAKE_ANGLE
	local t = os.clock() * SHAKE_FREQUENCY
	camera.CFrame *= CFrame.Angles(
		strength * math.noise(t, 1.3),
		strength * math.noise(t, 7.1),
		strength * 0.5 * math.noise(t, 13.7)
	)
end

function JuiceDirector.Shake(amount: number)
	if not shakeBound then
		shakeBound = true
		-- Right after the camera scripts, so the offset rides on top of this
		-- frame's camera instead of feeding into the next one.
		RunService:BindToRenderStep("JuiceDirectorShake", Enum.RenderPriority.Camera.Value + 1, updateShake)
	end
	trauma = math.min(MAX_TRAUMA, trauma + amount)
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

local SFX = SoundService:WaitForChild("SFX")

-- Supplied by the client (SoundController.PlayLocalSound), so sounds go
-- through the same player the SFX volume setting applies to without this
-- shared module reaching into client code.
local soundPlayer: ((Sound) -> Sound?)? = nil
local warnedMissing: { [string]: true } = {}

function JuiceDirector.SetSoundPlayer(player: (Sound) -> Sound?)
	soundPlayer = player
end

-- `name` is a sound under SoundService.SFX, or a "Folder/Name" path.
function JuiceDirector.PlaySound(name: string, pitchVariation: number?)
	local sound: Instance? = SFX
	for _, part in string.split(name, "/") do
		sound = sound and sound:FindFirstChild(part)
	end
	if not sound or not sound:IsA("Sound") then
		if not warnedMissing[name] then
			warnedMissing[name] = true
			warn(`JuiceDirector: no sound "{name}" under SoundService.SFX`)
		end
		return
	end
	if not soundPlayer then
		return
	end

	local playing = soundPlayer(sound)
	if playing and pitchVariation and pitchVariation > 0 then
		playing.PlaybackSpeed *= 1 + (math.random() * 2 - 1) * pitchVariation
	end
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
