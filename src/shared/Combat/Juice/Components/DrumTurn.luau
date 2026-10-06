-- The Grenade Launcher's drum, on every client that sees the gun. As a shot
-- leaves, the Grenade in the barrel hides (it flies as the shell, the gun's
-- Projectile Part) and the Cylinder (held by a Weld named CylinderWeld,
-- turning about its C0's Y like BarrelSpin's barrels) turns one chamber,
-- bringing the next grenade up, which shows as the turn ends.
-- Params: Chambers (default 6), Delay (seconds after the shot the turn
-- starts, default 0.1), TurnTime (seconds, default 0.25).

local RunService = game:GetService("RunService")

return function(ctx, params)
	local grenade = ctx.Model:FindFirstChild("Grenade", true)
	local cylinder = ctx.Model:FindFirstChild("Cylinder", true)
	local weld = cylinder and cylinder:FindFirstChild("CylinderWeld")
	if not grenade or not grenade:IsA("BasePart") or not weld or not weld:IsA("Weld") then
		warn(`DrumTurn: {ctx.Model.Name} needs a Grenade part and a Cylinder part with a CylinderWeld`)
		return
	end
	-- The camera or a weapon reveal may be hiding the whole gun, so the grenade
	-- shows again as transparent as the Handle.
	local handle = ctx.Model.PrimaryPart
	local chamber = 2 * math.pi / (params.Chambers or 6)
	local delay = params.Delay or 0.1
	local turnTime = params.TurnTime or 0.25

	local base = weld.C0
	-- Where the drum rests, as an angle about its axle.
	local resting = 0
	local firedAt: number? = nil

	local function show()
		grenade.LocalTransparencyModifier = if handle then handle.LocalTransparencyModifier else 0
	end

	ctx.Trove:Connect(ctx.Events.Fired, function()
		-- A shot mid-turn finishes that turn at once.
		if firedAt then
			resting = (resting + chamber) % (2 * math.pi)
		end
		firedAt = os.clock()
		grenade.LocalTransparencyModifier = 1
	end)
	ctx.Trove:Connect(RunService.RenderStepped, function()
		if not firedAt then
			return
		end
		local progress = math.clamp((os.clock() - firedAt - delay) / turnTime, 0, 1)
		local eased = 1 - (1 - progress) ^ 2
		weld.C0 = base * CFrame.Angles(0, resting + chamber * eased, 0)
		if progress >= 1 then
			resting = (resting + chamber) % (2 * math.pi)
			firedAt = nil
			show()
		else
			-- Again every frame: the camera sets every part of the character's
			-- transparency while it's close.
			grenade.LocalTransparencyModifier = 1
		end
	end)
	ctx.Trove:Add(function()
		if weld.Parent then
			weld.C0 = base
		end
		show()
	end)
end
