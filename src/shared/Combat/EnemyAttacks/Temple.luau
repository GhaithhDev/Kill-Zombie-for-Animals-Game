--[[
	Temple

	The Fossil Warden's phase 2, Crumbling Temple (EnemiesConfig Phases):
	when its health first drops below its share it slams the ground, and a
	ring of PillarCount stone pillars bursts up round the area, EdgeInset
	studs in from its edge, one after another. Through it (Windup and
	Recovery) the boss can't be hurt and doesn't fight (Invulnerable), and
	every party member standing in the area watches the ring rise from above
	(Common/PhaseShot, which also holds them still and their weapon's fire).

	Then it's Persistent: until the boss dies, every ToppleInterval seconds
	one standing pillar topples inward. A red strip (Common/GroundStrip)
	lights its lane WarnTime before it lands while the pillar shudders; it
	tips over in its last FallTime and crashes down, hitting everyone on its
	lane (as wide as the pillar, PillarRadius x 2, and PillarHeight long) and
	throwing them sideways out of
	it. Every AimEvery-th falls at a player within reach of a pillar (no more
	than MaxAimAngle off straight inward); the rest fall inward, up to
	InwardJitter degrees off. A fallen pillar lies as a wall for LieTime,
	crumbles, and after RebuildDelay a new one rises in its place, so the
	ring never runs out.

	Pillars are solid to players once clear of them (Common/SolidWhenClear),
	and enemies walk round the standing ones (Obstacles). The server picks
	each topple (Step), and tells the party (EnemyAttackUpdate). Its hazards
	(Shared.Combat.Hazards) are a box per topple, each its own Group and
	KnockGroup. With a SummonAnimation set on the attack
	(Common/AttackAnimations, built so the slam lands at Windup) it plays that
	instead of its code pose (Common/Stance.Slam). Its look is in
	EnemyAttacksConfig.Kinds.Temple; the pillar and its debris come from
	Shared.Assets.BossAttacks.<AssetFolder>.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)
local EncounterConfig = require(ReplicatedStorage.Shared.Configs.EncounterConfig)
local EnemiesConfig = require(ReplicatedStorage.Shared.Configs.EnemiesConfig)
local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local Arms = require(script.Parent.Common.Arms)
local AttackAnimations = require(script.Parent.Common.AttackAnimations)
local AttackAssets = require(script.Parent.Common.AttackAssets)
local Debris = require(script.Parent.Common.Debris)
local ease = require(script.Parent.Common.Ease)
local Effects = require(script.Parent.Parent.Juice.Effects)
local Fields = require(script.Parent.Common.Fields)
local GroundStrip = require(script.Parent.Common.GroundStrip)
local Hazards = require(script.Parent.Parent.Hazards)
local HoldStill = require(script.Parent.Common.HoldStill)
local Impact = require(script.Parent.Common.Impact)
local JuiceDirector = require(script.Parent.Parent.Juice.JuiceDirector)
local PhaseShot = require(script.Parent.Common.PhaseShot)
local SolidWhenClear = require(script.Parent.Common.SolidWhenClear)
local Stance = require(script.Parent.Common.Stance)
local WindupGlow = require(script.Parent.Common.WindupGlow)
local WorldFilter = require(script.Parent.Parent.WorldFilter)

local FLAT = Vector3.new(1, 0, 1)
local UP = Vector3.yAxis

local get = EnemyAttacksConfig.Get

type Config = { [string]: any }
type Topple = { Slot: number, DirX: number, DirZ: number, FallAt: number }

local Temple = {}
Temple.Persistent = true

------------------------------------------------------------------------
-- Timing (both sides)
------------------------------------------------------------------------

-- When slot `slot`'s first pillar starts rising: one after another round
-- the ring over RiseStagger, from the slam.
local function firstRiseAt(attack, slot: number): number
	local count = #attack.Plan.Slots // 2
	return attack.LandsAt + get(attack.Config, "RiseStagger") * (slot - 1) / count
end

-- After a topple landing at `fallAt`: when the fallen pillar starts to
-- crumble, and when the slot's new pillar starts rising.
local function afterFall(config: Config, fallAt: number): (number, number)
	local crumbleAt = fallAt + config.LieTime
	return crumbleAt, crumbleAt + get(config, "CrumbleTime") + config.RebuildDelay
end

-- When the slot stands again after a topple landing at `fallAt`.
local function standsAgainAt(config: Config, fallAt: number): number
	local _, riseAt = afterFall(config, fallAt)
	return riseAt + get(config, "RiseTime")
end

local function slotAt(plan, slot: number): Vector3
	return Vector3.new(plan.Slots[slot * 2 - 1], 0, plan.Slots[slot * 2])
end

-- Straight inward from a slot, toward the middle of the area.
local function inward(plan, slot: number): Vector3
	local toward = Vector3.new(plan.CenterX, 0, plan.CenterZ) - slotAt(plan, slot)
	return if toward.Magnitude > 0.01 then toward.Unit else Vector3.zAxis
end

------------------------------------------------------------------------
-- Server
------------------------------------------------------------------------

local positive = Fields.Positive

function Temple.Validate(config: Config, where: string)
	for _, field in { "PillarHeight", "PillarRadius", "ToppleInterval", "WarnTime", "FallTime", "LieTime", "AimEvery" } do
		positive(config, field, where)
	end
	for _, field in { "EdgeInset", "RebuildDelay", "MaxAimAngle", "InwardJitter" } do
		if typeof(config[field]) ~= "number" or config[field] < 0 then
			error(`{where}: a Temple attack needs a {field}, at least 0`)
		end
	end
	if typeof(config.PillarCount) ~= "number" or config.PillarCount < 3 or config.PillarCount % 1 ~= 0 then
		error(`{where}: its PillarCount must be a whole number, at least 3`)
	end
	if config.EdgeInset < config.PillarRadius then
		error(`{where}: its EdgeInset must be at least its PillarRadius, or the ring pokes out of the area`)
	end
	if not config.Invulnerable then
		error(`{where}: a Temple attack must be Invulnerable, so the boss can't be hurt through its cutscene`)
	end
	if config.FallTime >= config.WarnTime then
		error(`{where}: its FallTime must be shorter than its WarnTime, so the lane lights before the pillar tips`)
	end
	-- A landed topple's record must outlast the window late hit reports are
	-- taken in, or they'd find no hazard.
	local reportWindow = CombatConfig.HAZARDS.INSTANT + EncounterConfig.INTERPOLATION_DELAY + CombatConfig.HAZARDS.LATE
	if get(config, "ToppleKeep") <= reportWindow then
		error(`{where}: its ToppleKeep must be above the late-report window ({reportWindow}s)`)
	end
	local show = get(config, "RiseStagger") + get(config, "RiseTime") + get(config, "CameraEaseTime") + EncounterConfig.INTERPOLATION_DELAY
	if (config.Recovery or 0) < show then
		error(`{where}: its Recovery must cover RiseStagger, RiseTime, CameraEaseTime and the drawing delay ({show}s)`)
	end
	if get(config, "CameraEaseTime") * 2 > config.Windup + (config.Recovery or 0) then
		error(`{where}: its CameraEaseTime, there and back, must fit in its Windup and Recovery`)
	end
	AttackAnimations.Check(config, { "SummonAnimation" }, where)
	AttackAssets.Check(config.AssetFolder, get(config, "PillarAsset"), where)
	for _, name in get(config, "DebrisAssets") do
		AttackAssets.Check(config.AssetFolder, name, where)
	end
end

-- The ring's slots: PillarCount spots spaced evenly round the area's
-- outline, EdgeInset in from its edge, as { x, z, x, z... }.
local function ringSlots(config: Config, bounds): { number }
	local halfX = math.max(1, bounds.Size.X / 2 - config.EdgeInset)
	local halfZ = math.max(1, bounds.Size.Z / 2 - config.EdgeInset)
	local corners = {
		Vector3.new(-halfX, 0, -halfZ),
		Vector3.new(halfX, 0, -halfZ),
		Vector3.new(halfX, 0, halfZ),
		Vector3.new(-halfX, 0, halfZ),
	}
	local perimeter = 4 * (halfX + halfZ)
	local spacing = perimeter / config.PillarCount
	local slots = {}
	for index = 0, config.PillarCount - 1 do
		-- Half a gap in from the first corner, so no pillar sits on a corner.
		local along = (index + 0.5) * spacing
		for side = 1, 4 do
			local from, to = corners[side], corners[side % 4 + 1]
			local length = (to - from).Magnitude
			if along <= length or side == 4 then
				local spot = bounds.CFrame:PointToWorldSpace(from + (to - from).Unit * math.min(along, length))
				table.insert(slots, spot.X)
				table.insert(slots, spot.Z)
				break
			end
			along -= length
		end
	end
	return slots
end

-- A phase's attack: it always goes, facing the middle of the area.
function Temple.Plan(enemy, config: Config, context)
	local bounds = context.Bounds
	local middle = bounds.CFrame.Position * FLAT
	local facing = middle - enemy.Position * FLAT
	facing = if facing.Magnitude > 0.01 then facing.Unit else enemy.Facing
	return {
		X = enemy.Position.X,
		Z = enemy.Position.Z,
		DirX = facing.X,
		DirZ = facing.Z,
		CenterX = middle.X,
		CenterZ = middle.Z,
		Slots = ringSlots(config, bounds),
	}
end

-- The slots standing at `now` (risen and not already picked to fall).
local function standingSlots(attack, now: number): { number }
	local standing = {}
	for slot = 1, #attack.Plan.Slots // 2 do
		local back = attack.SlotBack[slot]
		if now >= (back or (firstRiseAt(attack, slot) + get(attack.Config, "RiseTime"))) then
			table.insert(standing, slot)
		end
	end
	return standing
end

-- An aimed topple: the standing pillar nearest a random player that can
-- reach them without falling too far off inward. Nil when none can.
local function aimedTopple(config: Config, plan, standing: { number }, context): (number?, Vector3?)
	local targets = context.Targets
	if #targets == 0 then
		return nil, nil
	end
	local target = targets[math.random(#targets)].Root.Position * FLAT
	local reach = config.PillarHeight + config.PillarRadius
	local limit = math.cos(math.rad(config.MaxAimAngle))
	local best, bestDistance, bestDirection = nil, math.huge, nil
	for _, slot in standing do
		local toward = target - slotAt(plan, slot)
		local distance = toward.Magnitude
		if distance > 0.01 and distance <= reach and distance < bestDistance and toward.Unit:Dot(inward(plan, slot)) >= limit then
			best, bestDistance, bestDirection = slot, distance, toward.Unit
		end
	end
	return best, bestDirection
end

-- Where the next topple falls: every AimEvery-th at a player, else a random
-- standing pillar falling inward, a little off at random.
local function chooseTopple(config: Config, attack, standing: { number }, context): (number, Vector3)
	local plan = attack.Plan
	if attack.ToppleCount % config.AimEvery == 0 then
		local slot, direction = aimedTopple(config, plan, standing, context)
		if slot and direction then
			return slot, direction
		end
	end
	local slot = standing[math.random(#standing)]
	local jitter = math.rad((math.random() * 2 - 1) * config.InwardJitter)
	return slot, CFrame.Angles(0, jitter, 0):VectorToWorldSpace(inward(plan, slot))
end

-- Through the cutscene it stands still facing the middle. Then, running on
-- after the attack, it topples a pillar every ToppleInterval, telling the
-- party: { N, Slot, DirX, DirZ, FallAt }.
function Temple.Step(enemy, attack, now: number, context)
	local plan, config = attack.Plan, attack.Config
	if now < attack.EndsAt then
		HoldStill(enemy, plan, plan.DirX, plan.DirZ)
		return nil
	end
	attack.Topples = attack.Topples or {}
	attack.SlotBack = attack.SlotBack or {}
	attack.NextToppleAt = attack.NextToppleAt or attack.EndsAt
	attack.ToppleCount = attack.ToppleCount or 0
	if now < attack.NextToppleAt then
		return nil
	end
	-- Never behind `now`: a paused fight doesn't make up its missed topples at once.
	attack.NextToppleAt = math.max(attack.NextToppleAt + config.ToppleInterval, now)
	for n, topple in attack.Topples do
		if topple.FallAt < now - get(config, "ToppleKeep") then
			attack.Topples[n] = nil
		end
	end
	local standing = standingSlots(attack, now)
	if #standing == 0 then
		return nil
	end
	attack.ToppleCount += 1
	local slot, direction = chooseTopple(config, attack, standing, context)
	local fallAt = now + get(config, "ToppleLead") + config.WarnTime
	local update = { N = attack.ToppleCount, Slot = slot, DirX = direction.X, DirZ = direction.Z, FallAt = fallAt }
	attack.SlotBack[slot] = standsAgainAt(config, fallAt)
	attack.SlotTopple = attack.SlotTopple or {}
	attack.SlotTopple[slot] = update
	attack.Topples[attack.ToppleCount] = { Slot = slot, DirX = direction.X, DirZ = direction.Z, FallAt = fallAt }
	return update
end

-- For a viewer arriving now: the last topple of every slot that isn't
-- standing again yet, so its pillar is down (or gone) for them too.
function Temple.Recap(attack, now: number): { any }
	local recap = {}
	for slot, update in attack.SlotTopple or {} do
		if (attack.SlotBack[slot] or 0) > now then
			table.insert(recap, update)
		end
	end
	return recap
end

-- The pillars, for enemies to walk around.
function Temple.Obstacles(attack): { { Center: Vector3, Radius: number } }
	local plan = attack.Plan
	local radius = attack.Config.PillarRadius
	local obstacles = {}
	for slot = 1, #plan.Slots // 2 do
		table.insert(obstacles, { Center = slotAt(plan, slot), Radius = radius })
	end
	return obstacles
end

------------------------------------------------------------------------
-- Both
------------------------------------------------------------------------

-- One box per topple whose lane is known, along it from the pillar's foot,
-- dangerous the moment it crashes down.
function Temple.Hazards(attack)
	local config, plan = attack.Config, attack.Plan
	local topples: { [number]: Topple } = attack.Topples or (attack.State and attack.State.Topples) or {}
	local radius = config.PillarRadius
	local hazards = {}
	for n, topple in topples do
		local foot = slotAt(plan, topple.Slot)
		local direction = Vector3.new(topple.DirX, 0, topple.DirZ)
		hazards[n] = {
			Shape = "Box",
			Center = foot + direction * (radius + config.PillarHeight / 2),
			Direction = direction,
			Length = config.PillarHeight,
			Width = config.PillarRadius * 2,
			From = topple.FallAt,
			To = topple.FallAt + CombatConfig.HAZARDS.INSTANT,
			Damage = config.Damage,
			Group = `Fall{n}`,
			KnockGroup = `Fall{n}`,
			KnockFrom = Hazards.Sideways(foot, direction),
		}
	end
	return hazards
end

------------------------------------------------------------------------
-- Client
------------------------------------------------------------------------

function Temple.Update(_enemy, attack, update)
	if typeof(update) ~= "table" then
		return
	end
	for _, field in { "N", "Slot", "DirX", "DirZ", "FallAt" } do
		if typeof(update[field]) ~= "number" then
			return
		end
	end
	if update.Slot % 1 ~= 0 or update.Slot < 1 or update.Slot > #attack.Plan.Slots // 2 then
		return
	end
	local state = attack.State
	state.Topples = state.Topples or {}
	state.Topples[update.N] = { Slot = update.Slot, DirX = update.DirX, DirZ = update.DirZ, FallAt = update.FallAt }
	-- A slot doesn't stand again before its rebuild, even for a viewer who
	-- never saw it fall.
	local _, rebuildAt = afterFall(attack.Config, update.FallAt)
	state.SlotRiseFrom = state.SlotRiseFrom or {}
	state.SlotRiseFrom[update.Slot] = math.max(state.SlotRiseFrom[update.Slot] or -math.huge, rebuildAt)
end

local function attackEnd(attack): number
	return EnemiesConfig.AttackEnd(attack.Config, attack.LandsAt, attack.Plan)
end

local function groundAt(enemy, point: Vector3): Vector3
	return Vector3.new(point.X, enemy:GroundAt(point.X, point.Z), point.Z)
end

-- A new pillar for a slot, PillarHeight tall, turned at random, and where it
-- stands once risen.
local function newPillar(enemy, attack, slot: number): (BasePart, CFrame, Vector3)
	local config = attack.Config
	local part = AttackAssets.Clone(config.AssetFolder, get(config, "PillarAsset"))
	-- PillarRadius x 2 across and PillarHeight tall: what it's drawn as is
	-- what its lane, its hinge and enemies' clearance all use.
	part.Size = Vector3.new(config.PillarRadius * 2, config.PillarHeight, config.PillarRadius * 2)
	local ground = groundAt(enemy, slotAt(attack.Plan, slot))
	local final = CFrame.new(ground + UP * (part.Size.Y / 2 - get(config, "PillarSink")))
		* CFrame.Angles(0, math.random() * math.pi * 2, 0)
	return part, final, ground
end

-- Dust, rocks and a shake where a pillar does something loud.
-- Returns the playing sound, for one that loops while something moves (the
-- rise) and must be stopped when it's done.
local function rumble(config: Config, state, ground: Vector3, debris: number, shakeField: string, soundField: string): Sound?
	Debris.Throw(state.DebrisSettings, ground, config.PillarRadius, debris)
	Effects.Burst(ground + UP, get(config, "DustColor"), get(config, "DustParticles"))
	local distance = Impact.DistanceTo(ground)
	local range = get(config, "ImpactRange")
	if distance < range then
		JuiceDirector.Shake(get(config, shakeField) * (1 - distance / range))
		return JuiceDirector.PlaySound(get(config, soundField), 0.08)
	end
	return nil
end

-- A pillar's grinding sound (RiseSound, TipSound: they loop) faded out.
local function quiet(entry, field: string)
	JuiceDirector.StopSound(entry[field], EnemyAttacksConfig.SOUND_FADE)
	entry[field] = nil
end

-- Every slot's pillar: rising from the ground once its time comes (the ring
-- after the slam, a rebuilt one after its crumble), shuddering up over
-- RiseTime, then solid.
local function risePillars(enemy, attack, clock: number)
	local config, state = attack.Config, attack.State
	for slot = 1, #attack.Plan.Slots // 2 do
		local entry = state.Slots[slot]
		if not entry then
			local rebuilt = state.SlotRiseFrom and state.SlotRiseFrom[slot] or -math.huge
			entry = { RiseFrom = math.max(firstRiseAt(attack, slot), rebuilt) }
			state.Slots[slot] = entry
		end
		if entry.Risen or clock < entry.RiseFrom then
			continue
		end
		local alpha = (clock - entry.RiseFrom) / get(config, "RiseTime")
		if not entry.Part then
			entry.Part, entry.Final, entry.Ground = newPillar(enemy, attack, slot)
			entry.Part.CFrame = entry.Final - UP * entry.Part.Size.Y
			entry.Part.Parent = WorldFilter.PropsFolder()
			-- A late viewer's ring just stands there, without the noise.
			if alpha < 1 then
				entry.RiseSound = rumble(config, state, entry.Ground, get(config, "RiseDebris"), "RiseShake", "RiseSound")
			end
		end
		if alpha >= 1 then
			entry.Risen = true
			quiet(entry, "RiseSound")
			entry.Part.CFrame = entry.Final
			SolidWhenClear.Turn(entry.Part)
			continue
		end
		local eased = ease(alpha, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		local judder = get(config, "RiseJudder") * (1 - eased)
		entry.Part.CFrame = (entry.Final - UP * entry.Part.Size.Y * (1 - eased))
			* CFrame.new((math.random() - 0.5) * judder, 0, (math.random() - 0.5) * judder)
	end
end

-- A fallen pillar crumbling into the ground and going.
local function crumble(config: Config, state, part: BasePart, ground: Vector3)
	SolidWhenClear.Release(part)
	rumble(config, state, ground, get(config, "CrumbleDebris"), "LandShake", "CrumbleSound")
	local crumbleTime = get(config, "CrumbleTime")
	TweenService:Create(part, TweenInfo.new(crumbleTime, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		CFrame = part.CFrame - UP * part.Size.X,
		Transparency = 1,
	}):Play()
	task.delay(crumbleTime, function()
		part:Destroy()
	end)
end

-- The pillar tipped `angle` radians over toward `direction`, about the
-- bottom edge of its foot on that side (turning about UP x direction by a
-- positive angle swings its top toward `direction`).
local function tipped(standing: CFrame, part: BasePart, ground: Vector3, direction: Vector3, angle: number): CFrame
	local hinge = ground + direction * (part.Size.X / 2)
	local turn = CFrame.fromAxisAngle(UP:Cross(direction).Unit, angle)
	return CFrame.new(hinge) * turn * CFrame.new(-hinge) * standing
end

local function removeStrip(entry)
	if entry.Strip then
		entry.Strip:Destroy()
		entry.Strip = nil
	end
end

-- One topple: the lane lights WarnTime before it lands (server time) while
-- the pillar shudders, it tips over its last FallTime and crashes (render
-- clock), lies LieTime, then crumbles and its slot rebuilds.
local function toppleOne(enemy, attack, n: number, topple: Topple, clock: number, now: number)
	local config, plan, state = attack.Config, attack.Plan, attack.State
	local entry = state.Falls[n]
	if not entry then
		local direction = Vector3.new(topple.DirX, 0, topple.DirZ)
		local foot = slotAt(plan, topple.Slot)
		entry = {
			Direction = direction,
			Ground = groundAt(enemy, foot),
			LaneMiddle = groundAt(enemy, foot + direction * (config.PillarRadius + config.PillarHeight / 2)),
		}
		state.Falls[n] = entry
	end
	local warnFrom = topple.FallAt - config.WarnTime
	if not entry.Strip and not entry.Landed and now >= warnFrom and now < topple.FallAt then
		local start = entry.Ground + entry.Direction * config.PillarRadius
		entry.Strip = GroundStrip.new(config, start, entry.Direction, config.PillarHeight, config.PillarRadius * 2)
	end
	if entry.Strip then
		entry.Strip:SetProgress((now - warnFrom) / config.WarnTime)
	end
	if clock < warnFrom or entry.Landed then
		return
	end

	-- Take the slot's pillar (or a fresh one, for a late viewer) off the ring.
	if not entry.Part then
		local slot = state.Slots[topple.Slot]
		if slot then
			quiet(slot, "RiseSound")
		end
		if slot and slot.Part then
			entry.Part, entry.Standing = slot.Part, slot.Final
		else
			local part, final = newPillar(enemy, attack, topple.Slot)
			part.Parent = WorldFilter.PropsFolder()
			entry.Part, entry.Standing = part, final
		end
		local _, rebuildAt = afterFall(config, topple.FallAt)
		state.Slots[topple.Slot] = { RiseFrom = rebuildAt }
	end
	local part = entry.Part :: BasePart
	local fallFrom = topple.FallAt - config.FallTime
	if clock < fallFrom then
		local shudder = get(config, "WarnJudder")
		part.CFrame = entry.Standing * CFrame.new((math.random() - 0.5) * shudder, 0, (math.random() - 0.5) * shudder)
		return
	end
	if not entry.Tipping then
		entry.Tipping = true
		SolidWhenClear.Release(part)
		local late = clock - fallFrom > EnemyAttacksConfig.LATE_EFFECT_WINDOW
		if not late and Impact.DistanceTo(entry.Ground) < get(config, "ImpactRange") then
			entry.TipSound = JuiceDirector.PlaySound(get(config, "TipSound"), 0.08)
		end
	end
	local alpha = math.clamp((clock - fallFrom) / config.FallTime, 0, 1)
	local angle = math.pi / 2 * ease(alpha, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	part.CFrame = tipped(entry.Standing, part, entry.Ground, entry.Direction, angle)
	if alpha < 1 then
		return
	end

	entry.Landed = true
	removeStrip(entry)
	quiet(entry, "TipSound")
	-- A viewer who arrives after it fell just finds it lying there.
	if clock - topple.FallAt <= EnemyAttacksConfig.LATE_EFFECT_WINDOW then
		Impact.Land(config, entry.LaneMiddle)
		rumble(config, state, entry.LaneMiddle, get(config, "LandDebris"), "LandShake", "LandSound")
	end
	SolidWhenClear.Turn(part)
	local crumbleAt = afterFall(config, topple.FallAt)
	task.delay(math.max(0, crumbleAt - clock), function()
		if part.Parent and not entry.Crumbled then
			entry.Crumbled = true
			crumble(config, state, part, entry.LaneMiddle)
		end
	end)
end

-- Every topple the server has called, and forgetting the long-landed ones.
local function topples(enemy, attack, clock: number, now: number)
	local config, state = attack.Config, attack.State
	state.Topples = state.Topples or {}
	for n, topple in state.Topples do
		if topple.FallAt < now - get(config, "ToppleKeep") then
			-- Normally long landed and crumbling on its own; after a stall it
			-- can still be shuddering or tipping, so its strip and pillar go too.
			local entry = state.Falls[n]
			if entry then
				removeStrip(entry)
				quiet(entry, "TipSound")
				if entry.Part and not entry.Landed and not entry.Crumbled then
					entry.Crumbled = true
					crumble(config, state, entry.Part, entry.LaneMiddle)
				end
			end
			state.Topples[n] = nil
			state.Falls[n] = nil
			continue
		end
		toppleOne(enemy, attack, n, topple, clock, now)
	end
end

-- The camera for the cutscene (Common/PhaseShot): high over the area from
-- the player's side, looking down on the middle as the ring rises.
local function film(enemy, attack, clock: number)
	local config, plan = attack.Config, attack.Plan
	PhaseShot.Update(enemy, attack, clock, attackEnd(attack), get(config, "CameraEaseTime"), function(_now: number, from: CFrame): CFrame
		local middle = groundAt(enemy, Vector3.new(plan.CenterX, 0, plan.CenterZ))
		local side = (from.Position - middle) * FLAT
		side = if side.Magnitude > 0.01 then side.Unit else Vector3.zAxis
		local eye = middle + side * get(config, "CameraDistance") + UP * get(config, "CameraHeight")
		return CFrame.lookAt(eye, middle + UP * get(config, "CameraLookHeight"))
	end)
end

function Temple.Draw(enemy, attack, clock: number, now: number): (CFrame?, boolean)
	local config, state = attack.Config, attack.State
	if not state.Slots then
		state.Slots, state.Falls = {}, {}
		state.DebrisSettings = {
			Folder = config.AssetFolder,
			Names = get(config, "DebrisAssets"),
			Speed = get(config, "DebrisSpeed"),
			Spread = get(config, "DebrisSpread"),
			Life = get(config, "DebrisLife"),
			Scale = get(config, "DebrisScale"),
		}
	end
	risePillars(enemy, attack, clock)
	topples(enemy, attack, clock, now)
	-- Running on after it ended: its pose is the new attack's business.
	if attack.Background then
		PhaseShot.Stop(attack)
		return nil, false
	end
	film(enemy, attack, clock)

	local glowing = WindupGlow.Update(enemy, attack, clock)
	if clock < attack.StartAt then
		return nil, false
	end
	local done = clock >= attackEnd(attack)
	if done then
		PhaseShot.Stop(attack)
	end
	if state.Animated == nil then
		state.Animated = AttackAnimations.Available(enemy, config.SummonAnimation)
	end
	if state.Animated then
		AttackAnimations.Play(enemy, state, config.SummonAnimation, clock - attack.StartAt)
		return nil, done and not glowing
	end
	if done then
		Arms.Lower(state.Arms)
		return nil, not glowing
	end
	return Stance.Slam(enemy, attack, clock, attackEnd(attack) - get(config, "SettleTime")), false
end

-- The boss died or the fight ended: every pillar, standing or fallen,
-- crumbles, the lanes go dark and the camera is given back.
function Temple.Stop(enemy, attack)
	local config, state = attack.Config, attack.State
	PhaseShot.Stop(attack)
	for _, entry in state.Slots or {} do
		quiet(entry, "RiseSound")
		if entry.Part then
			crumble(config, state, entry.Part, entry.Ground or entry.Part.Position)
			entry.Part = nil
		end
	end
	for _, entry in state.Falls or {} do
		removeStrip(entry)
		quiet(entry, "TipSound")
		if entry.Part and entry.Part.Parent and not entry.Crumbled then
			entry.Crumbled = true
			crumble(config, state, entry.Part, entry.LaneMiddle)
		end
	end
	AttackAnimations.StopAll(enemy, state)
	Arms.Lower(state.Arms)
	WindupGlow.Stop(enemy)
end

return Temple
