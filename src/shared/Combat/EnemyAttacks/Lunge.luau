--[[
	Lunge

	A melee attack (Common/Melee) the enemy acts out with its whole body, so
	it needs no animation: through the wind-up it glows (Common/WindupGlow),
	pulls back and tips back, then lunges forward as the hit lands and
	settles back to standing. Its look is in EnemyAttacksConfig.Kinds.Lunge.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local Melee = require(script.Parent.Common.Melee)
local WindupGlow = require(script.Parent.Common.WindupGlow)

local get = EnemyAttacksConfig.Get

local Lunge = {}

Lunge.Validate = Melee.Validate
Lunge.Plan = Melee.Plan
Lunge.Hits = Melee.Hits

-- Pushed `shove` studs forward and tipped `lean` degrees forward (negative is
-- back), over its feet rather than its middle.
local function pose(enemy, shove: number, lean: number): CFrame
	return CFrame.new(0, -enemy.HipHeight, -shove)
		* CFrame.Angles(-math.rad(lean), 0, 0)
		* CFrame.new(0, enemy.HipHeight, 0)
end

function Lunge.Draw(enemy, attack, clock: number): (CFrame?, boolean)
	local glowing = WindupGlow.Update(enemy, attack, clock)
	if clock < attack.StartAt then
		return nil, false
	end

	local config = attack.Config
	local pullback, leanBack = get(config, "WindupPullback"), get(config, "WindupLean")
	if clock < attack.LandsAt then
		local alpha = (clock - attack.StartAt) / math.max(attack.LandsAt - attack.StartAt, 0.01)
		local eased = 1 - (1 - alpha) ^ 2
		return pose(enemy, -pullback * eased, -leanBack * eased), false
	end

	local alpha = (clock - attack.LandsAt) / get(config, "LungeTime")
	if alpha >= 1 then
		return nil, not glowing
	end
	-- From the leaned-back pose, snapping out to the lunge early and settling
	-- back to standing.
	local settle = (1 - alpha) ^ 3
	local lunge = math.sin(math.pi * math.sqrt(alpha))
	return pose(
		enemy,
		-pullback * settle + get(config, "LungeDistance") * lunge,
		-leanBack * settle + get(config, "LungeLean") * lunge
	),
		false
end

function Lunge.Stop(enemy)
	WindupGlow.Stop(enemy)
end

return Lunge
