-- A gun's charge (the Plasma Cannon's Core), on every client that sees the
-- gun: as a shot starts charging (Swing) the part swells and its PointLight
-- brightens over the gun's HitTime, faster toward the end; when it fires
-- (Fired) they flash brighter still and settle back. Other players' shots
-- arrive already fired, so they only see the flash.
-- Params: Part (default "Core"), Swell (its size at full charge, as a share
-- of its own, default 1.35), Brightness (the light's at full charge, default
-- 6), Settle (seconds back to rest after the shot, default 0.35).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local WeaponStats = require(ReplicatedStorage.Shared.Combat.WeaponStats)

-- At the shot, how much past full charge the flash goes.
local FLASH = 1.25

return function(ctx, params)
	local name = params.Part or "Core"
	local part = ctx.Model:FindFirstChild(name, true)
	if not part or not part:IsA("BasePart") then
		warn(`ChargeGlow: {ctx.Model.Name} has no part {name}`)
		return
	end
	local light = part:FindFirstChildWhichIsA("PointLight")
	-- A gun has no chain, so every shot is step 1.
	local chargeTime = WeaponStats.Get(ctx.Weapon.Config, "HitTime", 1)
	local swell = params.Swell or 1.35
	local fullBrightness = params.Brightness or 6
	local settleTime = params.Settle or 0.35

	local baseSize = part.Size
	local baseBrightness = if light then light.Brightness else 0
	-- What's showing: 0 at rest, 1 at full charge, FLASH at the shot.
	local charge = 0
	local chargingSince: number? = nil
	local settleFrom: number? = nil
	local settledAt = 0

	local function show(amount: number)
		charge = amount
		part.Size = baseSize * (1 + (swell - 1) * amount)
		if light then
			light.Brightness = baseBrightness + (fullBrightness - baseBrightness) * amount
		end
	end

	ctx.Trove:Connect(ctx.Events.Swing, function()
		chargingSince = os.clock()
		settleFrom = nil
	end)
	ctx.Trove:Connect(ctx.Events.Fired, function()
		chargingSince = nil
		show(FLASH)
		settleFrom = charge
		settledAt = os.clock()
	end)
	ctx.Trove:Connect(RunService.RenderStepped, function()
		if chargingSince then
			local progress = if chargeTime > 0 then math.min((os.clock() - chargingSince) / chargeTime, 1) else 1
			show(progress * progress)
		elseif settleFrom then
			local progress = math.min((os.clock() - settledAt) / settleTime, 1)
			show(settleFrom * (1 - progress) ^ 2)
			if progress >= 1 then
				settleFrom = nil
			end
		end
	end)
	ctx.Trove:Add(function()
		if part.Parent then
			show(0)
		end
	end)
end
