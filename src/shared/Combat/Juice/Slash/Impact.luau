--[[
	Impact

	What a slash does to an enemy it hits (SlashConfig.IMPACT): a star flare
	over a spiky burst (VFX Studio textures), a burst of shards, and a streak of light across it along the swing that snaps
	out from its centre, then thins away. A cross is two streaks.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local SlashConfig = require(ReplicatedStorage.Shared.Configs.SlashConfig)

--//Modules
local Animate = require(script.Parent.Animate)
local Particles = require(script.Parent.Particles)
local Streak = require(script.Parent.Streak)

local IMPACT = SlashConfig.IMPACT

local Impact = {}

-- Where an impact on `model` goes and how long its streak is: the model's
-- widest side times LENGTH_SHARE times `scale`, clamped.
function Impact.Measure(model: Model, scale: number): (Vector3, number)
	local box, size = model:GetBoundingBox()
	local widest = math.max(size.X, size.Y, size.Z)
	return box.Position, math.clamp(widest * IMPACT.LENGTH_SHARE * scale, IMPACT.MIN_LENGTH, IMPACT.MAX_LENGTH)
end

local function streakAcross(center: Vector3, across: Vector3, color: Color3, length: number, scale: number)
	local streak = Streak.new(color)
	if not streak then
		return
	end
	local half = across.Unit
	local duration = IMPACT.GROW_TIME + IMPACT.FADE_TIME
	Animate.Run(duration, { streak.Holder }, function(elapsed)
		local reach = length / 2 * Animate.QuadOut(elapsed / IMPACT.GROW_TIME)
		local fade = Animate.Progress(elapsed, IMPACT.GROW_TIME, IMPACT.FADE_TIME)
		local thin = (1 - fade) * scale
		streak:Place(center - half * reach, center + half * math.max(0.05, reach), IMPACT.WIDTH * thin, IMPACT.CORE_WIDTH * thin, fade * fade)
	end)
end

-- Plays an impact at `center`: streaks along each of `directions`, `length`
-- studs long, everything `scale` times its configured size, `sparks` shards.
function Impact.Play(center: Vector3, directions: { Vector3 }, color: Color3, length: number, scale: number, sparks: number)
	Particles.Flash("Burst", center, color, IMPACT.BURST_SIZE * scale, true)
	Particles.Flash("Flare", center, color, IMPACT.FLARE_SIZE * scale)
	Particles.Sparks(center, color, sparks, nil, nil)
	for _, direction in directions do
		if direction.Magnitude > 1e-3 then
			streakAcross(center, direction, color, length, scale)
		end
	end
end

return Impact
