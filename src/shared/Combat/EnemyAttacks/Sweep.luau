--[[
	Sweep

	Something big sweeping right across the area: the Sunken Captain's
	Pirate Ships and Tidal Wave. The boss raises a hand (its SummonAnimation)
	and at Windup the first mover sets off from the area's edge, travelling
	at Speed straight to the far edge. Movers are HitDepth deep along their
	way. Two layouts:

	  Lanes   Lanes movers (ships), each LaneWidth wide, crossing the area's
	          width (its local X) side by side, LaneGap studs apart, the band
	          centred on the nearest member standing in the area; each sets
	          off LaneDelay after the one before, from a random side. Get out
	          of the band, or into a lane whose ship has gone by.
	  Wall    one wall (a wave) as wide as the area, sweeping its length (its
	          local Z) from a random end, with a GapWidth gap at a random
	          spot across it. Get to the gap.
	  Walls   several walls, one per entry of Walls: { Axis, At, GapWidth? }.
	          Axis "Length" sweeps the area's length like Wall, "Width" its
	          width (a wall as long as the area); each sets off At seconds
	          after Windup, from a random side, its gap (GapWidth, else the
	          attack's) at least a gap's width from the last wall's on the
	          same axis. Walls one after another make you thread each gap in
	          turn; two at once (one each way) leave only where their gaps
	          cross.

	Every wall's gap is placed where each member standing in the area can
	reach it in time (its TelegraphTime plus the wall's travel to them,
	Common/AreaFrame.Reach), a later wall's within reach of the last gap on
	its axis too; when none can be, the attack isn't used.

	With a LingerTime, the ground a wall has passed keeps hurting
	(LingerDamage every LingerRehit seconds, no throw) for LingerTime after
	it arrives, except its gap's lane: no going back the way it came.

	TelegraphTime before each mover sets off, its lane lights up
	(Common/GroundStrip), filling until it goes; a wall instead lights its gap
	in GapColor, the way through. Each mover is MoverAsset copies (a wall is
	tiled with it, leaving the gap) from Shared.Assets.BossAttacks.
	<AssetFolder>, front (-Z) first, bobbing as it goes, throwing up spray.

	The movers outlive the attack: the boss walks on and fights while they
	finish crossing (their visuals run on their own, and their hazards are
	judged after the attack ends: EncounterContext's Lingering). Its hazards
	(Shared.Combat.Hazards) are a Box per mover (two for a wall, either side
	of its gap) travelling with it, each throwing a player once, forward along
	its way. Its look is in EnemyAttacksConfig.Kinds.Sweep.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local EncounterConfig = require(ReplicatedStorage.Shared.Configs.EncounterConfig)
local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local AreaFrame = require(script.Parent.Common.AreaFrame)
local AttackAnimations = require(script.Parent.Common.AttackAnimations)
local AttackAssets = require(script.Parent.Common.AttackAssets)
local Arms = require(script.Parent.Common.Arms)
local Debris = require(script.Parent.Common.Debris)
local ease = require(script.Parent.Common.Ease)
local Effects = require(script.Parent.Parent.Juice.Effects)
local Fields = require(script.Parent.Common.Fields)
local GroundStrip = require(script.Parent.Common.GroundStrip)
local Hazards = require(script.Parent.Parent.Hazards)
local HoldStill = require(script.Parent.Common.HoldStill)
local Impact = require(script.Parent.Common.Impact)
local JuiceDirector = require(script.Parent.Parent.Juice.JuiceDirector)
local WindupGlow = require(script.Parent.Common.WindupGlow)
local WorldFilter = require(script.Parent.Parent.WorldFilter)

local FLAT = Vector3.new(1, 0, 1)
local UP = Vector3.yAxis
local DELAY = EncounterConfig.INTERPOLATION_DELAY

local get = EnemyAttacksConfig.Get

type Config = { [string]: any }
-- One mover, flat: where it sets off (SX, SZ), its way (DX, DZ), how far it
-- goes (Length), when it sets off after LandsAt (At), how wide it is across
-- its way (Width) and, for a wall, its gap (GapAt studs across from its
-- middle, GapWidth wide).
type Mover = { SX: number, SZ: number, DX: number, DZ: number, Length: number, At: number, Width: number, GapAt: number?, GapWidth: number? }

local Sweep = {}

------------------------------------------------------------------------
-- Server
------------------------------------------------------------------------

local positive = Fields.Positive

function Sweep.Validate(config: Config, where: string)
	for _, field in { "Speed", "HitDepth" } do
		positive(config, field, where)
	end
	if config.Layout == "Lanes" then
		for _, field in { "Lanes", "LaneWidth" } do
			positive(config, field, where)
		end
		if typeof(config.LaneGap) ~= "number" or config.LaneGap < 0 or typeof(config.LaneDelay) ~= "number" or config.LaneDelay < 0 then
			error(`{where}: a Lanes Sweep needs a LaneGap and LaneDelay, at least 0`)
		end
	elseif config.Layout == "Wall" then
		positive(config, "GapWidth", where)
	elseif config.Layout == "Walls" then
		positive(config, "GapWidth", where)
		if typeof(config.Walls) ~= "table" or #config.Walls == 0 then
			error(`{where}: a Walls Sweep needs Walls, a list of \{ Axis, At \}`)
		end
		for index, wall in config.Walls do
			if wall.Axis ~= "Length" and wall.Axis ~= "Width" then
				error(`{where}: Walls[{index}].Axis must be "Length" or "Width"`)
			end
			if typeof(wall.At) ~= "number" or wall.At < 0 then
				error(`{where}: Walls[{index}].At must be a number, at least 0`)
			end
		end
	else
		error(`{where}: a Sweep's Layout must be "Lanes", "Wall" or "Walls"`)
	end
	if config.LingerTime ~= nil then
		for _, field in { "LingerTime", "LingerDamage", "LingerRehit" } do
			positive(config, field, where)
		end
	end
	local telegraph = get(config, "TelegraphTime")
	if telegraph <= 0 or telegraph > config.Windup then
		error(`{where}: its TelegraphTime must be above 0 and fit in its Windup, or the first mover sets off unwarned`)
	end
	-- The attack sets each mover off (Draw), so it lasts until the last one
	-- has gone, and the pose settles; clients draw INTERPOLATION_DELAY behind.
	-- The movers outlive it on their own.
	local lastSetOff = 0
	if config.Layout == "Lanes" then
		lastSetOff = (config.Lanes - 1) * config.LaneDelay
	elseif config.Layout == "Walls" then
		for _, wall in config.Walls do
			lastSetOff = math.max(lastSetOff, wall.At)
		end
	end
	local needed = math.max(get(config, "SettleTime"), lastSetOff) + DELAY
	if (config.Recovery or 0) < needed then
		error(`{where}: its Recovery must cover the last mover setting off or SettleTime, and the drawing delay ({needed}s)`)
	end
	AttackAnimations.Check(config, { "SummonAnimation" }, where)
	AttackAssets.Check(config.AssetFolder, get(config, "MoverAsset"), where)
	for _, name in get(config, "SprayAssets") do
		AttackAssets.Check(config.AssetFolder, name, where)
	end
end

-- The nearest member standing in the area, in the area's own frame.
local function nearestLocal(enemy, context): Vector3?
	local nearest, nearestDistance = nil, math.huge
	for _, target in context.Targets do
		local distance = ((target.Root.Position - enemy.Position) * FLAT).Magnitude
		if distance < nearestDistance then
			nearest, nearestDistance = target, distance
		end
	end
	return if nearest then context.Bounds.CFrame:PointToObjectSpace(nearest.Root.Position) else nil
end

local function toWorld(bounds, x: number, z: number): Vector3
	return bounds.CFrame:PointToWorldSpace(Vector3.new(x, -bounds.Size.Y / 2, z)) * FLAT
end

-- Ships: lanes across the area's width, the band on the member's line.
local function planLanes(config: Config, bounds, target: Vector3): { Mover }
	local halfX, halfZ = bounds.Size.X / 2, bounds.Size.Z / 2
	local pitch = config.LaneWidth + config.LaneGap
	local band = pitch * (config.Lanes - 1)
	local middle = math.clamp(target.Z, -halfZ + band / 2 + config.LaneWidth / 2, halfZ - band / 2 - config.LaneWidth / 2)
	local movers = {}
	for lane = 1, config.Lanes do
		local z = middle + (lane - (config.Lanes + 1) / 2) * pitch
		local sign = if math.random() < 0.5 then 1 else -1
		local from = toWorld(bounds, -sign * (halfX + config.HitDepth / 2), z)
		local way = bounds.CFrame:VectorToWorldSpace(Vector3.xAxis * sign) * FLAT
		table.insert(movers, {
			SX = from.X,
			SZ = from.Z,
			DX = way.X,
			DZ = way.Z,
			Length = bounds.Size.X + config.HitDepth,
			At = (lane - 1) * config.LaneDelay,
			Width = config.LaneWidth,
		})
	end
	-- Set off in a random order, so the nearest lane isn't always first.
	for index = #movers, 2, -1 do
		local other = math.random(index)
		movers[index].At, movers[other].At = movers[other].At, movers[index].At
	end
	return movers
end

-- Where a wall's gap may go, in the area's frame along the wall (its other
-- axis): within reach of every member standing in the area, from where they
-- stand, in the time they have between its strip lighting up and the wall
-- reaching them (TelegraphTime, then its travel to them), and after an
-- earlier wall on the same axis within reach of that one's gap. Returns the
-- range (low, high), or nil when nothing fits.
local function gapRange(config: Config, bounds, alongX: boolean, sign: number, start: number, room: number, gapWidth: number, previous: number?, context): (number?, number?)
	local telegraph = get(config, "TelegraphTime")
	-- A player reaching the gap's edge is through, so its half width counts.
	local low, high = -room, room
	for _, target in context.Targets do
		local at = bounds.CFrame:PointToObjectSpace(target.Root.Position)
		local across = if alongX then at.Z else at.X
		local along = if alongX then at.X else at.Z
		local travel = math.max((along - start) * sign, 0) / config.Speed
		local reach = AreaFrame.Reach(telegraph + travel) + gapWidth / 2
		low, high = math.max(low, across - reach), math.min(high, across + reach)
	end
	if previous then
		local reach = AreaFrame.Reach(telegraph) + gapWidth / 2
		low, high = math.max(low, previous - reach), math.min(high, previous + reach)
	end
	if low > high then
		return nil, nil
	end
	return low, high
end

-- One wall the area's whole span, sweeping along `axis` ("Length": its local
-- Z; "Width": its local X) from a random end, setting off `at` seconds after
-- Windup, with a gap `gapWidth` wide that every member can reach (gapRange)
-- and, where it can, at least a gap's width from `previous` (the last gap on
-- that axis, in the area's own frame). Returns the mover and where its gap
-- is, for the next wall; nil when no gap is in reach.
local function planWall(config: Config, bounds, axis: string, at: number, gapWidth: number, previous: number?, context): (Mover?, number?)
	local alongX = axis == "Width"
	local halfAcross = (if alongX then bounds.Size.Z else bounds.Size.X) / 2
	local halfAlong = (if alongX then bounds.Size.X else bounds.Size.Z) / 2
	local sign = if math.random() < 0.5 then 1 else -1
	local start = -sign * (halfAlong + config.HitDepth / 2)
	local room = math.max(halfAcross - gapWidth / 2 - get(config, "GapEdgeMargin"), 0)
	local low, high = gapRange(config, bounds, alongX, sign, start, room, gapWidth, previous, context)
	if not low or not high then
		return nil, nil
	end
	local gap = low + math.random() * (high - low)
	for _ = 2, get(config, "GapTries") do
		if not previous or math.abs(gap - previous) >= gapWidth then
			break
		end
		gap = low + math.random() * (high - low)
	end
	local from = if alongX then toWorld(bounds, start, 0) else toWorld(bounds, 0, start)
	local localWay = if alongX then Vector3.xAxis else Vector3.zAxis
	local way = bounds.CFrame:VectorToWorldSpace(localWay * sign) * FLAT
	-- GapAt runs along the mover's own `across`.
	local gapAxis = bounds.CFrame:VectorToWorldSpace(if alongX then Vector3.zAxis else Vector3.xAxis) * FLAT
	return {
		SX = from.X,
		SZ = from.Z,
		DX = way.X,
		DZ = way.Z,
		Length = halfAlong * 2 + config.HitDepth,
		At = at,
		Width = halfAcross * 2,
		GapAt = gap * gapAxis:Dot(way:Cross(UP)),
		GapWidth = gapWidth,
	}, gap
end

-- Every entry of Walls (or the one Wall), each gap in reach; nil when one
-- can't be.
local function planWalls(config: Config, walls, context): { Mover }?
	local movers = {}
	local lastGap = {}
	for _, wall in walls do
		local mover, gap = planWall(config, context.Bounds, wall.Axis, wall.At, wall.GapWidth or config.GapWidth, lastGap[wall.Axis], context)
		if not mover then
			return nil
		end
		lastGap[wall.Axis] = gap
		table.insert(movers, mover)
	end
	return movers
end

function Sweep.Plan(enemy, config: Config, context)
	local target = nearestLocal(enemy, context)
	if not target then
		return nil
	end
	local movers
	if config.Layout == "Lanes" then
		movers = planLanes(config, context.Bounds, target)
	else
		movers = planWalls(config, if config.Layout == "Walls" then config.Walls else { { Axis = "Length", At = 0 } }, context)
		if not movers then
			return nil
		end
	end
	return { X = enemy.Position.X, Z = enemy.Position.Z, DirX = enemy.Facing.X, DirZ = enemy.Facing.Z, Movers = movers }
end

-- Stands still through the summon.
function Sweep.Step(enemy, attack)
	local plan = attack.Plan
	HoldStill(enemy, plan, plan.DirX, plan.DirZ)
end

------------------------------------------------------------------------
-- Both
------------------------------------------------------------------------

local function setsOffAt(attack, mover: Mover): number
	return attack.LandsAt + mover.At
end

local function arrivesAt(attack, mover: Mover): number
	return setsOffAt(attack, mover) + mover.Length / attack.Config.Speed
end

-- Where the mover's middle is at time `t`, flat.
local function middleAt(attack, mover: Mover, t: number): Vector3
	local travelled = math.clamp((t - setsOffAt(attack, mover)) * attack.Config.Speed, 0, mover.Length)
	return Vector3.new(mover.SX, 0, mover.SZ) + Vector3.new(mover.DX, 0, mover.DZ) * travelled
end

-- The stretches across a mover it's solid on: { offset across, width }.
-- A wall leaves its gap; anything else is one piece.
local function pieces(mover: Mover): { { number } }
	if not mover.GapAt then
		return { { 0, mover.Width } }
	end
	local half = mover.Width / 2
	local gapFrom, gapTo = mover.GapAt - (mover.GapWidth :: number) / 2, mover.GapAt + (mover.GapWidth :: number) / 2
	local list = {}
	if gapFrom > -half then
		table.insert(list, { (-half + gapFrom) / 2, gapFrom + half })
	end
	if gapTo < half then
		table.insert(list, { (gapTo + half) / 2, half - gapTo })
	end
	return list
end

function Sweep.Hazards(attack)
	local config = attack.Config
	local hazards = {}
	for index, mover in attack.Plan.Movers do
		local way = Vector3.new(mover.DX, 0, mover.DZ)
		local across = way:Cross(UP)
		for _, piece in pieces(mover) do
			local offset, width = piece[1], piece[2]
			table.insert(hazards, {
				Shape = "Box",
				Center = function(t: number): Vector3
					return middleAt(attack, mover, t) + across * offset
				end,
				Direction = way,
				Length = config.HitDepth,
				Width = width,
				From = setsOffAt(attack, mover),
				To = arrivesAt(attack, mover),
				Damage = config.Damage,
				Group = `Mover{index}`,
				KnockGroup = `Mover{index}`,
				-- Thrown forward, the way it's going.
				KnockFrom = Hazards.Forward(way),
			})
		end
	end
	-- What a wall has passed keeps hurting (LingerTime): a box per piece
	-- growing behind it from where it set off.
	if config.LingerTime then
		for index, mover in attack.Plan.Movers do
			local start = Vector3.new(mover.SX, 0, mover.SZ)
			local way = Vector3.new(mover.DX, 0, mover.DZ)
			local across = way:Cross(UP)
			local function travelled(t: number): number
				return math.max((middleAt(attack, mover, t) - start).Magnitude, 0.01)
			end
			for _, piece in pieces(mover) do
				local offset, width = piece[1], piece[2]
				table.insert(hazards, {
					Shape = "Box",
					Center = function(t: number): Vector3
						return start + way * (travelled(t) / 2) + across * offset
					end,
					Direction = way,
					Length = travelled,
					Width = width,
					From = setsOffAt(attack, mover),
					To = arrivesAt(attack, mover) + config.LingerTime,
					Damage = config.LingerDamage,
					Rehit = config.LingerRehit,
					Knock = false,
					Group = `Linger{index}`,
				})
			end
		end
	end
	return hazards
end

------------------------------------------------------------------------
-- Client
------------------------------------------------------------------------

-- The clock the fight is drawn and judged on (EncounterContext's, which
-- hit-stop holds and slow motion slows), so a mover is drawn where its
-- hazard is; the server's time less the drawing delay before it has one.
local function clockOf(enemy): () -> number
	return function(): number
		return enemy.Context.RenderClock or (Workspace:GetServerTimeNow() - DELAY)
	end
end

-- The mover's parts, placed across its way: as many MoverAssets (at
-- MoverScale) as fit its width, rounded (a ship about a lane wide is one),
-- each stretched across to cover its share exactly, so what's drawn is the
-- hazard, the gap left out.
local function buildMover(config: Config, mover: Mover): { { Part: BasePart, Offset: number } }
	local template = AttackAssets.Find(config.AssetFolder, get(config, "MoverAsset")) :: BasePart
	local scale = get(config, "MoverScale")
	local span = template.Size.X * scale
	local built = {}
	for _, piece in pieces(mover) do
		local offset, width = piece[1], piece[2]
		local count = math.max(1, math.floor(width / span + 0.5))
		for i = 1, count do
			local part = AttackAssets.Clone(config.AssetFolder, get(config, "MoverAsset"))
			part.Size = Vector3.new(width / count, part.Size.Y * scale, part.Size.Z * scale)
			part.Parent = WorldFilter.PropsFolder()
			local at = offset - width / 2 + (i - 0.5) * (width / count)
			table.insert(built, { Part = part, Offset = at })
		end
	end
	return built
end

-- With a LingerTime, the ground the mover passes, shown in LingerColor
-- filling behind it: one strip per piece, its gap left out.
local function lingerStrips(enemy, config: Config, mover: Mover)
	local strips = {}
	if not config.LingerTime then
		return strips
	end
	local way = Vector3.new(mover.DX, 0, mover.DZ)
	local across = way:Cross(UP)
	local look = {
		TelegraphColor = get(config, "LingerColor"),
		TelegraphTransparency = 1,
		TelegraphFillTransparency = get(config, "LingerTransparency"),
	}
	for _, piece in pieces(mover) do
		local start = Vector3.new(mover.SX, 0, mover.SZ) + across * piece[1]
		local ground = Vector3.new(start.X, enemy:GroundAt(mover.SX + way.X * mover.Length / 2, mover.SZ + way.Z * mover.Length / 2), start.Z)
		table.insert(strips, GroundStrip.new(look, ground, way, mover.Length, piece[2]))
	end
	return strips
end

-- A mover crossing the area on its own, after the attack is gone too: it
-- rises out of the water at its edge, bobs across throwing spray, and sinks
-- at the far edge. Its lane's strip goes once it has passed.
local function run(enemy, attack, mover: Mover, strip)
	local config = attack.Config
	local way = Vector3.new(mover.DX, 0, mover.DZ)
	local across = way:Cross(UP)
	local built = buildMover(config, mover)
	local renderClock = clockOf(enemy)
	local startAt, endsAt = setsOffAt(attack, mover), arrivesAt(attack, mover)
	local linger = lingerStrips(enemy, config, mover)
	local lift = get(config, "MoverLift")
	local rise = get(config, "RiseTime")
	local bob, roll = get(config, "BobHeight"), math.rad(get(config, "RollDegrees"))
	local sprayEvery, sprayAt = get(config, "SprayInterval"), 0
	-- The sea while it crosses (SetOffSound may be a long track): faded out as
	-- it sinks, so it's gone with the mover.
	local cue: Sound? = nil
	-- Its start is outside the area; the ground is read halfway across, inside it.
	local halfway = Vector3.new(mover.SX, 0, mover.SZ) + way * (mover.Length / 2)
	local groundY = enemy:GroundAt(halfway.X, halfway.Z)
	local connection
	connection = RunService.Heartbeat:Connect(function()
		local clock = renderClock()
		for _, strip in linger do
			strip:SetProgress((clock - startAt) * attack.Config.Speed / mover.Length)
		end
		if clock >= endsAt then
			connection:Disconnect()
			task.delay(config.LingerTime or 0, function()
				for _, strip in linger do
					strip:Destroy()
				end
			end)
			JuiceDirector.StopSound(cue, EnemyAttacksConfig.SOUND_FADE)
			if strip then
				strip:Destroy()
			end
			for _, entry in built do
				local part = entry.Part
				TweenService:Create(part, TweenInfo.new(rise, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
					CFrame = part.CFrame - UP * part.Size.Y,
					Transparency = 1,
				}):Play()
				task.delay(rise, function()
					part:Destroy()
				end)
			end
			return
		end
		if strip and clock >= startAt then
			strip:SetProgress(1)
		end
		local alpha = math.clamp((clock - startAt) / rise, 0, 1)
		local up = ease(alpha, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		local middle = middleAt(attack, mover, clock) + UP * groundY
		local sway = math.sin(clock * get(config, "BobSpeed"))
		for _, entry in built do
			local part = entry.Part
			local height = part.Size.Y
			local at = middle + across * entry.Offset + UP * (height / 2 - height * (1 - up) + lift + bob * sway)
			part.CFrame = CFrame.lookAt(at, at + way) * CFrame.Angles(0, 0, roll * sway)
		end
		if clock >= startAt and clock - sprayAt >= sprayEvery then
			sprayAt = clock
			local entry = built[math.random(#built)]
			local front = entry.Part.Position + way * (config.HitDepth / 2)
			Effects.Burst(Vector3.new(front.X, groundY + 1, front.Z), get(config, "SprayColor"), get(config, "SprayParticles"))
		end
	end)
	-- Setting off: a splash and the sound for a local player near its path.
	task.delay(math.max(0, startAt - renderClock()), function()
		if renderClock() - startAt > EnemyAttacksConfig.LATE_EFFECT_WINDOW then
			return
		end
		local splash = Vector3.new(mover.SX, groundY, mover.SZ)
		Debris.Throw({
			Folder = config.AssetFolder,
			Names = get(config, "SprayAssets"),
			Speed = get(config, "SpraySpeed"),
			Spread = get(config, "SpraySpread"),
			Life = get(config, "SprayLife"),
		}, splash, mover.Width / 4, get(config, "SetOffSpray"))
		local distance = Impact.DistanceTo(splash)
		local range = get(config, "ImpactRange")
		if distance < range and connection.Connected then
			cue = JuiceDirector.PlaySound(get(config, "SetOffSound"), 0.08)
			JuiceDirector.Shake(get(config, "SetOffShake") * (1 - distance / range))
		end
	end)
end

-- What lights up before a mover sets off: its lane, or a wall's gap (the
-- way through, in GapColor).
local function newStrip(enemy, attack, mover: Mover)
	local config = attack.Config
	local way = Vector3.new(mover.DX, 0, mover.DZ)
	local across = way:Cross(UP)
	local start = Vector3.new(mover.SX, 0, mover.SZ)
	local width = mover.Width
	local look = config
	if mover.GapAt then
		start += across * mover.GapAt
		width = mover.GapWidth :: number
		look = {
			TelegraphColor = get(config, "GapColor"),
			TelegraphTransparency = get(config, "TelegraphTransparency"),
			TelegraphFillTransparency = get(config, "TelegraphFillTransparency"),
		}
	end
	local ground = Vector3.new(start.X, enemy:GroundAt(start.X, start.Z), start.Z)
	return GroundStrip.new(look, ground, way, mover.Length, width)
end

function Sweep.Draw(enemy, attack, clock: number, now: number): (CFrame?, boolean)
	local config, state = attack.Config, attack.State
	if not state.Strips then
		state.Strips, state.Running = {}, {}
	end
	local window = get(config, "TelegraphTime")
	for index, mover in attack.Plan.Movers do
		local setOff = setsOffAt(attack, mover)
		local strip = state.Strips[index]
		if not strip and not state.Running[index] and now >= setOff - window then
			strip = newStrip(enemy, attack, mover)
			state.Strips[index] = strip
		end
		if strip and not state.Running[index] then
			strip:SetProgress((now - (setOff - window)) / window)
		end
		-- Hands its strip to the mover, which runs on its own from here.
		if not state.Running[index] and clock >= setOff - get(config, "RiseTime") then
			state.Running[index] = true
			run(enemy, attack, mover, strip)
			state.Strips[index] = nil
		end
	end

	local glowing = WindupGlow.Update(enemy, attack, clock)
	if clock < attack.StartAt then
		return nil, false
	end
	-- Not before every mover is out: they're handed off from here, and an
	-- ended attack isn't drawn.
	local handedOff = 0
	for _ in state.Running do
		handedOff += 1
	end
	local finished = clock >= attack.LandsAt + get(config, "SettleTime") and handedOff == #attack.Plan.Movers
	if state.Animated == nil then
		state.Animated = AttackAnimations.Available(enemy, config.SummonAnimation)
	end
	if state.Animated then
		AttackAnimations.Play(enemy, state, config.SummonAnimation, clock - attack.StartAt)
		return nil, finished and not glowing
	end
	-- The code pose: the right arm raised to call them.
	local raise = ease((clock - attack.StartAt) / get(config, "RaiseTime"), Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	local settle = ease((clock - attack.LandsAt) / get(config, "SettleTime"), Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	if finished then
		Arms.Lower(state.Arms)
		return nil, not glowing
	end
	state.Arms = Arms.Pose(enemy.Model, state.Arms, get(config, "RaisedForward") * raise * (1 - settle), 0, 1, get(config, "ArmRig"))
	return nil, false
end

-- Strips not yet handed to a mover go; movers already out finish crossing.
function Sweep.Stop(enemy, attack)
	local state = attack.State
	for index, strip in state.Strips or {} do
		strip:Destroy()
		state.Strips[index] = nil
	end
	AttackAnimations.StopAll(enemy, state)
	Arms.Lower(state.Arms)
	WindupGlow.Stop(enemy)
end

return Sweep
