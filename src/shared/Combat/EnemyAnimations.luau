--[[
	EnemyAnimations

	Plays an enemy model's animations on the client: its IdleAnimation while
	it stands still, its WalkAnimation while it moves (EnemiesConfig), and
	one-off actions over them, like an attack (EnemyAttacks/Animation). Names
	are AnimationsConfig keys. The model's Animator belongs under an
	AnimationController; a model without an Animator plays nothing.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AnimationsConfig = require(ReplicatedStorage.Shared.Configs.Animations.AnimationsConfig)
local EncounterConfig = require(ReplicatedStorage.Shared.Configs.EncounterConfig)

local FADE_TIME = EncounterConfig.JUICE.ANIMATION_FADE_TIME

-- One Animation per name, shared by every enemy.
local animations: { [string]: Animation } = {}
local warnedNoAnimator: { [string]: true } = {}

local function getAnimation(name: string): Animation?
	local cached = animations[name]
	if cached then
		return cached
	end
	local id = AnimationsConfig[name]
	if not id then
		return nil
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
		Actions = {},
		Moving = nil,
	}, EnemyAnimations)
	-- Loaded now so they've downloaded by its first attack; one loaded on its
	-- first play shows nothing until it arrives.
	for _, attack in config.Attacks or {} do
		if attack.Animation then
			self:_LoadAction(attack.Animation)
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
		playing:Play(FADE_TIME)
	end
end

-- Plays an action once, over idle and walk.
function EnemyAnimations.Play(self: EnemyAnimations, name: string): AnimationTrack?
	local track = self:_LoadAction(name)
	if track then
		track:Play(FADE_TIME)
	end
	return track
end

return EnemyAnimations
