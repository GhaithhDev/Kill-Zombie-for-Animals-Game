-- Flashes whatever was hit white for a moment.
-- Params: Color (Color3), Duration (seconds).

local Effects = require(script.Parent.Parent.Effects)

return function(ctx, params)
	local color = params.Color or Color3.new(1, 1, 1)
	local duration = params.Duration or 0.14

	ctx.Trove:Connect(ctx.Events.HitPredicted, function(hit)
		local model = hit.Target.Model
		if model then
			Effects.Flash(model, color, duration)
		end
	end)
end
