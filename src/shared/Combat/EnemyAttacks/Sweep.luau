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
	else
		error(`{where}: a Sweep's Layout must be "Lanes" or "Wall"`)
	end
	local telegraph = get(config, "TelegraphTime")
	if telegraph <= 0 or telegraph > config.Windup then
		error(`{where}: its TelegraphTime must be above 0 and fit in its Windup, or the first mover sets off unwarned`)
	end
	-- The attack sets each mover off (Draw), so it lasts until the last one
	-- has gone, and the pose settles; clients draw INTERPOLATION_DELAY behind.
	-- The movers outlive it on their own.
	local lastSetOff = if config.Layout == "Lanes" then (config.Lanes - 1) * config.LaneDelay else 0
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

-- The wave: the area's whole width, down its length, with a gap.
local function planWall(config: Config, bounds): { Mover }
	local halfX, halfZ = bounds.Size.X / 2, bounds.Size.Z / 2
	local sign = if math.random() < 0.5 then 1 else -1
	local from = toWorld(bounds, 0, -sign * (halfZ + config.HitDepth / 2))
	local way = bounds.CFrame:VectorToWorldSpace(Vector3.zAxis * sign) * FLAT
	local room = halfX - config.GapWidth / 2 - get(config, "GapEdgeMargin")
	return {
		{
			SX = from.X,
			SZ = from.Z,
			DX = way.X,
			DZ = way.Z,
			Length = bounds.Size.Z + config.HitDepth,
			At = 0,
			Width = bounds.Size.X,
			GapAt = (math.random() * 2 - 1) * math.max(room, 0),
			GapWidth = config.GapWidth,
		},
	}
end

function Sweep.Plan(enemy, config: Config, context)
	local target = nearestLocal(enemy, context)
	if not target then
		return nil
	end
	local movers = if config.Layout == "Lanes" then planLanes(config, context.Bounds, target) else planWall(config, context.Bounds)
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
		if clock >= endsAt then
			connection:Disconnect()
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
