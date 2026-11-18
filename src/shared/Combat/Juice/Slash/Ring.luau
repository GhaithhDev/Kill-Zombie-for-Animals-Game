--[[
	Ring

	A finisher's shockwave (SlashConfig.RING): ring images from VFX Studio's
	library (RING.LAYERS, each a flat TextureQuad) bursting out from a point
	with shards while they turn and fade. At a thrust's tip it faces along the
	thrust; under a smash it lies on the ground, found with a ray down from
	where the swing ended, with a puff of dust.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local SlashConfig = require(ReplicatedStorage.Shared.Configs.SlashConfig)

--//Modules
local Animate = require(script.Parent.Animate)
local Effects = require(script.Parent.Parent.Effects)
local Particles = require(script.Parent.Particles)
local TextureQuad = require(script.Parent.TextureQuad)
local WorldFilter = require(script.Parent.Parent.Parent.WorldFilter)

local RING = SlashConfig.RING

local Ring = {}

-- Bursts a ring lying in `frame`'s XZ plane (its normal along frame's Y),
-- `scale` times its configured size.
function Ring.Play(frame: CFrame, color: Color3, scale: number, sparks: number)
	local layers = {}
	local holders = {}
	for _, layer in RING.LAYERS do
		local quad = TextureQuad.new(layer.Image, if layer.Tint then color else SlashConfig.CORE_COLOR, layer.Brightness)
		if quad then
			table.insert(layers, { Quad = quad, Config = layer })
			table.insert(holders, quad.Holder)
		end
	end
	if #layers == 0 then
		return
	end
	Animate.Run(RING.TIME, holders, function(elapsed)
		local alpha = elapsed / RING.TIME
		local grown = Animate.QuadOut(alpha)
		local radius = (RING.START_RADIUS + (RING.END_RADIUS - RING.START_RADIUS) * grown) * scale
		for _, layer in layers do
			local config = layer.Config
			-- Sized so the ring's outer edge is `radius` out.
			local turned = frame * CFrame.Angles(0, -math.rad(config.Spin * alpha), 0)
			local fade = alpha ^ config.FadePower
			layer.Quad:Place(turned, radius / config.Edge, 1 - (1 - config.Transparency) * (1 - fade))
		end
	end)
	Particles.Sparks(frame.Position, color, sparks, nil, nil)
end

-- A ring standing across `direction` at `point` (a thrust's tip).
function Ring.AtTip(point: Vector3, direction: Vector3, color: Color3, scale: number, sparks: number)
	-- Its Y (the ring's normal) along the thrust.
	Ring.Play(CFrame.lookAt(point, point + direction) * CFrame.Angles(math.pi / 2, 0, 0), color, scale, sparks)
end

-- A ring on the ground under `point`, with dust; nothing when no ground is
-- within reach below it.
function Ring.OnGround(point: Vector3, exclude: { Instance }, color: Color3, scale: number, sparks: number)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = WorldFilter.Exclude(exclude)
	params.RespectCanCollide = true
	local hit = Workspace:Raycast(
		point + Vector3.yAxis * RING.PROBE_LIFT,
		Vector3.yAxis * -(RING.GROUND_PROBE + RING.PROBE_LIFT),
		params
	)
	if not hit then
		return
	end
	local ground = hit.Position + Vector3.yAxis * RING.GROUND_OFFSET
	Ring.Play(CFrame.new(ground), color, scale, sparks)
	Effects.Burst(ground, RING.DUST_COLOR, RING.DUST_PARTICLES)
end

return Ring
