--[[
	Quake

	The Swampjaw's Swamp Quake. With a member within TriggerRange of it, it
	rears up with both fists overhead (Common/Arms) and roars (Common/Jaw),
	then slams the ground at Windup. A ring shockwave rolls out from it,
	StartRadius to MaxRadius at RingSpeed studs a second, with chunks of
	debris bursting up along it. The ring hits every member it passes who is
	on the ground, once each; jumping as it reaches you clears it, and
	standing beyond MaxRadius is safe. A faint red circle
	(Common/GroundCircle) shows how far it will reach through the wind-up.

	Its hazard (Shared.Combat.Hazards) is a Ring with the Airborne dodge:
	each player's own client judges the jump with perfect timing, and the
	server catches clear hits nobody reported. Its look is in
	EnemyAttacksConfig.Kinds.Quake.

	With a SlamAnimation set on the attack (Common/AttackAnimations, built so
	the fists land at Windup) it plays that from the start instead of its
	code pose (arms, jaw, lean, drop).

	With a PullRadius it's a whirlpool first (the Sunken Captain's): from
	PullFrom seconds into the wind-up until the slam, each player's own
	client drags them toward it at PullSpeed while they're within PullRadius
	(Common/PullZone), and a swirl of SwirlAsset pieces turns round it,
	tightening. Walking away (faster than the pull) still escapes; the ring
	then catches whoever it pulled in and didn't jump.

	With SlamsByHealth it slams more than once in a row (the Cagebreaker's
	Cage Smash): the lower its health, the more slams (each { Below = share
	of max health, Slams = n }, the lowest Below it's under wins; 1 above
	them all), SlamInterval seconds apart, each sending its own ring to jump
	and throwing on its own. The plan carries the count (Slams) and the time
	the extra slams add (ExtraTime, which lengthens the attack:
	EnemiesConfig.AttackEnd).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local Arms = require(script.Parent.Common.Arms)
local AttackAnimations = require(script.Parent.Common.AttackAnimations)
local AttackAssets = require(script.Parent.Common.AttackAssets)
local Debris = require(script.Parent.Common.Debris)
local ease = require(script.Parent.Common.Ease)
local GroundCircle = require(script.Parent.Common.GroundCircle)
local HoldStill = require(script.Parent.Common.HoldStill)
local Impact = require(script.Parent.Common.Impact)
local InArea = require(script.Parent.Common.InArea)
local Jaw = require(script.Parent.Common.Jaw)
local JuiceDirector = require(script.Parent.Parent.Juice.JuiceDirector)
local Lean = require(script.Parent.Common.Lean)
local PullZone = require(script.Parent.Common.PullZone)
local WindupGlow = require(script.Parent.Common.WindupGlow)
local WorldFilter = require(script.Parent.Parent.WorldFilter)

local FLAT = Vector3.new(1, 0, 1)
local UP = Vector3.yAxis

local get = EnemyAttacksConfig.Get

local Quake = {}

------------------------------------------------------------------------
-- Server
------------------------------------------------------------------------

-- Seconds the ring takes to roll out.
local function rollTime(config): number
	return (config.MaxRadius - config.StartRadius) / config.RingSpeed
end

function Quake.Validate(config, where: string)
	for _, field in { "TriggerRange", "StartRadius", "MaxRadius", "RingSpeed", "RingWidth" } do
		if typeof(config[field]) ~= "number" or config[field] < 0 then
			error(`{where}: a Quake attack needs a {field}, at least 0`)
		end
	end
	if config.RingSpeed <= 0 or config.MaxRadius <= config.StartRadius then
		error(`{where}: its RingSpeed must be above 0 and its MaxRadius above its StartRadius`)
	end
	local raise, slam = get(config, "RaiseTime"), get(config, "SlamTime")
	if raise <= 0 or slam <= 0 or raise + slam > config.Windup then
		error(`{where}: its RaiseTime and SlamTime must be above 0 and fit in its Windup`)
	end
	if config.SlamsByHealth ~= nil then
		if typeof(config.SlamInterval) ~= "number" or config.SlamInterval <= 0 then
			error(`{where}: a Quake with SlamsByHealth needs a SlamInterval, above 0`)
		end
		for _, step in config.SlamsByHealth do
			if typeof(step.Below) ~= "number" or typeof(step.Slams) ~= "number" or step.Slams < 1 or step.Slams % 1 ~= 0 then
				error(`{where}: each SlamsByHealth step needs a Below (0 to 1) and Slams (a whole number, at least 1)`)
			end
		end
	end
	AttackAnimations.Check(config, { "SlamAnimation" }, where)
	for _, name in get(config, "DebrisAssets") do
		AttackAssets.Check(config.AssetFolder, name, where)
	end
	if config.PullRadius ~= nil then
		for _, field in { "PullRadius", "PullSpeed" } do
			if typeof(config[field]) ~= "number" or config[field] <= 0 then
				error(`{where}: a whirlpool Quake needs a {field}, above 0`)
			end
		end
		if typeof(config.PullFrom) ~= "number" or config.PullFrom < 0 or config.PullFrom >= config.Windup then
			error(`{where}: its PullFrom must be at least 0 and before its Windup`)
		end
		AttackAssets.Check(config.AssetFolder, get(config, "SwirlAsset"), where)
	end
end

-- How many slams in a row at this share of max health (SlamsByHealth).
local function slamsFor(config, share: number): number
	local slams, lowest = 1, math.huge
	for _, step in config.SlamsByHealth or {} do
		if share < step.Below and step.Below < lowest then
			slams, lowest = step.Slams, step.Below
		end
	end
	return slams
end

function Quake.Plan(enemy, config, context)
	for _, target in context.Targets do
		if ((target.Root.Position - enemy.Position) * FLAT).Magnitude <= config.TriggerRange then
			local slams = slamsFor(config, enemy.Health / math.max(enemy.MaxHealth, 1))
			return {
				X = enemy.Position.X,
				Z = enemy.Position.Z,
				DirX = enemy.Facing.X,
				DirZ = enemy.Facing.Z,
				Slams = if slams > 1 then slams else nil,
				ExtraTime = if slams > 1 then (slams - 1) * config.SlamInterval else nil,
			}
		end
	end
	return nil
end

-- Slams in this attack, and server time slam `index` lands.
local function slamCount(attack): number
	return attack.Plan.Slams or 1
end

local function slamAt(attack, index: number): number
	return attack.LandsAt + (index - 1) * (attack.Config.SlamInterval or 0)
end

-- Stands still through the whole quake.
function Quake.Step(enemy, attack)
	local plan = attack.Plan
	HoldStill(enemy, plan, plan.DirX, plan.DirZ)
end

-- The ring's radius at time `t` (server or render clock).
local function radiusAt(config, landsAt: number, t: number): number
	return math.clamp(config.StartRadius + config.RingSpeed * (t - landsAt), config.StartRadius, config.MaxRadius)
end

------------------------------------------------------------------------
-- Both
------------------------------------------------------------------------

-- One ring per slam, each hitting and throwing on its own.
function Quake.Hazards(attack)
	local config, plan = attack.Config, attack.Plan
	local center = Vector3.new(plan.X, 0, plan.Z)
	local count = slamCount(attack)
	local hazards = {}
	for index = 1, count do
		local landing = slamAt(attack, index)
		hazards[index] = {
			Shape = "Ring",
			Center = center,
			StartRadius = config.StartRadius,
			Speed = config.RingSpeed,
			MaxRadius = config.MaxRadius,
			Width = config.RingWidth,
			From = landing,
			To = landing + rollTime(config),
			Dodge = "Airborne",
			Damage = config.Damage,
			KnockFrom = center,
			KnockGroup = if count > 1 then `Slam{index}` else nil,
		}
	end
	return hazards
end

------------------------------------------------------------------------
-- Client
------------------------------------------------------------------------

local function removeTelegraph(state)
	if state.Circle then
		state.Circle:Destroy()
		state.Circle = nil
	end
end

local function removeRings(state)
	for _, ring in state.Rings or {} do
		for _, piece in ring.Pieces do
			piece:Destroy()
		end
	end
	state.Rings = nil
end

-- The ring: RingSegments low blocks round the circle, laid out by placeRing.
local function makeRing(config): { BasePart }
	local ring = {}
	for _ = 1, get(config, "RingSegments") do
		local piece = Instance.new("Part")
		piece.Name = "QuakeRing"
		piece.Anchored = true
		piece.CanCollide = false
		piece.CanQuery = false
		piece.CanTouch = false
		piece.CastShadow = false
		piece.Material = get(config, "RingMaterial")
		piece.Color = get(config, "RingColor")
		piece.Parent = WorldFilter.PropsFolder()
		table.insert(ring, piece)
	end
	return ring
end

local function placeRing(config, ring: { BasePart }, center: Vector3, radius: number, fade: number)
	local count = #ring
	local length = 2 * math.pi * radius / count * 1.15
	local height = get(config, "RingHeight")
	for index, piece in ring do
		local angle = (index / count) * math.pi * 2
		local at = center + Vector3.new(math.cos(angle) * radius, height / 2, math.sin(angle) * radius)
		piece.Size = Vector3.new(config.RingWidth * get(config, "RingThickness"), height, length)
		piece.CFrame = CFrame.lookAt(at, at + Vector3.new(-math.sin(angle), 0, math.cos(angle)))
		piece.Transparency = fade
	end
end

-- A few chunks of debris thrown up from the ring at `radius` (Common/Debris).
local function throwDebris(config, center: Vector3, radius: number, count: number)
	Debris.Throw({
		Folder = config.AssetFolder,
		Names = get(config, "DebrisAssets"),
		Speed = get(config, "DebrisSpeed"),
		Spread = get(config, "DebrisSpread"),
		Life = get(config, "DebrisLife"),
		Scale = get(config, "DebrisScale"),
	}, center, radius, count)
end

-- The slam: dust, big chunks at its feet, a boom and a hard shake.
local function slam(enemy, config, ground: Vector3)
	Impact.Land(config, ground)
	throwDebris(config, ground, 2, get(config, "SlamDebris"))
	local distance = Impact.DistanceTo(ground)
	if distance < get(config, "ImpactRange") then
		JuiceDirector.Push(get(config, "SlamPush"), 0.05, 0.05, 0.3)
	end
end

local function removeSwirl(state)
	for _, piece in state.Swirl or {} do
		piece:Destroy()
	end
	state.Swirl = nil
end

-- The whirlpool through its pull (render clock): SwirlSegments pieces round
-- it, turning SwirlSpin radians a second and tightening from PullRadius to
-- SwirlEndShare of it by the slam; and the local player dragged in.
local function whirl(enemy, attack, clock: number, ground: Vector3)
	local config, state = attack.Config, attack.State
	local pullFrom = attack.StartAt + config.PullFrom
	if clock < pullFrom or clock >= attack.LandsAt then
		removeSwirl(state)
		state.PullClock = nil
		return
	end
	if not state.Swirl then
		state.Swirl = {}
		for _ = 1, get(config, "SwirlSegments") do
			local piece = AttackAssets.Clone(config.AssetFolder, get(config, "SwirlAsset"))
			piece.Parent = WorldFilter.PropsFolder()
			table.insert(state.Swirl, piece)
		end
		if Impact.DistanceTo(ground) < get(config, "ImpactRange") then
			JuiceDirector.PlaySound(get(config, "SwirlSound"), 0.05)
		end
	end
	local alpha = (clock - pullFrom) / (attack.LandsAt - pullFrom)
	local radius = config.PullRadius * (1 - (1 - get(config, "SwirlEndShare")) * alpha)
	local turn = (clock - pullFrom) * get(config, "SwirlSpin")
	local count = #state.Swirl
	for index, piece in state.Swirl do
		local angle = turn + index / count * math.pi * 2
		local at = ground + Vector3.new(math.cos(angle) * radius, get(config, "SwirlLift"), math.sin(angle) * radius)
		-- Long side (X) along the circle, so the pieces read as a current.
		local along = Vector3.new(-math.sin(angle), 0, math.cos(angle))
		piece.CFrame = CFrame.fromMatrix(at, along, Vector3.yAxis)
	end
	-- Only players fighting in this area: a party member next door isn't
	-- dragged across.
	local last = state.PullClock or clock
	state.PullClock = clock
	if InArea.LocalPlayerIn(enemy) then
		PullZone.Step(ground, config.PullRadius, config.PullSpeed, get(config, "PullStopShort"), clock - last)
	end
end

-- Arms, lean, drop and jaw for `clock`: rearing up with fists overhead and
-- roaring through the wind-up, slamming down at Windup, holding, then back.
local function stance(config, attack, clock: number): (number, number, number, number)
	local raised, slammed = get(config, "RaisedForward"), get(config, "SlamForward")
	local rear, forward, drop, roar = get(config, "RearLean"), get(config, "SlamLean"), get(config, "SlamDrop"), get(config, "JawOpen")
	local raiseEnd = attack.StartAt + get(config, "RaiseTime")
	local slamStart = attack.LandsAt - get(config, "SlamTime")
	local holdEnd = attack.LandsAt + get(config, "HoldTime")
	if clock < raiseEnd then
		local alpha = ease((clock - attack.StartAt) / get(config, "RaiseTime"), Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		return raised * alpha, -rear * alpha, 0, roar * math.min(alpha, 1)
	elseif clock < slamStart then
		return raised, -rear, 0, roar
	elseif clock < attack.LandsAt then
		local alpha = ease((clock - slamStart) / get(config, "SlamTime"), Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		return raised + (slammed - raised) * alpha, -rear + (rear + forward) * alpha, drop * alpha, roar * (1 - alpha)
	elseif clock < holdEnd then
		return slammed, forward, drop, 0
	end
	local alpha = ease((clock - holdEnd) / get(config, "SettleTime"), Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	return slammed * (1 - alpha), forward * (1 - alpha), drop * (1 - alpha), 0
end

function Quake.Draw(enemy, attack, clock: number, now: number): (CFrame?, boolean)
	local config, plan, state = attack.Config, attack.Plan, attack.State
	state.Ground = state.Ground or Vector3.new(plan.X, enemy:GroundAt(plan.X, plan.Z), plan.Z)
	local ground = state.Ground

	-- How far it will reach, filling by the server's time until the slam.
	if not state.Telegraphed then
		state.Telegraphed = true
		state.Circle = GroundCircle.new(config, ground, config.MaxRadius)
		if Impact.DistanceTo(ground) < get(config, "ImpactRange") then
			JuiceDirector.PlaySound(get(config, "RoarSound"), 0.05)
		end
	end
	if state.Circle then
		if now >= attack.LandsAt then
			removeTelegraph(state)
		else
			state.Circle:SetProgress((now - attack.StartAt) / math.max(attack.LandsAt - attack.StartAt, 0.01))
		end
	end

	if config.PullRadius then
		whirl(enemy, attack, clock, ground)
	end

	-- Each slam and its ring go by the clock the body is drawn at.
	local count = slamCount(attack)
	state.Rings = state.Rings or {}
	state.SlamsDone = state.SlamsDone or 0
	while state.SlamsDone < count and clock >= slamAt(attack, state.SlamsDone + 1) do
		state.SlamsDone += 1
		slam(enemy, config, ground)
		table.insert(state.Rings, { LandsAt = slamAt(attack, state.SlamsDone), Pieces = makeRing(config) })
	end
	for index = #state.Rings, 1, -1 do
		local ring = state.Rings[index]
		if clock >= ring.LandsAt + rollTime(config) then
			for _, piece in ring.Pieces do
				piece:Destroy()
			end
			table.remove(state.Rings, index)
		else
			local radius = radiusAt(config, ring.LandsAt, clock)
			local fadeFrom = config.MaxRadius - get(config, "RingFadeDistance")
			local fade = math.clamp((radius - fadeFrom) / get(config, "RingFadeDistance"), 0, 1)
			placeRing(config, ring.Pieces, ground, radius, fade)
			if clock - (ring.DebrisAt or 0) >= get(config, "DebrisInterval") then
				ring.DebrisAt = clock
				throwDebris(config, ground, radius, get(config, "DebrisPerBurst"))
			end
		end
	end
	local ringsLive = #state.Rings > 0 or state.SlamsDone < count

	local glowing = WindupGlow.Update(enemy, attack, clock)
	if clock < attack.StartAt then
		return nil, false
	end
	local lastSlam = slamAt(attack, count)
	local finished = clock >= lastSlam + get(config, "HoldTime") + get(config, "SettleTime")
	-- The slam being acted out now: each later one restarts the pose (or
	-- the animation) so its fists land on its own time.
	local current = 1
	while current < count and clock >= slamAt(attack, current + 1) - (attack.LandsAt - attack.StartAt) do
		current += 1
	end
	local poseStart = slamAt(attack, current) - (attack.LandsAt - attack.StartAt)
	if state.Animated == nil then
		state.Animated = AttackAnimations.Available(enemy, config.SlamAnimation)
	end
	if state.Animated then
		if state.AnimatedSlam ~= current then
			state.AnimatedSlam = current
			if state.Animations then
				state.Animations[config.SlamAnimation] = nil
			end
		end
		AttackAnimations.Play(enemy, state, config.SlamAnimation, clock - poseStart)
		return nil, finished and not ringsLive and not glowing
	end
	local forward, lean, drop, jaw = stance(config, {
		StartAt = poseStart,
		LandsAt = slamAt(attack, current),
	}, clock)
	if finished and not ringsLive then
		Arms.Lower(state.Arms)
		Jaw.Close(state)
		return nil, not glowing
	end
	state.Arms = Arms.Pose(enemy.Model, state.Arms, forward, 0, 1, get(config, "ArmRig"))
	Jaw.Set(enemy.Model, config, state, jaw)
	return Lean.Pose(enemy, 0, lean) * CFrame.new(0, -drop, 0), false
end

function Quake.Stop(enemy, attack)
	local state = attack.State
	removeTelegraph(state)
	removeRings(state)
	removeSwirl(state)
	AttackAnimations.StopAll(enemy, state)
	Arms.Lower(state.Arms)
	Jaw.Close(state)
	WindupGlow.Stop(enemy)
end

return Quake
