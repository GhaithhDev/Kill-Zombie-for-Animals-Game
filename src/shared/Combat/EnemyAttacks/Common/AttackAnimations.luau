--[[
	AttackAnimations

	Plays an attack's own animations on the enemy (Charge, MudBomb, Quake),
	each at the moment the kind says, and stops them all when the attack
	ends. A kind uses an animation only when it actually loaded (Available):
	set but unpublished in a live game, or a model without an Animator, and
	the kind falls back to the pose it does in code (a lean, the arms, the
	jaw), so the attack is still acted out.

	A one-shot animation is kept on the attack's own clock: Play is told how
	far into its phase the render clock is, starts the track there (a client
	that saw the attack late doesn't run behind), and nudges it back when it
	drifts more than SYNC_TOLERANCE (hit-stop holds the render clock but not
	the tracks). So the slam lands with the ring, the mud leaves the hands as
	the ball flies.

	Names are AnimationsConfig keys, set on the enemy's attack in
	EnemiesConfig (e.g. GatorLunge.WindupAnimation); Check validates them at
	load. Plays through the enemy's EnemyAnimations.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AnimationsConfig = require(ReplicatedStorage.Shared.Configs.Animations.AnimationsConfig)
local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local SETTINGS = EnemyAttacksConfig.AttackAnimations

local AttackAnimations = {}

-- For a kind's Validate: each named field, if set, must be an
-- AnimationsConfig key; `together` fields are all set or none.
function AttackAnimations.Check(config, fields: { string }, where: string, together: boolean?)
	local set = 0
	for _, field in fields do
		local name = config[field]
		if name ~= nil then
			set += 1
			if typeof(name) ~= "string" or AnimationsConfig[name] == nil then
				error(`{where}: its {field} "{tostring(name)}" isn't an AnimationsConfig entry`)
			end
		end
	end
	if together and set ~= 0 and set ~= #fields then
		error(`{where}: set all of {table.concat(fields, ", ")} or none`)
	end
end

-- Whether `name` can play on this enemy (set, and it loaded).
function AttackAnimations.Available(enemy, name: string?): boolean
	if not name or not enemy.Animations then
		return false
	end
	return enemy.Animations:_LoadAction(name) ~= nil
end

-- Plays `name`, `elapsed` seconds into its phase (ignored for a `looped`
-- one), the first time it's called for this attack; on later calls keeps a
-- one-shot in step with `elapsed`. `state` is the attack's State.
function AttackAnimations.Play(enemy, state, name: string, elapsed: number, looped: boolean?)
	local animations = enemy.Animations
	if not animations then
		return
	end
	state.Animations = state.Animations or {}
	local track
	if not state.Animations[name] then
		state.Animations[name] = true
		track = animations:Play(name, looped)
	else
		track = animations.Actions[name]
	end
	if not track or looped or not track.IsPlaying or track.Length <= 0 then
		return
	end
	local target = math.clamp(elapsed, 0, track.Length)
	if math.abs(track.TimePosition - target) > SETTINGS.SYNC_TOLERANCE then
		track.TimePosition = target
	end
end

-- Stops `name` if this attack is playing it, fading over `fade` seconds.
function AttackAnimations.Halt(enemy, state, name: string?, fade: number?)
	if not name or not enemy.Animations or not state.Animations or not state.Animations[name] then
		return
	end
	enemy.Animations:Stop(name, fade)
end

-- Stops `name` and lets the next Play start it from the top: for a move an
-- attack repeats (each charge of a rampage, each turn between them).
function AttackAnimations.Restart(enemy, state, name: string?, fade: number?)
	AttackAnimations.Halt(enemy, state, name, fade)
	if name and state.Animations then
		state.Animations[name] = nil
	end
end

-- Stops every animation this attack started (it ended or was called off).
function AttackAnimations.StopAll(enemy, state)
	if not enemy.Animations or not state.Animations then
		return
	end
	for name in state.Animations do
		enemy.Animations:Stop(name)
	end
end

return AttackAnimations
