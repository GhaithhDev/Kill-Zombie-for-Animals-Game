-- Flashes whatever was hit white for a moment.
-- Params: Color (Color3), Duration (seconds).

local TweenService = game:GetService("TweenService")

return function(ctx, params)
	local color = params.Color or Color3.new(1, 1, 1)
	local tweenInfo = TweenInfo.new(params.Duration or 0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

	ctx.Trove:Connect(ctx.Events.HitPredicted, function(hit)
		local model = hit.Target.Model
		if not model or not model.Parent then
			return
		end

		-- One Highlight per model, reused, since Roblox caps how many can
		-- render at once.
		local highlight = model:FindFirstChild("HitFlash") :: Highlight?
		if not highlight then
			highlight = Instance.new("Highlight")
			highlight.Name = "HitFlash"
			highlight.OutlineTransparency = 1
			highlight.DepthMode = Enum.HighlightDepthMode.Occluded
			highlight.Parent = model
		end
		highlight.FillColor = color
		highlight.FillTransparency = 0
		TweenService:Create(highlight, tweenInfo, { FillTransparency = 1 }):Play()
	end)
end
