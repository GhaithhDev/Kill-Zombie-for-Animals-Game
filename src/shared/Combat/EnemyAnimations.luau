--[[
	EnemyAnimations

	Plays an enemy model's animations on the client: its IdleAnimation while
	it stands still, its WalkAnimation while it moves (EnemiesConfig), and
	actions over them, like an attack's (EnemyAttacks/Animation, or the
	Common/AttackAnimations an attack kind plays). Names are AnimationsConfig
	keys. The model's Animator belongs under an AnimationController; a model
	without an Animator plays nothing.

	An AnimationsConfig value "kfs:<Folder>/<Name>" is an animation built in
	Studio but not published yet: the KeyframeSequence at
	ReplicatedStorage.Shared.Assets.KeyframeSequences.<Folder>.<Name> plays
	itself, in Studio playtests only (KeyframeSequenceProvider). A live game
	warns once and plays nothing for it: publish it and put its
	"rbxassetid://..." in AnimationsConfig.
]]

local KeyframeSequenceProvider = game:GetService("KeyframeSequenceProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AnimationsConfig = require(ReplicatedStorage.Shared.Configs.Animations.AnimationsConfig)
local EncounterConfig = require(ReplicatedStorage.Shared.Configs.EncounterConfig)

local FADE_TIME = EncounterConfig.JUICE.ANIMATION_FADE_TIME
local UNPUBLISHED = "^kfs:(.+)/(.+)$"

-- One Animation per name, shared by every enemy.
local animations: { [string]: Animation } = {}
local warnedNoAnimator: { [string]: true } = {}

local warnedUnpublished: { [string]: true } = {}

-- An unpublished animation's temporary id, or nil where that can't be made
-- (a live game).
local function unpublishedId(name: string, folderName: string, sequenceName: string): string?
	local root = ReplicatedStorage.Shared.Assets:FindFirstChild("KeyframeSequences")
	local folder = root and root:FindFirstChild(folderName)
	local sequence = folder and folder:FindFirstChild(sequenceName)
	local ok, id = false, nil
	if sequence and sequence:IsA("KeyframeSequence") then
		ok, id = pcall(KeyframeSequenceProvider.RegisterKeyframeSequence, KeyframeSequenceProvider, sequence)
	end
	if not ok and not warnedUnpublished[name] then
		warnedUnpublished[name] = true
		warn(`EnemyAnimations: {name} isn't published, so it only plays in Studio; publish it and put its id in AnimationsConfig`)
	end
	return if ok then id else nil
end

local function getAnimation(name: string): Animation?
	local cached = animations[name]
	if cached then
		return cached
	end
	local id = AnimationsConfig[name]
	if not id then
		return nil
	end
	local folderName, sequenceName = string.match(id, UNPUBLISHED)
	if folderName then
		id = unpublishedId(name, folderName, sequenceName)
		if not id then
			return nil
		end
	end
	local animation = Instance.new("Animation")
	animation.Name = name
	animation.AnimationId = id
	animations[name] = animation
	return animation
end

local EnemyAnimations = {}
EnemyAnimations.__index = EnemyAnimations

export type EnemyAnimations = typeof(setmetatable(
	{} :: {
		Animator: Animator,
		Idle: AnimationTrack?,
		Walk: AnimationTrack?,
		-- Playback speed of the walk (EnemiesConfig WalkAnimationSpeed).
		WalkSpeed: number,
		Actions: { [string]: AnimationTrack },
		Moving: boolean?,
	},
	EnemyAnimations
))

local function load(animator: Animator, name: string?, priority: Enum.AnimationPriority, looped: boolean): AnimationTrack?
	local animation = name and getAnimation(name)
	if not animation then
		return nil
	end
	local track = animator:LoadAnimation(animation)
	track.Priority = priority
	track.Looped = looped
	return track
end

-- nil when the model has no Animator.
function EnemyAnimations.new(model: Model, config): EnemyAnimations?
	local animator = model:FindFirstChildWhichIsA("Animator", true)
	if not animator then
		if (config.IdleAnimation or config.WalkAnimation) and not warnedNoAnimator[model.Name] then
			warnedNoAnimator[model.Name] = true
			warn(`EnemyAnimations: enemy model {model.Name} has animations set but no Animator`)
		end
		return nil
	end
	local self = setmetatable({
		Animator = animator,
		Idle = load(animator, config.IdleAnimation, Enum.AnimationPriority.Idle, true),
		Walk = load(animator, config.WalkAnimation, Enum.AnimationPriority.Movement, true),
		WalkSpeed = config.WalkAnimationSpeed or 1,
		Actions = {},
		Moving = nil,
	}, EnemyAnimations)
	-- Loaded now so they've downloaded by its first attack; one loaded on its
	-- first play shows nothing until it arrives. Any attack field ending in
	-- "Animation" names one (Animation, WindupAnimation, SlamAnimation...).
	for _, attack in config.Attacks or {} do
		for field, value in attack do
			if typeof(field) == "string" and string.sub(field, -9) == "Animation" and typeof(value) == "string" then
				self:_LoadAction(value)
			end
		end
	end
	self:SetMoving(false)
	return self
end

function EnemyAnimations._LoadAction(self: EnemyAnimations, name: string): AnimationTrack?
	local track = self.Actions[name]
	if not track then
		track = load(self.Animator, name, Enum.AnimationPriority.Action, false)
		self.Actions[name] = track
	end
	return track
end

function EnemyAnimations.SetMoving(self: EnemyAnimations, moving: boolean)
	if moving == self.Moving then
		return
	end
	self.Moving = moving
	local playing, stopping = self.Idle, self.Walk
	if moving then
		playing, stopping = self.Walk, self.Idle
	end
	if stopping and stopping.IsPlaying then
		stopping:Stop(FADE_TIME)
	end
	if playing and not playing.IsPlaying then
		playing:Play(FADE_TIME, 1, if playing == self.Walk then self.WalkSpeed else 1)
	end
end

-- Plays an action over idle and walk: once, or over and over with
-- `looped` until Stop.
function EnemyAnimations.Play(self: EnemyAnimations, name: string, looped: boolean?): AnimationTrack?
	local track = self:_LoadAction(name)
	if track then
		track.Looped = looped == true
		track:Play(FADE_TIME)
	end
	return track
end

-- Stops an action, fading out over `fade` seconds (default the usual fade).
function EnemyAnimations.Stop(self: EnemyAnimations, name: string, fade: number?)
	local track = self.Actions[name]
	if track and track.IsPlaying then
		track:Stop(fade or FADE_TIME)
	end
end

return EnemyAnimations
