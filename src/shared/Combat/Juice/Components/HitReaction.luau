-- Whatever was hit leans away from the attacker (or the blast, hit.Blast)
-- and squashes, then wobbles back (an area enemy's React; targets without one, like the world boss, are
-- skipped). How much comes from the hit's share of its health
-- (EncounterConfig.JUICE.HIT_REACTION).
-- Params: Strength (multiplies the reaction; 1 by default).

return function(ctx, params)
	local strength = params.Strength or 1

	ctx.Trove:Connect(ctx.Events.HitPredicted, function(hit)
		local target = hit.Target
		local root = ctx.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and target.React then
			target:React(hit.Blast or root.Position, hit.Damage, strength)
		end
	end)
end
