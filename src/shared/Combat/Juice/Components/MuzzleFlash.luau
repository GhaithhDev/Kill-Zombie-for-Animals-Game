-- A flash of light at the gun's Muzzle attachment on every shot, on every
-- client that sees the gun.
-- Params: Size (studs), Color (Color3), Duration (seconds), Attachment (the
-- attachment it flashes at instead, e.g. the Rocket Launcher's Backblast).
-- A gun can have several.

local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

return function(ctx, params)
	local name = params.Attachment or "Muzzle"
	local muzzle = ctx.Model:FindFirstChild(name, true) :: Attachment?
	if not muzzle or not muzzle:IsA("Attachment") then
		warn(`MuzzleFlash: {ctx.Model.Name} has no {name} attachment`)
		return
	end
	local size = params.Size or 1.2
	local color = params.Color or Color3.fromRGB(255, 210, 110)
	local duration = params.Duration or 0.06
	local tweenInfo = TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

	ctx.Trove:Connect(ctx.Events.Fired, function()
		local flash = Instance.new("Part")
		flash.Shape = Enum.PartType.Ball
		flash.Anchored = true
		flash.CanCollide = false
		flash.CanQuery = false
		flash.CanTouch = false
		flash.CastShadow = false
		flash.Material = Enum.Material.Neon
		flash.Color = color
		flash.Size = Vector3.one * size
		flash.CFrame = CFrame.new(muzzle.WorldPosition)

		local light = Instance.new("PointLight")
		light.Color = color
		light.Range = size * 8
		light.Brightness = 3
		light.Parent = flash
		flash.Parent = Workspace

		TweenService:Create(flash, tweenInfo, { Size = Vector3.one * size * 0.2, Transparency = 1 }):Play()
		TweenService:Create(light, tweenInfo, { Brightness = 0 }):Play()
		task.delay(duration, function()
			flash:Destroy()
		end)
	end)
end
