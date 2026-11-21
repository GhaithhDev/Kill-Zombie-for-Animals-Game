--[[
	LaserModel

	An animated laser drawn from a model template in Shared.Assets.Effects
	(Studio), on the client: Blast's BeamStyle "Laser" (the Molten Colossus's
	Core Blast, Effects.GoldenChestLaser). Each frame the copy is stretched
	from the muzzle to the target, its sparks flick, its bolts spiral down it,
	its waves flow, its texture scrolls, and everything thins as it fades.

	What a template holds (by name; the authored beam runs along the
	Emitter's -Z to its Tip):
	  Emitter          Part, the model's PrimaryPart, placed at the muzzle
	                   facing the target. Every Beam, ParticleEmitter, Light
	                   and BillboardGui under it is switched on.
	    Tip            Attachment at the far end, moved to the target.
	    FlashBlade     Beams (direct children) from a FlashBase to a FlashTip:
	                   sparks flicking out of the muzzle.
	    Filament       Beams (direct children) chained point to point: bolts
	                   spiralling down the beam.
	    (any)          Attachments with a Phase attribute (0-1): nodes that
	                   flow down the beam (the waves).
	    (any)          A Beam with PulseWidth, PulseAmount and PulseRate
	                   attributes throbs PulseWidth +- PulseAmount at PulseRate.
	    MuzzleBloom    BillboardGui, shown until the fade passes MUZZLE_FADE.
	  TexturePlane     Part stretched along the beam; its ImageLabels with
	                   Offset and Direction attributes scroll along it.

	Tunables: EnemyAttacksConfig.LASER_BEAM.
]]

--!strict

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local LASER = EnemyAttacksConfig.LASER_BEAM
local SPARKS = LASER.SPARKS
local BOLTS = LASER.BOLTS

type Spark = { Beam: Beam, Origin: Attachment, Tip: Attachment, Angle: number, Reach: number, Depth: number, Width: number }
type BoltPoint = { Node: Attachment, Along: number, Angle: number }
type Bolt = { Points: { BoltPoint }, Start: number, Phase: number }
-- Pulse: PulseWidth, PulseAmount and PulseRate, for a beam that throbs.
type Layer = { Beam: Beam, Width0: number, Width1: number, Pulse: { Width: number, Amount: number, Rate: number }? }
type Tile = { Label: ImageLabel, Transparency: number, Offset: number, Direction: number }

export type Laser = {
	Model: Model,
	-- Places the beam from `from` to `target`, `elapsed` seconds after it
	-- fired, faded by `fade` (0 to 1).
	Draw: (self: Laser, from: Vector3, target: Vector3, elapsed: number, fade: number) -> (),
	Destroy: (self: Laser) -> (),
}

local LaserModel = {}

local function effects(): Instance
	return ReplicatedStorage.Shared.Assets.Effects
end

-- Stops the game loading when `name` isn't a usable laser template.
function LaserModel.Check(name: any, where: string)
	local template = typeof(name) == "string" and effects():FindFirstChild(name)
	if not template or not template:IsA("Model") then
		error(`{where}: no laser template "{tostring(name)}" in Shared.Assets.Effects`)
	end
	local emitter = template:FindFirstChild("Emitter")
	local tip = emitter and emitter:FindFirstChild("Tip")
	if not emitter or not emitter:IsA("BasePart") or not tip or not tip:IsA("Attachment") or not template:FindFirstChild("TexturePlane") then
		error(`{where}: laser template "{name}" needs an Emitter part with a Tip attachment, and a TexturePlane`)
	end
	-- Its length is how far the Tip sits down the Emitter's -Z; everything
	-- authored along it is stretched by that.
	if tip.Position.Z >= 0 then
		error(`{where}: laser template "{name}"'s Tip must sit down the Emitter's -Z`)
	end
end

-- The FlashBlade sparks as authored.
local function findSparks(emitter: BasePart): { Spark }
	local sparks = {}
	for _, child in emitter:GetChildren() do
		if child:IsA("Beam") and child.Name == "FlashBlade" and child.Attachment0 and child.Attachment1 then
			local tip = (child.Attachment1 :: Attachment).Position
			table.insert(sparks, {
				Beam = child,
				Origin = child.Attachment0 :: Attachment,
				Tip = child.Attachment1 :: Attachment,
				Angle = math.atan2(tip.Y, tip.X),
				Reach = Vector2.new(tip.X, tip.Y).Magnitude,
				Depth = tip.Z,
				Width = child.Width0,
			})
		end
	end
	return sparks
end

-- The Filament chains, walked from each chain's first point.
local function findBolts(emitter: BasePart): { Bolt }
	local nextPoint: { [Attachment]: Attachment } = {}
	local incoming: { [Attachment]: boolean } = {}
	for _, child in emitter:GetChildren() do
		if child:IsA("Beam") and child.Name == "Filament" and child.Attachment0 and child.Attachment1 then
			nextPoint[child.Attachment0 :: Attachment] = child.Attachment1 :: Attachment
			incoming[child.Attachment1 :: Attachment] = true
		end
	end
	local bolts = {}
	for first in nextPoint do
		if incoming[first] then
			continue
		end
		local points = {}
		local current: Attachment? = first
		while current do
			local position = current.Position
			table.insert(points, { Node = current, Along = first.Position.Z - position.Z, Angle = math.atan2(position.Y, position.X) })
			current = nextPoint[current]
		end
		table.insert(bolts, { Points = points, Start = -first.Position.Z, Phase = #bolts * BOLTS.PHASE_STEP })
	end
	return bolts
end

-- Sparks relight in turn, each flicking out from the muzzle and shrinking
-- back as its life runs out.
local function animateSparks(sparks: { Spark }, time: number)
	for index, spark in sparks do
		local clock = time * (SPARKS.RATE + index % SPARKS.RATE_VARIANTS * SPARKS.RATE_STEP) + index * LASER.STAGGER
		local age = clock % 1
		local angle = spark.Angle + SPARKS.WANDER * math.noise(index * SPARKS.WANDER_SCALE, math.floor(clock) * SPARKS.WANDER_CHANGE)
		local direction = Vector3.new(math.cos(angle), math.sin(angle), 0)
		local remaining = 1 - age * age
		local length = (SPARKS.LENGTH + spark.Reach * SPARKS.LENGTH_SHARE) * remaining
		spark.Origin.Position = direction * spark.Reach * remaining + Vector3.new(0, 0, spark.Depth * remaining)
		spark.Tip.Position = spark.Origin.Position + direction * length
		spark.Beam.Width0 = spark.Width * math.min(age * SPARKS.FADE_IN, 1) * math.min(remaining * SPARKS.FADE_OUT, 1) * SPARKS.WIDTH_BOOST
	end
end

-- Bolts travel down the beam, swaying and re-bending as they go.
local function animateBolts(bolts: { Bolt }, time: number)
	for index, bolt in bolts do
		local distance = (bolt.Start + time * (BOLTS.SPEED + index % BOLTS.SPEED_VARIANTS * BOLTS.SPEED_STEP)) % BOLTS.LOOP
		local sway = BOLTS.SWAY * math.sin(time * BOLTS.SWAY_RATE + bolt.Phase)
		local flicker = math.floor(time * BOLTS.FLICKER + index * LASER.STAGGER)
		for pointIndex, point in bolt.Points do
			local bend = math.noise(index * BOLTS.NOISE_BOLT, pointIndex * BOLTS.NOISE_POINT, flicker * BOLTS.NOISE_FLICKER)
			local angle = point.Angle + sway + bend * BOLTS.BEND
			local radius = BOLTS.RADIUS + (distance + point.Along) * BOLTS.FLARE + bend * BOLTS.BEND_RADIUS
			point.Node.Position = Vector3.new(math.cos(angle) * radius, math.sin(angle) * radius, -distance - point.Along)
		end
	end
end

-- A copy of template `name` in `parent`, ready to draw.
function LaserModel.new(name: string, parent: Instance): Laser
	local model = (effects():FindFirstChild(name) :: Model):Clone()
	local emitter = model:FindFirstChild("Emitter") :: BasePart
	local plane = model:FindFirstChild("TexturePlane") :: BasePart
	local tip = emitter:FindFirstChild("Tip") :: Attachment
	local bloom = emitter:FindFirstChild("MuzzleBloom") :: BillboardGui?
	local authoredLength = -tip.Position.Z
	local planeTurn = emitter.CFrame:ToObjectSpace(plane.CFrame).Rotation

	local layers: { Layer } = {}
	-- Each wave node's authored position and its Phase.
	local nodes: { [Attachment]: { Base: Vector3, Phase: number } } = {}
	for _, item in emitter:GetDescendants() do
		if item:IsA("Beam") then
			item.Enabled = true
			local pulseWidth = item:GetAttribute("PulseWidth")
			local pulse = if typeof(pulseWidth) == "number"
				then { Width = pulseWidth, Amount = (item:GetAttribute("PulseAmount") :: number?) or 0, Rate = (item:GetAttribute("PulseRate") :: number?) or 0 }
				else nil
			table.insert(layers, { Beam = item, Width0 = item.Width0, Width1 = item.Width1, Pulse = pulse })
		elseif item:IsA("Attachment") and item:GetAttribute("Phase") ~= nil then
			nodes[item] = { Base = item.Position, Phase = item:GetAttribute("Phase") :: number }
		elseif item:IsA("ParticleEmitter") or item:IsA("Light") or item:IsA("BillboardGui") then
			(item :: any).Enabled = true
		end
	end
	local tiles: { Tile } = {}
	for _, item in plane:GetDescendants() do
		if item:IsA("ImageLabel") and item:GetAttribute("Offset") ~= nil then
			table.insert(tiles, {
				Label = item,
				Transparency = item.ImageTransparency,
				Offset = item:GetAttribute("Offset") :: number,
				Direction = (item:GetAttribute("Direction") :: number?) or 1,
			})
		end
	end
	local sparks = findSparks(emitter)
	local bolts = findBolts(emitter)
	model.Parent = parent

	local laser = { Model = model } :: Laser

	function laser.Draw(_self: Laser, from: Vector3, target: Vector3, elapsed: number, fade: number)
		local length = math.max((target - from).Magnitude, 0.01)
		local frame = CFrame.lookAt(from, target)
		emitter.CFrame = frame
		plane.Size = Vector3.new(length, plane.Size.Y, plane.Size.Z)
		plane.CFrame = frame * CFrame.new(0, 0, -length / 2) * planeTurn
		animateSparks(sparks, elapsed)
		animateBolts(bolts, elapsed)
		for node, wave in nodes do
			local flowed = (wave.Phase + elapsed * LASER.NODE_FLOW_RATE) % 1
			node.Position = wave.Base + Vector3.zAxis * authoredLength * (wave.Phase - flowed)
		end

		-- Everything authored along the template's length, squeezed or
		-- stretched to this beam's.
		local stretch = length / authoredLength
		local function fit(node: Attachment)
			local position = node.Position
			node.Position = Vector3.new(position.X, position.Y, math.clamp(position.Z, -authoredLength, 0) * stretch)
		end
		for node in nodes do
			fit(node)
		end
		for _, bolt in bolts do
			for _, point in bolt.Points do
				fit(point.Node)
			end
		end
		tip.Position = -Vector3.zAxis * length

		for _, layer in layers do
			local beam = layer.Beam
			local pulse = layer.Pulse
			local width = if beam.Name == "FlashBlade"
				then beam.Width0
				elseif pulse then pulse.Width + pulse.Amount * math.sin(elapsed * pulse.Rate)
				else layer.Width0
			beam.Width0 = width * (1 - fade)
			beam.Width1 = layer.Width1 * (1 - fade)
		end
		for _, tile in tiles do
			local label = tile.Label
			label.ImageTransparency = tile.Transparency + (1 - tile.Transparency) * fade
			label.Position = UDim2.fromScale(tile.Offset + tile.Direction * ((elapsed * LASER.TILE_SCROLL_RATE) % 1), 0)
		end
		if bloom then
			bloom.Enabled = fade < LASER.MUZZLE_FADE
		end
	end

	function laser.Destroy(_self: Laser)
		model:Destroy()
	end

	return laser
end

return LaserModel
