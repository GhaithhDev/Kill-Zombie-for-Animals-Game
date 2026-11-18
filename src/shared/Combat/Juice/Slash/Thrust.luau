--[[
	Thrust

	A stab's spear of light (SlashConfig.THRUST): a Streak shooting out straight
	ahead from just in front of the character, shards bursting forward from its
	tip, then thinning and fading as it slides on.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local SlashConfig = require(ReplicatedStorage.Shared.Configs.SlashConfig)

--//Modules
local Animate = require(script.Parent.Animate)
local Particles = require(script.Parent.Particles)
local Streak = require(script.Parent.Streak)

local THRUST = SlashConfig.THRUST

local Thrust = {}

-- Plays it along `base`'s look, `scale` times its configured size. Returns
-- where its tip ends up, for a ring there.
function Thrust.Play(base: CFrame, color: Color3, scale: number, sparks: number): Vector3
	local length = THRUST.LENGTH * scale
	local tip = (base * CFrame.new(0, 0, -(THRUST.START + length))).Position
	local streak = Streak.new(color)
	if not streak then
		return tip
	end
	local fadeFrom = THRUST.GROW_TIME + THRUST.HOLD_TIME
	local duration = fadeFrom + THRUST.FADE_TIME
	local burst = false
	Animate.Run(duration, { streak.Holder }, function(elapsed)
		local grown = Animate.QuadOut(elapsed / THRUST.GROW_TIME)
		local fade = Animate.Progress(elapsed, fadeFrom, THRUST.FADE_TIME)
		local drift = THRUST.DRIFT * elapsed / duration
		local back = (base * CFrame.new(0, 0, -(THRUST.START + drift))).Position
		local front = (base * CFrame.new(0, 0, -(THRUST.START + drift + math.max(0.05, length * grown)))).Position
		local thin = 1 - fade
		streak:Place(back, front, THRUST.WIDTH * scale * thin, THRUST.CORE_WIDTH * scale * thin, fade * fade, THRUST.TIP_WIDTH)
		if not burst and grown >= SlashConfig.SPARK_AT then
			burst = true
			Particles.Sparks(front, color, sparks, base.LookVector, THRUST.TIP_SPREAD)
		end
	end)
	return tip
end

return Thrust
