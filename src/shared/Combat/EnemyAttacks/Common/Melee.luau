--[[
	Melee

	The server half the melee kinds (Animation, Lunge) share: the attack goes
	for the nearest member standing within its Range of the enemy's edge, and
	the hit lands only if that member is still standing in the area within
	Range, so stepping away or knocking the enemy back dodges it.
]]

local FLAT = Vector3.new(1, 0, 1)

local Melee = {}

local function gapTo(enemy, position: Vector3): number
	return ((position - enemy.Position) * FLAT).Magnitude - (enemy.Config.Radius or 0)
end

function Melee.Validate(config, where: string)
	if typeof(config.Range) ~= "number" then
		error(`{where}: a {config.Kind} attack needs a Range`)
	end
end

function Melee.Plan(enemy, config, context)
	local nearest, nearestGap = nil, config.Range
	for _, target in context.Targets do
		local gap = gapTo(enemy, target.Root.Position)
		if gap <= nearestGap then
			nearest, nearestGap = target.Player, gap
		end
	end
	return if nearest then { Target = nearest } else nil
end

function Melee.Hits(enemy, attack, context): { Player }
	for _, target in context.Targets do
		if target.Player == attack.Plan.Target then
			return if gapTo(enemy, target.Root.Position) <= attack.Config.Range then { target.Player } else {}
		end
	end
	return {}
end

return Melee
