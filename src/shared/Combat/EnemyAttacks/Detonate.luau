--[[
	Detonate

	An exploder's fuse. With a member within TriggerRange of its edge it
	plants itself and swells up (SwellScale by the end), blinking white
	faster and faster with a beep each blink, shaking, while a red circle the
	size of its blast (its DeathAttack's Radius) fills round it. At Windup it
	dies (KillsSelf) and its DeathAttack, a DeathBurst, goes off at once.

	Killed before then, it still bursts where it falls (its DeathAttack, after
	that one's own short fuse), so it's best shot from afar. Its look is in
	EnemyAttacksConfig.Kinds.Detonate.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local AttackAnimations = require(script.Parent.Common.AttackAnimations)
local GroundCircle = require(script.Parent.Common.GroundCircle)
local HoldStill = require(script.Parent.Common.HoldStill)
local Impact = require(script.Parent.Common.Impact)
local JuiceDirector = require(script.Parent.Parent.Juice.JuiceDirector)
local Tint = require(script.Parent.Parent.Juice.Tint)

local FLAT = Vector3.new(1, 0, 1)

local get = EnemyAttacksConfig.Get

type Config = { [string]: any }

local Detonate = {}

Detonate.KillsSelf = true

------------------------------------------------------------------------
-- Server
------------------------------------------------------------------------

function Detonate.Validate(config: Config, where: string)
	if typeof(config.TriggerRange) ~= "number" or config.TriggerRange <= 0 then
		error(`{where}: a Detonate attack needs a TriggerRange above 0`)
	end
	AttackAnimations.Check(config, { "SwellAnimation" }, where)
end

function Detonate.Plan(enemy, config: Config, context)
	local edge = enemy.Config.Radius or 0
	for _, target in context.Targets do
		local offset = (target.Root.Position - enemy.Position) * FLAT
		if offset.Magnitude - edge <= config.TriggerRange then
			local facing = if offset.Magnitude > 0.01 then offset.Unit else enemy.Facing
			return { X = enemy.Position.X, Z = enemy.Position.Z, FaceX = facing.X, FaceZ = facing.Z }
		end
	end
	return nil
end

function Detonate.Step(enemy, attack)
	local plan = attack.Plan
	HoldStill(enemy, plan, plan.FaceX, plan.FaceZ)
end

-- It hurts nobody itself: its DeathAttack does, as it dies.
function Detonate.Hits(): { Player }
	return {}
end

------------------------------------------------------------------------
-- Client
------------------------------------------------------------------------

-- The blast's reach: its DeathAttack's Radius.
local function blastRadius(enemy): number
	local deathName = enemy.Config.DeathAttack
	local death = deathName and enemy.Config.Attacks[deathName]
	return if death then death.Radius else 0
end

-- Back to its own size, unlit.
local function restore(enemy, state)
	if state.Circle then
		state.Circle:Destroy()
		state.Circle = nil
	end
	-- Dead, it bursts swollen: only a fuse called off (frozen) shrinks back.
	if state.Swollen and enemy.Model and enemy.Alive then
		enemy.Model:ScaleTo(enemy.BaseScale)
	end
	state.Swollen = false
end

function Detonate.Draw(enemy, attack, clock: number, now: number): (CFrame?, boolean)
	local config, plan, state = attack.Config, attack.Plan, attack.State
	local fuse = math.max(attack.LandsAt - attack.StartAt, 0.01)
	if not state.Circle and not state.Drawn then
		state.Drawn = true
		local ground = Vector3.new(plan.X, enemy:GroundAt(plan.X, plan.Z), plan.Z)
		state.Circle = GroundCircle.new(config, ground, blastRadius(enemy))
	end
	if state.Circle then
		state.Circle:SetProgress((now - attack.StartAt) / fuse)
	end
	if clock < attack.StartAt or not enemy.Model then
		return nil, false
	end
	-- Past its moment it's the server's to end (it dies); hold the last pose.
	local alpha = math.clamp((clock - attack.StartAt) / fuse, 0, 1)
	-- Its SwellAnimation (flailing as it swells), one shot from the start.
	if state.Animated == nil then
		state.Animated = AttackAnimations.Available(enemy, config.SwellAnimation)
	end
	if state.Animated then
		AttackAnimations.Play(enemy, state, config.SwellAnimation, clock - attack.StartAt)
	end

	-- Blinks quicken from BlinkStart to BlinkEnd seconds apart, each a beep.
	local nextBlink = state.NextBlink or attack.StartAt
	if clock >= nextBlink and alpha < 1 then
		Tint.Flash(enemy.Model, get(config, "BlinkColor"), get(config, "BlinkTime"))
		if Impact.DistanceTo(enemy.RenderPosition) < get(config, "ImpactRange") then
			JuiceDirector.PlaySound(get(config, "BeepSound"))
		end
		local gap = get(config, "BlinkStart") + (get(config, "BlinkEnd") - get(config, "BlinkStart")) * alpha
		state.NextBlink = clock + gap
	end

	-- Swelling from its feet: the model grows about its middle, so it's
	-- lifted by the extra half height.
	local swell = 1 + (get(config, "SwellScale") - 1) * alpha * alpha
	enemy.Model:ScaleTo(enemy.BaseScale * swell)
	state.Swollen = true
	local shake = get(config, "Shake") * alpha
	local jitter = Vector3.new((math.random() * 2 - 1) * shake, 0, (math.random() * 2 - 1) * shake)
	return CFrame.new(jitter + Vector3.new(0, enemy.HipHeight * (swell - 1), 0)), false
end

function Detonate.Stop(enemy, attack)
	restore(enemy, attack.State)
	AttackAnimations.StopAll(enemy, attack.State)
end

return Detonate
