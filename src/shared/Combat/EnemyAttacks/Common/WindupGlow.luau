--[[
	WindupGlow

	The red glow an attack can show through its wind-up (Animation, Lunge,
	Lob, Cone and Spin use it, JumpSmash doesn't): it builds from the attack's start to its hit,
	then fades over EnemyAttacksConfig.WindupGlow.FadeTime. It's the glow
	layer of the model's Tint, so a hit flash shows over it.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local Tint = require(ReplicatedStorage.Shared.Combat.Juice.Tint)

local GLOW = EnemyAttacksConfig.WindupGlow

local WindupGlow = {}

-- Glows at `fill` transparency, or stops glowing (nil).
local function show(enemy, fill: number?)
	local model = enemy.Model
	if model then
		Tint.SetGlow(model, if fill then GLOW.Color else nil, fill)
	end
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
