--[[
	HoldStill

	For a kind's Step on the server: keeps the enemy on the spot its plan
	started from (plan.X, plan.Z), facing the flat direction given, for the
	whole attack. Step runs after EnemyBrain, so this wins over its walking.
	Most attacks that stand and act something out use it (FenceLine,
	StrawBurst, MudBomb, Quake, Lash, Eruption, DropRain).
]]

return function(enemy, plan, facingX: number, facingZ: number)
	enemy.Facing = Vector3.new(facingX, 0, facingZ)
	enemy.Position = Vector3.new(plan.X, enemy.Position.Y, plan.Z)
end
