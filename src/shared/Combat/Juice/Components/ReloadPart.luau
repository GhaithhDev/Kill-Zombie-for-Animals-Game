-- Hides a part of the gun as a shot leaves (it flies as the shell, the gun's
-- Projectile Part) and shows it again once the gun has reloaded, on every
-- client that sees the gun: the Rocket Launcher's rocket.
-- Params: Part (the part's name; default the gun's Projectile Part),
-- ReloadAt (when it's back, as a share of the gun's Cooldown, default 0.8).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local WeaponsConfig = require(ReplicatedStorage.Shared.Configs.WeaponsConfig)
local WeaponStats = require(ReplicatedStorage.Shared.Combat.WeaponStats)

return function(ctx, params)
	local config = ctx.Weapon.Config
	local name = params.Part or WeaponsConfig.GetProjectileStat(config, "Part")
	local part = name and ctx.Model:FindFirstChild(name, true)
	if not part or not part:IsA("BasePart") then
		warn(`ReloadPart: {ctx.Model.Name} has no part {name}`)
		return
	end
	-- The camera or a weapon reveal may be hiding the whole gun, so the part
	-- shows again as transparent as the Handle.
	local handle = ctx.Model.PrimaryPart
	-- A gun has no chain, so every shot is step 1.
	local reloadTime = (params.ReloadAt or 0.8) * WeaponStats.Get(config, "Cooldown", 1)

	local hiddenUntil: number? = nil

	local function show()
		hiddenUntil = nil
		part.LocalTransparencyModifier = if handle then handle.LocalTransparencyModifier else 0
	end

	ctx.Trove:Connect(ctx.Events.Fired, function()
		hiddenUntil = os.clock() + reloadTime
		part.LocalTransparencyModifier = 1
	end)
	ctx.Trove:Connect(RunService.RenderStepped, function()
		if not hiddenUntil then
			return
		end
		if os.clock() >= hiddenUntil then
			show()
		else
			-- Again every frame: the camera sets every part of the character's
			-- transparency while it's close.
			part.LocalTransparencyModifier = 1
		end
	end)
	ctx.Trove:Add(show)
end
