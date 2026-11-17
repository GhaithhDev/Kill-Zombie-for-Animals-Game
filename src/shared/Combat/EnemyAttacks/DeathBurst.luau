--[[
	DeathBurst

	What an enemy leaves going off where it dies (its DeathAttack): an
	exploder's blast, an acid or lava puddle. It starts the server tick after
	the death, on the spot the enemy fell, and plays out with the enemy gone
	(EncounterService's Remains, EncounterContext's Remains): the stand-in it
	draws on has no model.

	Through its Windup (the fuse: 0 when the enemy blew itself up, Detonate)
	a red circle of Radius fills on the ground; then it bursts, hitting
	everyone within Radius for Damage (and its Knockback, thrown away from
	the middle). Radius 0 has no burst, only the puddle.

	With a PuddleTime it leaves a puddle (Common/Puddle: PuddleRadius,
	PuddleColor, SlowMultiplier, AssetFolder's PuddleAsset) that, with a
	PuddleDamage, also hurts whoever stands in it every PuddleRehit seconds,
	without a throw. Its look is in EnemyAttacksConfig.Kinds.DeathBurst.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)
local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local Effects = require(script.Parent.Parent.Juice.Effects)
local GroundCircle = require(script.Parent.Common.GroundCircle)
local Impact = require(script.Parent.Common.Impact)
local Puddle = require(script.Parent.Common.Puddle)

local UP = Vector3.yAxis
-- Below this fuse there's no circle: it goes off at once.
local MIN_TELEGRAPH = 0.05

local get = EnemyAttacksConfig.Get

type Config = { [string]: any }

local DeathBurst = {}

DeathBurst.ForDeath = true

------------------------------------------------------------------------
-- Server
------------------------------------------------------------------------

function DeathBurst.Validate(config: Config, where: string)
	if typeof(config.Radius) ~= "number" or config.Radius < 0 then
		error(`{where}: a DeathBurst needs a Radius, 0 or more (0: only a puddle)`)
	end
	if config.Damage < 0 then
		error(`{where}: its Damage must be 0 or more`)
	end
	if config.PuddleTime ~= nil then
		Puddle.Validate(config, where)
		if config.PuddleDamage ~= nil and (typeof(config.PuddleDamage) ~= "number" or typeof(config.PuddleRehit) ~= "number" or config.PuddleRehit <= 0) then
			error(`{where}: a PuddleDamage needs a PuddleRehit above 0`)
		end
	elseif config.Radius == 0 then
		error(`{where}: with Radius 0 it needs a puddle (PuddleTime), or it does nothing`)
	end
end

-- Where it fell.
function DeathBurst.Plan(enemy)
	return { X = enemy.Position.X, Z = enemy.Position.Z }
end

------------------------------------------------------------------------
-- Both
------------------------------------------------------------------------

-- [1] the burst, [2] the puddle (either may be missing; the indices stay).
function DeathBurst.Hazards(attack)
	local config, plan = attack.Config, attack.Plan
	local center = Vector3.new(plan.X, 0, plan.Z)
	local hazards = {}
	if config.Radius > 0 then
		hazards[1] = {
			Shape = "Circle",
			Center = center,
			Radius = config.Radius,
			From = attack.LandsAt,
			To = attack.LandsAt + CombatConfig.HAZARDS.INSTANT,
			Damage = config.Damage,
			KnockFrom = center,
		}
	end
	if config.PuddleTime and config.PuddleDamage then
		hazards[2] = {
			Shape = "Circle",
			Center = center,
			Radius = config.PuddleRadius,
			From = attack.LandsAt,
			To = attack.LandsAt + config.PuddleTime,
			Damage = config.PuddleDamage,
			Rehit = config.PuddleRehit,
			Knock = false,
			Group = "Puddle",
		}
	end
	return hazards
end

------------------------------------------------------------------------
-- Client
------------------------------------------------------------------------

local function removeCircle(state)
	if state.Circle then
		state.Circle:Destroy()
		state.Circle = nil
	end
end

-- The burst itself: a fireball (Fireball) and the dust and sound of Impact.
local function burst(config: Config, ground: Vector3)
	if get(config, "Fireball") then
		Effects.Fireball(ground + UP * get(config, "FireballLift"), config.Radius, get(config, "BurstColor"), get(config, "FireballTime"), get(config, "DustParticles"))
	end
	Impact.Land(config, ground)
end

function DeathBurst.Draw(enemy, attack, clock: number, now: number): (CFrame?, boolean)
	local config, plan, state = attack.Config, attack.Plan, attack.State
	state.Ground = state.Ground or Vector3.new(plan.X, enemy:GroundAt(plan.X, plan.Z), plan.Z)
	local fuse = attack.LandsAt - attack.StartAt
	if not state.Telegraphed then
		state.Telegraphed = true
		if config.Radius > 0 and fuse >= MIN_TELEGRAPH then
			state.Circle = GroundCircle.new(config, state.Ground, config.Radius)
		end
	end
	if state.Circle then
		state.Circle:SetProgress((now - attack.StartAt) / math.max(fuse, 0.01))
	end
	if clock < attack.LandsAt then
		return nil, false
	end
	if not state.Burst then
		state.Burst = true
		removeCircle(state)
		-- A viewer arriving long after (a late sync) doesn't see it go off,
		-- but still sees a puddle that's still there.
		local late = clock - attack.LandsAt
		if config.Radius > 0 and late <= EnemyAttacksConfig.LATE_EFFECT_WINDOW then
			burst(config, state.Ground)
		end
		if config.PuddleTime and late < config.PuddleTime then
			Puddle.Leave(config, state.Ground)
		end
	end
	return nil, true
end

function DeathBurst.Stop(_enemy, attack)
	removeCircle(attack.State)
end

return DeathBurst
