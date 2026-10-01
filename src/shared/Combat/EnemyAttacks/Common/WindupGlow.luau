--[[
	WindupGlow

	The red glow an attack can show through its wind-up (Animation and Lunge
	use it, JumpSmash doesn't): it builds from the attack's start to its hit,
	then fades over EnemyAttacksConfig.WindupGlow.FadeTime. It's its own
	Highlight on the model, so hit flashes don't fight it.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local GLOW = EnemyAttacksConfig.WindupGlow
local GLOW_NAME = "AttackGlow"

local WindupGlow = {}

local function show(enemy, fill: number?)
	local model = enemy.Model
	local glow = model and model:FindFirstChild(GLOW_NAME) :: Highlight?
	if not fill then
		if glow then
			glow.Enabled = false
		end
		return
	end
	if not model then
		return
	end
	if not glow then
		glow = Instance.new("Highlight")
		glow.Name = GLOW_NAME
		glow.FillColor = GLOW.Color
		glow.OutlineTransparency = 1
		glow.DepthMode = Enum.HighlightDepthMode.Occluded
		glow.Parent = model
	end
	glow.Enabled = true
	glow.FillTransparency = fill
end

-- Shows the glow for `clock`; returns false once it has faded out.
function WindupGlow.Update(enemy, attack, clock: number): boolean
	local strongest = GLOW.FillTransparency
	if clock < attack.StartAt then
		show(enemy, nil)
	elseif clock < attack.LandsAt then
		local alpha = (clock - attack.StartAt) / math.max(attack.LandsAt - attack.StartAt, 0.01)
		show(enemy, 1 - (1 - strongest) * alpha)
	else
		local alpha = (clock - attack.LandsAt) / GLOW.FadeTime
		if alpha >= 1 then
			show(enemy, nil)
			return false
		end
		show(enemy, strongest + (1 - strongest) * alpha)
	end
	return true
end

function WindupGlow.Stop(enemy)
	show(enemy, nil)
end

return WindupGlow
