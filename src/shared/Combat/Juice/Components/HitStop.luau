-- Freezes the swing and enemy movement for a moment. Local player only.
-- Params: On ("Landed" | "Kill"), Duration (seconds).

return function(ctx, params)
	if not ctx.IsLocal then
		return
	end
	local event = ctx.Events[params.On or "Kill"]
	local duration = params.Duration or 0.05

	ctx.Trove:Connect(event, function()
		ctx.Director.HitStop(duration)
	end)
end
