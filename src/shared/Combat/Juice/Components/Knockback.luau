-- Shoves whatever was hit away from the attacker (or the blast, hit.Blast),
-- once per pellet that struck it (hit.Count), as the server does. A special
-- attack's strike (hit.AttackConfig) is left alone: WeaponController moves
-- it by the strike's own config (Knock), on any weapon.
-- Params: Force (studs per second of initial push).

return function(ctx, params)
	local force = params.Force or 20

	ctx.Trove:Connect(ctx.Events.HitPredicted, function(hit)
		local root = ctx.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root or not hit.Target.Push or hit.AttackConfig then
			return
		end
		local away = (hit.Target:GetPosition() - (hit.Blast or root.Position)) * Vector3.new(1, 0, 1)
		if away.Magnitude < 0.01 then
			return
		end
		hit.Target:Push(away.Unit * force * (hit.Count or 1))
	end)
end
