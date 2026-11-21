--[[
	LavaEffects

	Lava effects built in code for attacks that burn the ground, on the client:

	  Rift(...)  one stretch of a burning crack along a lane: a molten channel
	             with a hot seam, split dark rock either side and a plume of
	             flame, rising out of the ground, standing, then sinking away.
	             Stretches laid end to end meet flush (both ends sit on the
	             lane's middle), so a lane reads as one crack. Spokes'
	             SegmentStyle "Rift" (the Molten Colossus's Magma Fissure).
	  Blast(...) a lava explosion on the ground: jets of fire arcing out, a
	             burst of flame, ash and cinders, and a ring tracing the
	             pressure front. Spokes' LavaBlast explosions (its Explosive
	             Lanes), under the kind's own fireball.

	Everything goes in WorldFilter.PropsFolder and removes itself on its own
	timer. A blast's particles and jets run on JuiceDirector's time scale
	when it goes off (slow motion), like the other bursts; a rift's rise and
	sink are tweens, like Spokes' roots. Tunables:
	EnemyAttacksConfig.LAVA_EFFECTS.
]]

--!strict

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

--//Configs
local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

--//Modules
local JuiceDirector = require(script.Parent.Parent.Parent.Juice.JuiceDirector)
local WorldFilter = require(script.Parent.Parent.Parent.WorldFilter)

local LAVA = EnemyAttacksConfig.LAVA_EFFECTS
local CINDERS = LAVA.CINDERS
local RIFT = LAVA.RIFT
local BLAST = LAVA.BLAST
local UP = Vector3.yAxis

local LavaEffects = {}

local random = Random.new()

local function between(range: NumberRange): number
	return random:NextNumber(range.Min, range.Max)
end

local function scaledRange(range: NumberRange, scale: number): NumberRange
	return NumberRange.new(range.Min * scale, range.Max * scale)
end

-- An anchored, untouchable, shadowless part.
local function newPart(parent: Instance, name: string, frame: CFrame, size: Vector3, color: Color3, material: Enum.Material, class: string?): BasePart
	local part = Instance.new(class or "Part") :: BasePart
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Material = material
	part.Color = color
	part.Size = size
	part.CFrame = frame
	part.Parent = parent
	return part
end

-- A particle emitter, off, on the juice clock.
local function newEmitter(parent: Instance, texture: string, color: ColorSequence, size: NumberSequence, speed: NumberRange, life: NumberRange, light: number?): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Enabled = false
	emitter.Texture = texture
	emitter.Color = color
	emitter.Size = size
	emitter.Speed = speed
	emitter.Lifetime = life
	emitter.LightEmission = light or 0
	emitter.SpreadAngle = Vector2.new(LAVA.SPREAD, LAVA.SPREAD)
	emitter.Rotation = NumberRange.new(-180, 180)
	emitter.RotSpeed = NumberRange.new(-LAVA.SPIN, LAVA.SPIN)
	emitter.Transparency = LAVA.PARTICLE_TRANSPARENCY
	emitter.TimeScale = JuiceDirector.TimeScale()
	emitter.Parent = parent
	return emitter
end

-- `count` cinders thrown up out of `parent` at up to `speed` studs a second.
local function emitCinders(parent: Instance, count: number, speed: number)
	local cinders = newEmitter(
		parent,
		LAVA.SPARK_TEXTURE,
		ColorSequence.new(LAVA.HOT_COLOR, LAVA.MOLTEN_COLOR),
		NumberSequence.new(CINDERS.SIZE, CINDERS.END_SIZE),
		NumberRange.new(speed * CINDERS.MIN_SPEED_SHARE, speed),
		CINDERS.LIFE,
		CINDERS.LIGHT
	)
	cinders.SpreadAngle = Vector2.new(CINDERS.SPREAD, CINDERS.SPREAD)
	cinders.Acceleration = -UP * CINDERS.GRAVITY
	cinders:Emit(count)
end

------------------------------------------------------------------------
-- Rift
------------------------------------------------------------------------

-- One kinked piece of the crack from `a` to `b`: channel, seam, and a rock
-- wedge either side.
local function riftPiece(group: Model, a: Vector3, b: Vector3, width: number)
	local axis = CFrame.lookAt((a + b) / 2, b)
	local span = (b - a).Magnitude + RIFT.OVERLAP
	newPart(group, "MoltenChannel", axis, Vector3.new(width * RIFT.CHANNEL_WIDTH, RIFT.CHANNEL_HEIGHT, span), LAVA.MOLTEN_COLOR, Enum.Material.Neon)
	newPart(group, "HotSeam", axis * CFrame.new(RIFT.SEAM_OFFSET), Vector3.new(width * RIFT.SEAM_WIDTH, RIFT.SEAM_HEIGHT, span), LAVA.HOT_COLOR, Enum.Material.Neon)
	for _, side in { -1, 1 } do
		local height = between(RIFT.BANK_HEIGHT)
		-- A wedge's slope faces its +Z; the right one is turned round so both
		-- slope down into the channel.
		local bank = axis
			* CFrame.new(side * width * RIFT.BANK_OFFSET, height * RIFT.BANK_LIFT, 0)
			* CFrame.Angles(0, if side > 0 then math.pi else 0, side * between(RIFT.BANK_TILT))
		local tone = LAVA.BASALT_COLOR:Lerp(LAVA.BASALT_LIGHT_COLOR, random:NextNumber(0, LAVA.BASALT_MIX))
		newPart(group, "SplitBasalt", bank, Vector3.new(width * RIFT.BANK_WIDTH, height, span * RIFT.BANK_LENGTH), tone, Enum.Material.Slate, "WedgePart")
	end
end

-- Where each joint of the crack sits across the lane (studs from its
-- middle): both ends on it, the kinks alternating sides.
local function kinkOffsets(width: number): { number }
	local offsets = { 0 }
	for kink = 1, RIFT.KINKS - 1 do
		local side = if kink % 2 == 1 then -1 else 1
		offsets[kink + 1] = side * between(RIFT.KINK) * width
	end
	offsets[RIFT.KINKS + 1] = 0
	return offsets
end

-- A stretch of crack `length` studs long and `width` across, centred on
-- `center` and running along `direction`: it rises over `rise` seconds,
-- stands `hold`, then sinks away over `sink`.
function LavaEffects.Rift(center: Vector3, direction: Vector3, length: number, width: number, rise: number, hold: number, sink: number)
	local group = Instance.new("Model")
	group.Name = "MoltenRift"
	local frame = CFrame.lookAt(center, center + direction)
	local offsets = kinkOffsets(width)
	local pieceLength = length / RIFT.KINKS
	for piece = 1, RIFT.KINKS do
		local z = length / 2 - (piece - 1) * pieceLength
		local a = frame:PointToWorldSpace(Vector3.new(offsets[piece], RIFT.LIFT, z))
		local b = frame:PointToWorldSpace(Vector3.new(offsets[piece + 1], RIFT.LIFT, z - pieceLength))
		riftPiece(group, a, b, width)
	end

	local vent = newPart(group, "EmberVent", frame + UP * RIFT.VENT_LIFT, Vector3.one * 0.2, LAVA.MOLTEN_COLOR, Enum.Material.Neon)
	vent.Transparency = 1
	local plumeConfig = RIFT.PLUME
	local plume = newEmitter(vent, LAVA.FIRE_TEXTURE, ColorSequence.new(LAVA.HOT_COLOR, LAVA.MOLTEN_COLOR), plumeConfig.SIZE, plumeConfig.SPEED, plumeConfig.LIFE, plumeConfig.LIGHT)
	plume.Rate = plumeConfig.RATE
	plume.Enabled = true
	group.Parent = WorldFilter.PropsFolder()
	emitCinders(vent, RIFT.CINDERS, RIFT.CINDER_SPEED)

	for _, child in group:GetChildren() do
		local part = child :: BasePart
		local goal = part.CFrame
		part.CFrame -= UP * RIFT.RISE_DEPTH
		TweenService:Create(part, TweenInfo.new(rise, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CFrame = goal }):Play()
	end
	task.delay(rise + hold, function()
		if not group.Parent then
			return
		end
		plume.Enabled = false
		for _, child in group:GetChildren() do
			local part = child :: BasePart
			TweenService:Create(part, TweenInfo.new(sink), { CFrame = part.CFrame - UP * RIFT.SINK_DEPTH, Transparency = 1 }):Play()
		end
		task.delay(sink, function()
			group:Destroy()
		end)
	end)
end

------------------------------------------------------------------------
-- Blast
------------------------------------------------------------------------

type Jet = { Head: Attachment, Edge: Attachment, Flame: ParticleEmitter, Reach: Vector3, Height: number, Width: Vector3 }

-- A fire trail between a jet's head and edge attachments.
local function newTrail(origin: BasePart, head: Attachment, edge: Attachment)
	local trail = Instance.new("Trail")
	trail.Name = "FireTrail"
	trail.Attachment0 = head
	trail.Attachment1 = edge
	trail.FaceCamera = true
	trail.Lifetime = BLAST.TRAIL_LIFE
	trail.MinLength = BLAST.TRAIL_MIN_LENGTH
	trail.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, BLAST.TRAIL_START_COLOR),
		ColorSequenceKeypoint.new(BLAST.TRAIL_MID, LAVA.MOLTEN_COLOR),
		ColorSequenceKeypoint.new(1, BLAST.TRAIL_END_COLOR),
	})
	trail.WidthScale = NumberSequence.new(1, 0)
	trail.Transparency = BLAST.TRAIL_TRANSPARENCY
	trail.LightEmission = BLAST.TRAIL_LIGHT
	trail.Parent = origin
end

-- One jet, its trail and its licking flames, aimed out at `angle`.
local function newJet(origin: BasePart, radius: number, angle: number): Jet
	local lick = BLAST.LICK
	local radial = Vector3.new(math.cos(angle), 0, math.sin(angle))
	local head = Instance.new("Attachment")
	head.Name = "Firebrand"
	head.Parent = origin
	local edge = Instance.new("Attachment")
	edge.Parent = origin
	newTrail(origin, head, edge)
	local flame = newEmitter(head, LAVA.FIRE_TEXTURE, ColorSequence.new(LAVA.HOT_COLOR, LAVA.MOLTEN_COLOR), NumberSequence.new(radius * lick.SIZE, lick.END_SIZE), lick.SPEED, lick.LIFE, lick.LIGHT)
	flame.Rate = lick.RATE
	flame.Enabled = true
	flame:Emit(lick.BURST)
	return {
		Head = head,
		Edge = edge,
		Flame = flame,
		Reach = radial * radius * between(BLAST.REACH),
		Height = radius * between(BLAST.HEIGHT),
		Width = Vector3.new(-radial.Z, 0, radial.X) * radius * BLAST.TRAIL_WIDTH,
	}
end

-- The jets: each arcs out from the middle over TRAIL_FLIGHT on the juice
-- clock, its flames going out as it lands.
local function fireJets(origin: BasePart, radius: number, count: number)
	local jets: { Jet } = {}
	local phase = random:NextNumber(0, math.pi * 2)
	for index = 1, count do
		table.insert(jets, newJet(origin, radius, phase + index * math.pi * 2 / count))
	end
	local elapsed = 0
	local connection: RBXScriptConnection
	connection = RunService.Heartbeat:Connect(function(dt: number)
		if not origin.Parent then
			connection:Disconnect()
			return
		end
		elapsed += dt * JuiceDirector.TimeScale()
		local t = math.min(elapsed / BLAST.TRAIL_FLIGHT, 1)
		for _, jet in jets do
			-- Out along the ground, up and back down on a parabola.
			local point = jet.Reach * t + UP * (BLAST.LIFT + jet.Height * 4 * t * (1 - t))
			jet.Head.Position = point
			jet.Edge.Position = point + jet.Width
			if t >= 1 then
				jet.Flame.Enabled = false
			end
		end
		if t >= 1 then
			connection:Disconnect()
		end
	end)
end

-- Four curved beams round the burst, racing out from RING_START x radius to
-- the radius as they thin away.
local function pressureRing(origin: BasePart, radius: number)
	local nodes: { Attachment } = {}
	local ringTween = TweenInfo.new(BLAST.RING_TIME)
	for index = 1, 4 do
		local angle = (index - 1) * math.pi / 2
		local radial = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local node = Instance.new("Attachment")
		node.Position = radial * radius * BLAST.RING_START
		-- Curves bend along the attachments' axes: tangent to the ring.
		node.Axis = Vector3.new(-radial.Z, 0, radial.X)
		node.Parent = origin
		nodes[index] = node
		TweenService:Create(node, ringTween, { Position = radial * radius }):Play()
	end
	for index = 1, 4 do
		local beam = Instance.new("Beam")
		beam.Attachment0 = nodes[index]
		beam.Attachment1 = nodes[index % 4 + 1]
		beam.Color = ColorSequence.new(LAVA.HOT_COLOR, LAVA.MOLTEN_COLOR)
		beam.LightEmission = 1
		beam.FaceCamera = true
		beam.Transparency = NumberSequence.new(BLAST.RING_TRANSPARENCY)
		beam.Segments = BLAST.RING_SEGMENTS
		beam.CurveSize0 = radius * BLAST.RING_CURVE
		beam.CurveSize1 = radius * BLAST.RING_CURVE
		beam.Width0 = BLAST.RING_WIDTH
		beam.Width1 = BLAST.RING_WIDTH
		beam.Parent = origin
		local curve = radius * BLAST.RING_END_CURVE
		TweenService:Create(beam, ringTween, { CurveSize0 = curve, CurveSize1 = curve, Width0 = 0, Width1 = 0 }):Play()
	end
end

-- A lava explosion of `radius` studs on `ground`; `atEnd` (a lane's end)
-- uses the TIP_ counts.
function LavaEffects.Blast(ground: Vector3, radius: number, atEnd: boolean)
	local origin = newPart(WorldFilter.PropsFolder(), "LavaBlast", CFrame.new(ground + UP * BLAST.LIFT), Vector3.one * 0.15, LAVA.MOLTEN_COLOR, Enum.Material.Neon)
	origin.Transparency = 1
	fireJets(origin, radius, if atEnd then BLAST.TIP_TRAILS else BLAST.TRAILS)

	local flames = BLAST.FLAMES
	local flame = newEmitter(
		origin,
		LAVA.FIRE_TEXTURE,
		ColorSequence.new(LAVA.HOT_COLOR, flames.END_COLOR),
		NumberSequence.new(radius * flames.SIZE, radius * flames.END_SIZE),
		scaledRange(flames.SPEED, radius),
		flames.LIFE,
		flames.LIGHT
	)
	flame:Emit(if atEnd then flames.TIP_COUNT else flames.COUNT)
	local ashConfig = BLAST.ASH
	local ash = newEmitter(origin, LAVA.SMOKE_TEXTURE, ColorSequence.new(ashConfig.COLOR, LAVA.BASALT_COLOR), NumberSequence.new(radius * ashConfig.SIZE, radius * ashConfig.END_SIZE), ashConfig.SPEED, ashConfig.LIFE)
	ash:Emit(if atEnd then ashConfig.TIP_COUNT else ashConfig.COUNT)
	emitCinders(origin, if atEnd then BLAST.TIP_CINDERS else BLAST.CINDERS, radius * BLAST.CINDER_SPEED)
	pressureRing(origin, radius)

	task.delay(BLAST.LIFE, function()
		origin:Destroy()
	end)
end

return LavaEffects
