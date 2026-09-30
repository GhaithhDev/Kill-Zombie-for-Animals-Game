-- Shakes the camera. Local player only.
-- Params: On ("Fired" | "Landed" | "Kill"), Strength (trauma added, 0-1).

return function(ctx, params)
	if not ctx.IsLocal then
		return
	end
	local event = ctx.Events[params.On or "Landed"]
	local strength = params.Strength or 0.15

	ctx.Trove:Connect(event, function()
		ctx.Director.Shake(strength)
	end)
end
