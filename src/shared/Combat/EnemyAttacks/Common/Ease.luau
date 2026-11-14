--[[
	Ease

	An easing curve's value at `alpha` (clamped to 0-1), for attacks that
	pose an enemy by hand each frame (FenceLine, Charge, MudBomb, Quake).
]]

local TweenService = game:GetService("TweenService")

return function(alpha: number, style: Enum.EasingStyle, direction: Enum.EasingDirection): number
	return TweenService:GetValue(math.clamp(alpha, 0, 1), style, direction)
end
