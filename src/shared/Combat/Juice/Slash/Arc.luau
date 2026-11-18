--[[
	Arc

	The crescent a swing leaves (SlashConfig.ARC), drawn with BeamArc: its head
	races through the swing, pulling a tapering, glowing arc behind it, flings
	shards off its head as the sweep ends, then dissolves from the tail as it
	thins, fades and drifts on. With it, ARC.LAYERS of crescent images from VFX
	Studio's library (TextureQuad) turn with its middle: a soft coloured glow
	and a sharp white edge.

	`base` is where the slash is centred, facing the way the character faces.
	`plane` turns the arc's plane within it: the step's Tilt about the forward
	axis, and which way it sweeps (BeamArc runs left to right; a right-to-left
	sweep flips the plane over). Angles are measured along the sweep from
	straight ahead.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local SlashConfig = require(ReplicatedStorage.Shared.Configs.SlashConfig)

--//Modules
local Animate = require(script.Parent.Animate)
local BeamArc = require(script.Parent.BeamArc)
local Particles = require(script.Parent.Particles)
local TextureQuad = require(script.Parent.TextureQuad)

local ARC = SlashConfig.ARC

local SHAPE: BeamArc.Shape = {
	TailWidth = ARC.TAIL_WIDTH,
	HeadWidth = ARC.HEAD_WIDTH,
	Peak = ARC.PEAK,
	TailFade = ARC.TAIL_FADE,
}

local Arc = {}

-- The arc's frame at `drift` studs along: centred FORWARD ahead of the base.
local function frameAt(base: CFrame, plane: CFrame, drift: number): CFrame
	return base * CFrame.new(0, 0, -(ARC.FORWARD + drift)) * plane
end

-- Where the arc's outer edge is at `degrees` along its sweep, before any
-- drift: for effects placed where the swing ends (a smash's ground ring).
function Arc.EndPoint(base: CFrame, plane: CFrame, radius: number, degrees: number): Vector3
	local a = math.rad(degrees)
	return frameAt(base, plane, 0):PointToWorldSpace(Vector3.new(math.sin(a) * radius, 0, -math.cos(a) * radius))
end

-- Plays the arc; its middle ends `center` degrees along the sweep, its outer
-- edge `radius` studs out, `width` studs across at its widest. `sparks`
-- shards fly off its head (scaled by the caller for finishers).
function Arc.Play(base: CFrame, plane: CFrame, color: Color3, radius: number, width: number, center: number, sparks: number)
	-- The textured layers go in first, so the beam crescent draws over them.
	local layers = {}
	local holders = {}
	for _, layer in ARC.LAYERS do
		local quad = TextureQuad.new(layer.Image, if layer.Tint then color else SlashConfig.CORE_COLOR, layer.Brightness)
		if quad then
			table.insert(layers, { Quad = quad, Config = layer })
			table.insert(holders, quad.Holder)
		end
	end
	local arc = BeamArc.new(ARC.SEGMENTS, color, SHAPE)
	if not arc then
		for _, holder in holders do
			holder:Destroy()
		end
		return
	end
	table.insert(holders, arc.Holder)
	local headEnd = center + ARC.SPAN / 2
	local headStart = headEnd - ARC.TRAVEL
	local duration = ARC.SWEEP_TIME + ARC.FADE_TIME
	local flung = false

	Animate.Run(duration, holders, function(elapsed)
		local sweep = Animate.QuadOut(elapsed / ARC.SWEEP_TIME)
		local fade = Animate.Progress(elapsed, ARC.SWEEP_TIME, ARC.FADE_TIME)
		local head = headStart + ARC.TRAVEL * sweep
		local tail = math.max(headStart, head - ARC.SPAN)
		-- Dissolving: the tail catches up with the head.
		tail += (head - tail) * ARC.DISSOLVE * fade * fade
		local opened = Animate.QuadOut(elapsed / ARC.GROW_TIME)
		local thinned = 1 - (1 - ARC.FADE_WIDTH) * fade
		local frame = frameAt(base, plane, ARC.DRIFT * elapsed / duration)
		arc:Place(frame, radius, tail, math.max(head, tail + 1), width * opened * thinned, fade * fade)

		-- The layers turn with the arc's middle, open with it and fade with it.
		local middle = (tail + head) / 2
		local shown = opened * (1 - fade)
		for _, layer in layers do
			local config = layer.Config
			local angle = middle - config.Lag
			local size = config.Size * radius * (0.85 + 0.15 * opened)
			-- Out along `angle` so the crescent's outer edge sits on the circle.
			local a = math.rad(angle)
			local out = radius - config.Edge * size
			local centre = frame * CFrame.new(math.sin(a) * out, 0, -math.cos(a) * out)
			layer.Quad:Place(TextureQuad.Turn(centre, angle, config.TextureAngle), size, 1 - (1 - config.Transparency) * shown)
		end

		if not flung and sweep >= SlashConfig.SPARK_AT then
			flung = true
			-- Off the head, along the way it was moving.
			local a = math.rad(head)
			local along = frame:VectorToWorldSpace(Vector3.new(math.cos(a), 0, math.sin(a)))
			Particles.Sparks(arc:PointAt(head, radius), color, sparks, along, ARC.HEAD_SPREAD)
		end
	end)
end

return Arc
