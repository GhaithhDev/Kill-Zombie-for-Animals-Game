--[[
	Knock

	How a hit moves an area enemy: the knockback velocity added to it. The
	server applies it to its own copy (EncounterService) and the attacker's
	client predicts the same (the Knockback juice), so both read it here.

	A hit shoves the enemy away from `from` (the attacker, or the point a
	blast burst at) at the config's KnockbackForce (a special's strike sets
	it), else its Knockback juice's Force, once per pellet. A config
	with Pull (a special's strike) drags it toward `from` instead, Pull of the
	way there: knockback fades at EnemyBrain.KNOCKBACK_DECAY a second, so a
	velocity of distance x decay carries it exactly that far.
]]

local EnemyBrain = require(script.Parent.EnemyBrain)

local FLAT = Vector3.new(1, 0, 1)

local Knock = {}

local juiceForces: { [any]: number } = {}

-- Studs per second a hit from `config` shoves an enemy.
function Knock.ForceOf(config): number
	if config.KnockbackForce ~= nil then
		return config.KnockbackForce
	end
	local cached = juiceForces[config]
	if cached then
		return cached
	end
	local force = 0
	for _, entry in config.Juice or {} do
		if entry.Component == "Knockback" then
			force = entry.Force or 20
		end
	end
	juiceForces[config] = force
	return force
end

-- The velocity a hit from `config` adds to an enemy at `position`, or nil.
function Knock.Of(config, position: Vector3, from: Vector3, count: number?): Vector3?
	local offset = (position - from) * FLAT
	if offset.Magnitude < 0.01 then
		return nil
	end
	if config.Pull then
		return -offset * config.Pull * EnemyBrain.KNOCKBACK_DECAY
	end
	local force = Knock.ForceOf(config)
	if force <= 0 then
		return nil
	end
	return offset.Unit * force * (count or 1)
end

return Knock
