--[[
	Entrance

	A boss arriving (the world boss's entry): it drops out of the sky onto
	its spot, DropHeight studs up and landing at Windup, its shadow (a red
	circle, Common/GroundCircle) growing under it as it falls. It lands with
	a shockwave (Common/Shockwave), dust, chunks thrown up (DebrisAssets from
	its AssetFolder, Common/Debris) and a hard shake for everyone near, then
	at RoarAt seconds after landing plays its RoarAnimation (a slam, a roar)
	with RoarSound and stands until its Recovery ends.

	Never picked on its own (Weight 0): an event starts it
	(EncounterService.ForceAttack) while players watch its cutscene. It's
	Invulnerable. Its landing throws anyone standing within Radius (a Circle
	hazard; Damage 0 hurts nobody). Its look is in
	EnemyAttacksConfig.Kinds.Entrance.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)
local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local AttackAnimations = require(script.Parent.Common.AttackAnimations)
local AttackAssets = require(script.Parent.Common.AttackAssets)
local Debris = require(script.Parent.Common.Debris)
local GroundCircle = require(script.Parent.Common.GroundCircle)
local HoldStill = require(script.Parent.Common.HoldStill)
local Impact = require(script.Parent.Common.Impact)
local JuiceDirector = require(script.Parent.Parent.Juice.JuiceDirector)
local Shockwave = require(script.Parent.Common.Shockwave)

local get = EnemyAttacksConfig.Get

local Entrance = {}

------------------------------------------------------------------------
-- Server
------------------------------------------------------------------------

function Entrance.Validate(config, where: string)
	if config.Weight ~= 0 then
		error(`{where}: an Entrance needs Weight = 0, so only its event starts it`)
	end
	if typeof(config.Radius) ~= "number" or config.Radius <= 0 then
		error(`{where}: an Entrance needs a Radius, above 0`)
	end
	if not config.Invulnerable then
		error(`{where}: an Entrance must be Invulnerable (nobody can fight it mid-air)`)
	end
	AttackAnimations.Check(config, { "RoarAnimation" }, where)
	for _, name in get(config, "DebrisAssets") do
		AttackAssets.Check(config.AssetFolder, name, where)
	end
end

function Entrance.Plan(enemy, _config, _context)
	return { X = enemy.Position.X, Z = enemy.Position.Z, DirX = enemy.Facing.X, DirZ = enemy.Facing.Z }
end

function Entrance.Step(enemy, attack)
	local plan = attack.Plan
	HoldStill(enemy, plan, plan.DirX, plan.DirZ)
end

------------------------------------------------------------------------
-- Both
------------------------------------------------------------------------

function Entrance.Hazards(attack)
	local config, plan = attack.Config, attack.Plan
	local center = Vector3.new(plan.X, 0, plan.Z)
	return {
		{
			Shape = "Circle",
			Center = center,
			Radius = config.Radius,
			From = attack.LandsAt,
			To = attack.LandsAt + CombatConfig.HAZARDS.INSTANT,
			Damage = config.Damage,
			KnockFrom = center,
		},
	}
end

------------------------------------------------------------------------
-- Client
------------------------------------------------------------------------

local function removeShadow(state)
	if state.Shadow then
		state.Shadow:Destroy()
		state.Shadow = nil
	end
end

local function land(config, ground: Vector3)
	Impact.Land(config, ground)
	Shockwave.Play(config, ground, config.Radius * get(config, "ShockwaveScale"), get(config, "LandSound"), get(config, "LandShake"), get(config, "LandPush"))
	Debris.Throw({
		Folder = config.AssetFolder,
		Names = get(config, "DebrisAssets"),
		Speed = get(config, "DebrisSpeed"),
		Spread = get(config, "DebrisSpread"),
		Life = get(config, "DebrisLife"),
		Scale = get(config, "DebrisScale"),
	}, ground, 2, get(config, "DebrisCount"))
end

function Entrance.Draw(enemy, attack, clock: number, now: number): (CFrame?, boolean)
	local config, plan, state = attack.Config, attack.Plan, attack.State
	state.Ground = state.Ground or Vector3.new(plan.X, enemy:GroundAt(plan.X, plan.Z), plan.Z)
	local ground = state.Ground
	local fallTime = attack.LandsAt - attack.StartAt

	if not state.Telegraphed then
		state.Telegraphed = true
		state.Shadow = GroundCircle.new(config, ground, config.Radius)
		if Impact.DistanceTo(ground) < get(config, "ImpactRange") then
			JuiceDirector.PlaySound(get(config, "FallSound"), 0.05)
		end
	end
	if state.Shadow then
		if now >= attack.LandsAt then
			removeShadow(state)
		else
			state.Shadow:SetProgress((now - attack.StartAt) / math.max(fallTime, 0.01))
		end
	end

	if clock >= attack.LandsAt and not state.Landed then
		state.Landed = true
		if clock - attack.LandsAt <= EnemyAttacksConfig.LATE_EFFECT_WINDOW then
			land(config, ground)
		end
	end

	local roarAt = attack.LandsAt + get(config, "RoarAt")
	if clock >= roarAt and not state.Roared then
		state.Roared = true
		if clock - roarAt <= EnemyAttacksConfig.LATE_EFFECT_WINDOW and Impact.DistanceTo(ground) < get(config, "ImpactRange") then
			JuiceDirector.PlaySound(get(config, "RoarSound"), 0.05)
		end
	end
	if state.Roared and AttackAnimations.Available(enemy, config.RoarAnimation) then
		AttackAnimations.Play(enemy, state, config.RoarAnimation, clock - roarAt)
	end

	local finished = clock >= attack.LandsAt + (config.Recovery or 0)
	if clock < attack.LandsAt then
		-- Falling: accelerating down from DropHeight.
		local alpha = math.clamp((clock - attack.StartAt) / math.max(fallTime, 0.01), 0, 1)
		return CFrame.new(0, get(config, "DropHeight") * (1 - alpha * alpha), 0), false
	end
	return nil, finished
end

function Entrance.Stop(enemy, attack)
	removeShadow(attack.State)
	AttackAnimations.StopAll(enemy, attack.State)
end

return Entrance
