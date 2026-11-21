--[[
	Enrage

	The Sunken Captain's phase 2 (EnemiesConfig Phases, usually with a
	CooldownScale so it attacks more often from then on). It stops, looks up
	at the sky, and at Windup roars in rage: a red flash over its body, a
	boom and a shake, while party members standing in the area watch it from
	in front, low, looking up at it (Common/PhaseShot). Invulnerable, so it
	can't be hurt meanwhile.

	Then it's Persistent: until it dies, an angry red haze rises off it (a
	copy of the AuraAsset ParticleEmitter, authored in Studio under
	Shared.Assets.BossAttacks.<AssetFolder>, on its root), so players can
	tell it's enraged. It
	hurts nobody itself: its hazards are none.

	With a RageAnimation set on the attack (Common/AttackAnimations, built so
	the roar lands at Windup) it plays that instead of its code pose (tipped
	back looking up, then lurching forward). Its look is in
	EnemyAttacksConfig.Kinds.Enrage.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EncounterConfig = require(ReplicatedStorage.Shared.Configs.EncounterConfig)
local EnemiesConfig = require(ReplicatedStorage.Shared.Configs.EnemiesConfig)
local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local AttackAnimations = require(script.Parent.Common.AttackAnimations)
local AttackAssets = require(script.Parent.Common.AttackAssets)
local ease = require(script.Parent.Common.Ease)
local Effects = require(script.Parent.Parent.Juice.Effects)
local HoldStill = require(script.Parent.Common.HoldStill)
local Impact = require(script.Parent.Common.Impact)
local JuiceDirector = require(script.Parent.Parent.Juice.JuiceDirector)
local Lean = require(script.Parent.Common.Lean)
local PhaseShot = require(script.Parent.Common.PhaseShot)

local UP = Vector3.yAxis

local get = EnemyAttacksConfig.Get

type Config = { [string]: any }

local Enrage = {}
Enrage.Persistent = true

------------------------------------------------------------------------
-- Server
------------------------------------------------------------------------

function Enrage.Validate(config: Config, where: string)
	if not config.Invulnerable then
		error(`{where}: an Enrage attack must be Invulnerable, so the boss can't be hurt through its cutscene`)
	end
	local show = get(config, "CameraEaseTime") * 2
	if show > config.Windup + (config.Recovery or 0) - EncounterConfig.INTERPOLATION_DELAY then
		error(`{where}: its CameraEaseTime, there and back, must fit in its Windup and Recovery less the drawing delay`)
	end
	AttackAnimations.Check(config, { "RageAnimation" }, where)
	AttackAssets.CheckOf(config.AssetFolder, get(config, "AuraAsset"), "ParticleEmitter", where)
end

-- A phase's attack: it always goes.
function Enrage.Plan(enemy, _config: Config, _context)
	return { X = enemy.Position.X, Z = enemy.Position.Z, DirX = enemy.Facing.X, DirZ = enemy.Facing.Z }
end

-- Stands still through the cutscene; after, it's nothing to the server.
function Enrage.Step(enemy, attack, now: number)
	if now < attack.EndsAt then
		local plan = attack.Plan
		HoldStill(enemy, plan, plan.DirX, plan.DirZ)
	end
end

------------------------------------------------------------------------
-- Both
------------------------------------------------------------------------

-- It hurts nobody.
function Enrage.Hazards(_attack)
	return {}
end

------------------------------------------------------------------------
-- Client
------------------------------------------------------------------------

local function attackEnd(attack): number
	return EnemiesConfig.AttackEnd(attack.Config, attack.LandsAt, attack.Plan)
end

-- The red haze off its root, put back if the model was rebuilt.
local function aura(enemy, config: Config, state)
	local root = enemy.Root
	if not root or (state.Aura and state.Aura.Parent == root) then
		return
	end
	state.Aura = AttackAssets.CloneOf(config.AssetFolder, get(config, "AuraAsset"), "ParticleEmitter")
	state.Aura.Parent = root
end

local function removeAura(state)
	if state.Aura then
		state.Aura:Destroy()
		state.Aura = nil
	end
end

-- The roar, by the render clock: a red flash over it, a boom, sparks and a
-- shake for a local player within ImpactRange.
local function roar(enemy, config: Config)
	if enemy.Model then
		Effects.Flash(enemy.Model, get(config, "FlashColor"), get(config, "FlashTime"))
	end
	local at = enemy.Root and enemy.Root.Position or Vector3.zero
	Effects.Burst(at + UP * get(config, "BurstHeight"), get(config, "BurstColor"), get(config, "BurstParticles"))
	local distance = Impact.DistanceTo(at)
	local range = get(config, "ImpactRange")
	if distance < range then
		JuiceDirector.PlaySound(get(config, "RoarSound"), 0.05)
		JuiceDirector.Shake(get(config, "RoarShake") * (1 - distance / range))
	end
end

-- Low in front of it, looking up at its face: what players see it rage from.
local function shot(enemy, config: Config, attack): CFrame
	local plan = attack.Plan
	local facing = Vector3.new(plan.DirX, 0, plan.DirZ)
	local base = Vector3.new(plan.X, enemy:GroundAt(plan.X, plan.Z), plan.Z)
	local eye = base + facing * get(config, "CameraDistance") + UP * get(config, "CameraHeight")
	return CFrame.lookAt(eye, base + UP * get(config, "CameraLookHeight"))
end

-- The code pose: tipped back looking up through the wind-up, lurching
-- forward as it roars, then back.
local function codePose(enemy, attack, clock: number): CFrame
	local config = attack.Config
	if clock < attack.LandsAt then
		local alpha = ease((clock - attack.StartAt) / (attack.LandsAt - attack.StartAt), Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
		return Lean.Pose(enemy, 0, -get(config, "LookUpLean") * alpha)
	end
	local settle = ease((clock - attack.LandsAt) / (attackEnd(attack) - attack.LandsAt), Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	return Lean.Pose(enemy, 0, get(config, "RoarLean") * (1 - settle))
end

function Enrage.Draw(enemy, attack, clock: number, _now: number): (CFrame?, boolean)
	local config, state = attack.Config, attack.State
	-- A viewer arriving long after it (a late join) just sees the haze.
	if clock >= attack.LandsAt and not state.Roared then
		state.Roared = true
		if clock - attack.LandsAt <= EnemyAttacksConfig.LATE_EFFECT_WINDOW then
			roar(enemy, config)
		end
	end
	if state.Roared then
		aura(enemy, config, state)
	end
	-- Running on after it ended: only the haze.
	if attack.Background then
		PhaseShot.Stop(attack)
		return nil, false
	end
	PhaseShot.Update(enemy, attack, clock, attackEnd(attack), get(config, "CameraEaseTime"), function(): CFrame
		return shot(enemy, config, attack)
	end)
	if clock < attack.StartAt then
		return nil, false
	end
	local done = clock >= attackEnd(attack)
	if done then
		PhaseShot.Stop(attack)
	end
	if state.Animated == nil then
		state.Animated = AttackAnimations.Available(enemy, config.RageAnimation)
	end
	if state.Animated then
		AttackAnimations.Play(enemy, state, config.RageAnimation, clock - attack.StartAt)
		return nil, done
	end
	if done then
		return nil, true
	end
	return codePose(enemy, attack, clock), false
end

-- It died or the fight ended: the haze goes, the camera comes back.
function Enrage.Stop(enemy, attack)
	PhaseShot.Stop(attack)
	removeAura(attack.State)
	AttackAnimations.StopAll(enemy, attack.State)
end

return Enrage
