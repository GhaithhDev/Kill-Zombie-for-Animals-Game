-- On a kill, the target swells, shrinks away and bursts into particles.
-- Params: Color (Color3), Particles (count).

local Effects = require(script.Parent.Parent.Effects)

return function(ctx, params)
	local color = params.Color or Color3.fromRGB(120, 200, 90)
	local count = params.Particles or 24

	ctx.Trove:Connect(ctx.Events.Kill, function(hit)
		local model = hit.Target.Model :: Model?
		if model then
			Effects.DeathPop(model, hit.Target:GetPosition(), color, count)
		end
	end)
end
