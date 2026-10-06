-- The Harpoon Gun's shot, on every client that sees the gun. Its Harpoon flies
-- out as the projectile (the gun's Projectile Part) on a rope and is reeled
-- back in to dock on the gun (Projectile ReturnSpeed), so the one on the gun
-- hides from the shot until the flying one is back (its Tether events). The
-- Reel (held by a Weld named ReelWeld, turning about its C0's Y like
-- BarrelSpin's barrels) turns with the rope: out as it pays out, back as it
-- winds in.
-- Params: TurnsPerStud (reel turns per stud of rope, default 0.06; the real
-- ratio would spin too fast to see).

local RunService = game:GetService("RunService")

-- Shown again this long after the last word from a harpoon, in case none ever
-- comes back (a shot that drew a streak instead).
local GIVE_UP_TIME = 1

return function(ctx, params)
	local harpoon = ctx.Model:FindFirstChild("Harpoon", true)
	local reel = ctx.Model:FindFirstChild("Reel", true)
	local weld = reel and reel:FindFirstChild("ReelWeld")
	if not harpoon or not harpoon:IsA("BasePart") or not weld or not weld:IsA("Weld") then
		warn(`HarpoonReel: {ctx.Model.Name} needs a Harpoon part and a Reel part with a ReelWeld`)
		return
	end
	-- The camera or a weapon reveal may be hiding the whole gun, so the harpoon
	-- shows again as transparent as the Handle.
	local handle = ctx.Model.PrimaryPart
	local radiansPerStud = (params.TurnsPerStud or 0.06) * 2 * math.pi

	local base = weld.C0
	local hidden = false
	local giveUpAt = 0
	-- Rope paid out (studs) per harpoon still out.
	local out: { [any]: number } = {}

	local function show()
		hidden = false
		table.clear(out)
		if weld.Parent then
			weld.C0 = base
		end
		harpoon.LocalTransparencyModifier = if handle then handle.LocalTransparencyModifier else 0
	end

	ctx.Trove:Connect(ctx.Events.Fired, function()
		hidden = true
		giveUpAt = os.clock() + GIVE_UP_TIME
		harpoon.LocalTransparencyModifier = 1
	end)
	ctx.Trove:Connect(ctx.Events.Tether, function(key, paidOut: number, docked: boolean)
		giveUpAt = os.clock() + GIVE_UP_TIME
		if docked then
			out[key] = nil
			if next(out) == nil then
				show()
			end
		else
			out[key] = paidOut
		end
	end)
	ctx.Trove:Connect(RunService.RenderStepped, function()
		if not hidden then
			return
		end
		if os.clock() > giveUpAt then
			show()
			return
		end
		local paidOut = 0
		for _, length in out do
			paidOut = math.max(paidOut, length)
		end
		-- Turning against the C0's Y rolls the top of the spool toward the
		-- muzzle, after the harpoon.
		weld.C0 = base * CFrame.Angles(0, -paidOut * radiansPerStud, 0)
		-- Again every frame: the camera sets every part of the character's
		-- transparency while it's close.
		harpoon.LocalTransparencyModifier = 1
	end)
	ctx.Trove:Add(show)
end
