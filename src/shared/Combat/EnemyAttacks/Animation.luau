--[[
	Animation

	A melee attack (Common/Melee) that plays an animation: the attack's
	Animation (an AnimationsConfig key) starts with the attack, and its Windup
	is the seconds from there to the animation's impact, when the hit lands.
	It glows through the wind-up (Common/WindupGlow).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AnimationsConfig = require(ReplicatedStorage.Shared.Configs.Animations.AnimationsConfig)

local Melee = require(script.Parent.Common.Melee)
local WindupGlow = require(script.Parent.Common.WindupGlow)

local Animation = {}

Animation.Plan = Melee.Plan
Animation.Hits = Melee.Hits

function Animation.Validate(config, where: string)
	Melee.Validate(config, where)
	if typeof(config.Animation) ~= "string" or AnimationsConfig[config.Animation] == nil then
		error(`{where}: Animation "{tostring(config.Animation)}" isn't an AnimationsConfig entry`)
	end
end

function Animation.Draw(enemy, attack, clock: number): (CFrame?, boolean)
	local state = attack.State
	if not state.Played and clock >= attack.StartAt then
		state.Played = true
		if enemy.Animations then
			enemy.Animations:Play(attack.Config.Animation)
		end
	end
	local glowing = WindupGlow.Update(enemy, attack, clock)
	return nil, state.Played and not glowing
end

function Animation.Stop(enemy)
	WindupGlow.Stop(enemy)
end

return Animation
