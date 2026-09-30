-- A trail along the blade, on only while swinging. Uses the weapon model's
-- TrailBottom and TrailTop attachments.
-- Params: Color (Color3), Lifetime (seconds).

return function(ctx, params)
	local bottom = ctx.Model:FindFirstChild("TrailBottom", true)
	local top = ctx.Model:FindFirstChild("TrailTop", true)
	if not bottom or not top then
		warn(`SwingTrail: {ctx.Model.Name} has no TrailBottom/TrailTop attachments`)
		return
	end

	local trail = Instance.new("Trail")
	trail.Attachment0 = bottom
	trail.Attachment1 = top
	trail.Color = ColorSequence.new(params.Color or Color3.new(1, 1, 1))
	trail.Lifetime = params.Lifetime or 0.15
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.LightEmission = 0.6
	trail.MinLength = 0
	trail.Enabled = false
	trail.Parent = top.Parent
	ctx.Trove:Add(trail)

	ctx.Trove:Connect(ctx.Events.Swing, function()
		trail.Enabled = true
	end)
	ctx.Trove:Connect(ctx.Events.SwingEnd, function()
		trail.Enabled = false
	end)
end
