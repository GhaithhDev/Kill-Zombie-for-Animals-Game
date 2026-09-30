-- Shows confirmed damage above whatever was hit. Consecutive hits on the same
-- target merge into one growing number (see JuiceDirector.DamageNumber).

return function(ctx, _params)
	ctx.Trove:Connect(ctx.Events.HitConfirmed, function(hit)
		ctx.Director.DamageNumber(hit.Target, hit.Damage, hit.Position, hit.Killed)
	end)
end
