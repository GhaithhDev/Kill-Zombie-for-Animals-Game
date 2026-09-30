-- Shoves whatever was hit away from the attacker.
-- Params: Force (studs per second of initial push).

return function(ctx, params)
	local force = params.Force or 20

	ctx.Trove:Connect(ctx.Events.HitPredicted, function(hit)
		local root = ctx.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root or not hit.Target.Push then
			return
		end
		local away = (hit.Target:GetPosition() - root.Position) * Vector3.new(1, 0, 1)
		if away.Magnitude < 0.01 then
			return
		end
		hit.Target:Push(away.Unit * force)
	end)
end
