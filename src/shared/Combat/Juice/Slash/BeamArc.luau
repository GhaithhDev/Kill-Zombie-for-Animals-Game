--[[
	BeamArc

	A glowing arc drawn with beams: a row of segments round a circle, each a
	coloured GlowBeam under a white CoreBeam (Effects.Slash templates), curved
	so the row reads as one smooth crescent. Its outer edge stays on the
	circle; its width can taper from a thin tail to a wide head and it fades
	toward the tail. The swing arcs (Arc) and the shockwave rings (Ring) are
	both drawn with it.

	The arc lies in its Holder's XZ plane, round the Holder's centre. Angle 0 is
	-Z (ahead); angles grow toward +X, so an arc from tail to head runs left to
	right as seen from above, and a plane flipped over runs right to left.
]]

--//Modules
local SlashAssets = require(script.Parent.SlashAssets)

export type Shape = {
	TailWidth: number, -- share of the width at the tail (0..1)
	HeadWidth: number, -- share at the head
	Peak: number, -- where along it (0 tail, 1 head) it's widest
	TailFade: number, -- how quickly it fades toward the tail (0: no fade)
}

export type BeamArc = {
	Holder: BasePart,
	Place: (self: BeamArc, frame: CFrame, radius: number, tail: number, head: number, width: number, transparency: number) -> (),
	PointAt: (self: BeamArc, degrees: number, radius: number) -> Vector3,
}

local BeamArc = {}
BeamArc.__index = BeamArc

-- An even arc: a full ring, no taper and no fade.
BeamArc.EVEN = { TailWidth = 1, HeadWidth = 1, Peak = 0.5, TailFade = 0 } :: Shape

local function widthShare(shape: Shape, along: number): number
	if along <= shape.Peak then
		local t = if shape.Peak > 0 then along / shape.Peak else 1
		return shape.TailWidth + (1 - shape.TailWidth) * math.sin(t * math.pi / 2)
	end
	local t = (along - shape.Peak) / (1 - shape.Peak)
	return 1 - (1 - shape.HeadWidth) * t * t
end

local function opacityShare(shape: Shape, along: number): number
	if shape.TailFade <= 0 then
		return 1
	end
	return math.clamp(along, 0, 1) ^ shape.TailFade
end

-- A new arc of `segments` beams, its glow tinted `color`. Nil if the templates
-- are missing. Destroy it with its Holder.
function BeamArc.new(segments: number, color: Color3, shape: Shape): BeamArc?
	local holder = SlashAssets.Holder(CFrame.new())
	if not holder then
		return nil
	end
	local attachments = {}
	for i = 0, segments do
		local attachment = Instance.new("Attachment")
		attachment.Parent = holder
		attachments[i] = attachment
	end
	local glows, cores = {}, {}
	for i = 1, segments do
		local glow = SlashAssets.Clone("GlowBeam") :: Beam?
		local core = SlashAssets.Clone("CoreBeam") :: Beam?
		if not glow or not core then
			holder:Destroy()
			return nil
		end
		for _, beam in { glow, core } do
			beam.Attachment0 = attachments[i - 1]
			beam.Attachment1 = attachments[i]
			beam.Parent = holder
		end
		glow.Color = ColorSequence.new(color)
		glows[i], cores[i] = glow, core
	end
	return setmetatable({
		Holder = holder,
		Segments = segments,
		Shape = shape,
		Attachments = attachments,
		Glows = glows,
		Cores = cores,
	}, BeamArc) :: any
end

-- Where the outer edge at `degrees` is, in the world.
function BeamArc:PointAt(degrees: number, radius: number): Vector3
	local a = math.rad(degrees)
	return self.Holder.CFrame:PointToWorldSpace(Vector3.new(math.sin(a) * radius, 0, -math.cos(a) * radius))
end

-- Draws the arc round `frame`'s centre from `tail` to `head` degrees, its
-- outer edge `radius` studs out, `width` studs across at its widest, and
-- `transparency` (0..1) at its brightest.
function BeamArc:Place(frame: CFrame, radius: number, tail: number, head: number, width: number, transparency: number)
	self.Holder.CFrame = frame
	local segments = self.Segments
	local span = math.rad(head - tail)
	local step = span / segments
	local widths, opacities = {}, {}
	for i = 0, segments do
		local along = i / segments
		local w = math.max(0.01, width * widthShare(self.Shape, along))
		widths[i] = w
		opacities[i] = opacityShare(self.Shape, along)
		local a = math.rad(tail) + span * along
		-- The beam's centre line sits half its width in, so its outer edge
		-- (the texture's bright top) stays on the circle.
		local r = math.max(0.01, radius - w / 2)
		local position = Vector3.new(math.sin(a) * r, 0, -math.cos(a) * r)
		local tangent = Vector3.new(math.cos(a), 0, math.sin(a))
		local outward = Vector3.new(math.sin(a), 0, -math.cos(a))
		-- Axis along the arc (curve control), SecondaryAxis outward: the width
		-- spans it, and the texture's left edge (its bright side) lands on it.
		self.Attachments[i].CFrame = CFrame.fromMatrix(position, tangent, outward)
	end
	-- Each control point a third of the way along a circle's segment.
	local control = 4 / 3 * math.tan(step / 4)
	for i = 1, segments do
		local glow, core = self.Glows[i], self.Cores[i]
		local r0, r1 = radius - widths[i - 1] / 2, radius - widths[i] / 2
		local t0 = 1 - (1 - transparency) * opacities[i - 1]
		local t1 = 1 - (1 - transparency) * opacities[i]
		local fade = NumberSequence.new(t0, t1)
		for _, beam in { glow, core } do
			beam.CurveSize0 = control * r0
			beam.CurveSize1 = control * r1
			beam.Width0 = widths[i - 1]
			beam.Width1 = widths[i]
			beam.Transparency = fade
		end
	end
end

return BeamArc
