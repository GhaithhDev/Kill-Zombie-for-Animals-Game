-- Spins a part of the gun (the Minigun's Barrels, the Laser Rifle's Prongs),
-- held by a Weld named after it (BarrelsWeld) whose C0 sits on the spin axis,
-- while it spins up and fires, winding up and down over the weapon's
-- SpinUpTime. The local gun spins on its Spin event; other players' guns spin
-- while their shots keep arriving.
-- Params: Part (the part to spin, default "Barrels"; its Weld is
-- <Part>Weld), Speed (radians per second at full spin), Sound (played as the
-- local gun starts spinning), EndSound (played as it stops wanting to spin).
-- Either sound may be { Path = name, StartAt = seconds } (see
-- JuiceDirector.PlaySound).

local RunService = game:GetService("RunService")

-- Another player's gun keeps spinning this long after its last shot.
local REMOTE_SPIN_TIME = 0.3

return function(ctx, params)
	local name = params.Part or "Barrels"
	local part = ctx.Model:FindFirstChild(name, true)
	local weld = part and part:FindFirstChild(name .. "Weld")
	if not weld or not weld:IsA("Weld") then
		warn(`BarrelSpin: {ctx.Model.Name} has no {name} part with a {name}Weld`)
		return
	end
	local fullSpeed = params.Speed or 25
	-- Full speed is reached over SpinUpTime; a gun without one snaps to it.
	local acceleration = fullSpeed / math.max(ctx.Weapon.Config.SpinUpTime or 0, 0.05)

	local base = weld.C0
	local spinning = false
	local firedUntil = 0
	local speed = 0
	local angle = 0

	ctx.Trove:Connect(ctx.Events.Spin, function(isSpinning: boolean)
		if ctx.IsLocal and isSpinning ~= spinning then
			local sound = if isSpinning then params.Sound else params.EndSound
			if sound then
				ctx.Director.PlaySound(sound)
			end
		end
		spinning = isSpinning
	end)
	ctx.Trove:Connect(ctx.Events.Fired, function()
		firedUntil = os.clock() + REMOTE_SPIN_TIME
	end)
	ctx.Trove:Connect(RunService.RenderStepped, function(dt)
		local wanted = if spinning or os.clock() < firedUntil then fullSpeed else 0
		if speed == 0 and wanted == 0 then
			return
		end
		if speed < wanted then
			speed = math.min(wanted, speed + acceleration * dt)
		else
			speed = math.max(wanted, speed - acceleration * dt)
		end
		angle = (angle + speed * dt) % (2 * math.pi)
		-- The barrels turn about their own length, the Handle's +Y.
		weld.C0 = base * CFrame.Angles(0, angle, 0)
	end)
	ctx.Trove:Add(function()
		if weld.Parent then
			weld.C0 = base
		end
	end)
end
