-- A burst of sparks where a projectile struck (hit.Contact). Hits without a
-- Contact (melee) get none.
-- Params: Color (Color3), Count (particles).

local Effects = require(script.Parent.Parent.Effects)

return function(ctx, params)
	local color = params.Color or Color3.fromRGB(255, 220, 140)
	local count = params.Count or 5

	ctx.Trove:Connect(ctx.Events.HitPredicted, function(hit)
		if hit.Contact then
			Effects.Burst(hit.Contact, color, count * (hit.Count or 1))
		end
	end)
end
