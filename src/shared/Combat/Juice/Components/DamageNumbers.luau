-- Shows confirmed damage round whatever was hit (beside its body, not on top
-- of it: Juice/NumberPlacement). Consecutive hits on the same target merge
-- into one growing number (see JuiceDirector.DamageNumber); a critical hit
-- gets its own, bigger one.

return function(ctx, _params)
	ctx.Trove:Connect(ctx.Events.HitConfirmed, function(hit)
		local target = hit.Target
		local model = if type(target) == "table" and typeof(target.Model) == "Instance" then target.Model else nil
		ctx.Director.DamageNumber(target, hit.Damage, hit.Position, hit.Killed, hit.Crit, model)
	end)
end
