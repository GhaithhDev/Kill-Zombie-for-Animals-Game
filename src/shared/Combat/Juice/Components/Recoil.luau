-- Kicks the weapon back and its muzzle up on every shot, then settles it,
-- by moving the hand weld WeaponService made. The change stays on this
-- client, so every client kicks the guns it sees on its own.
-- Params: Distance (studs back), Angle (degrees up), Time (seconds to settle).

local RunService = game:GetService("RunService")

return function(ctx, params)
	local handle = ctx.Model.PrimaryPart
	local weld = handle and handle:FindFirstChildWhichIsA("Weld")
	if not weld then
		return
	end
	local distance = params.Distance or 0.25
	local angle = math.rad(params.Angle or 10)
	local settleTime = params.Time or 0.12

	-- Weapons point along the Handle's +Y with their top toward +Z
	-- (CombatConfig.DEFAULT_GRIP), so back is -Y and muzzle-up turns Y toward Z.
	local base = weld.C0
	local kick = 0

	ctx.Trove:Connect(ctx.Events.Fired, function()
		kick = 1
	end)
	ctx.Trove:Connect(RunService.RenderStepped, function(dt)
		if kick <= 0 then
			return
		end
		kick = math.max(0, kick - dt / settleTime)
		local amount = kick * kick
		weld.C0 = base * CFrame.new(0, -distance * amount, 0) * CFrame.Angles(angle * amount, 0, 0)
	end)
	ctx.Trove:Add(function()
		if weld.Parent then
			weld.C0 = base
		end
	end)
end
