--[[
	DropRain

	The Pharaoh Mummy's Sarcophagus Rain. At any range (a member within
	MaxDistance), it raises both arms (Common/Stance, or its
	SummonAnimation) and calls something heavy down on every member standing
	in the area, in the attack's Ticks waves TickInterval apart, the first
	landing at Windup.

	Each drop's spot is picked on the server just before its shadow shows
	(AimAhead seconds, so word reaches clients in time), within AimJitter
	studs of where that member is right then, and sent to the party (Step's
	update). So it follows players who keep still or run straight; changing
	direction beats it. A red circle (Common/GroundCircle) shows each spot
	FallTime before it lands and fills as the drop falls from DropHeight.

	It hits everyone within Radius of where it lands (its hazards,
	Shared.Combat.Hazards: one circle per drop, a player hit once a wave).
	Then it stands StandTime as an obstacle, solid to players once they're
	out of it (Common/SolidWhenClear), and crumbles into sand. The drops
	outlive the attack. Its look is in EnemyAttacksConfig.Kinds.DropRain;
	the drop is DropAsset from Shared.Assets.BossAttacks.<AssetFolder>.

	The Fossil Warden's Ruin Collapse adds two things. ScatterCount more
	drops a wave land anywhere in the area (EnemyBrain.RandomPoint, kept
	apart from the wave's other spots when it can), so the ground fills with
	circles to weave between. And with a LandAsset the drop doesn't stand
	itself: it shatters on landing and LandAsset (a rubble pile) is left
	standing in its place for StandTime.

	With Sprout the drop grows up out of the ground over FallTime instead
	of falling (Moldmaw's Mushroom Mines), swaps for PrimeAsset (the same
	mushroom, swollen) PrimeTime before it goes off, blinking, and bursts
	into a fireball of BurstColor at the moment it would have landed,
	leaving nothing standing.

	With a Trap ({ Asset, Lock }: the Cagebreaker's Cage Shower) a drop that
	lands on a player locks them in a cage instead of throwing them
	(TrapService): Asset from the attack's folder, opened by lockpicking a
	lock of LockpickConfig kind Lock. The drop itself should then stand only
	a moment (StandTime), as the trap's own cage takes its place.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)
local EncounterConfig = require(ReplicatedStorage.Shared.Configs.EncounterConfig)
local EnemiesConfig = require(ReplicatedStorage.Shared.Configs.EnemiesConfig)
local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)
local LockpickConfig = require(ReplicatedStorage.Shared.Configs.LockpickConfig)
local TrapConfig = require(ReplicatedStorage.Shared.Configs.TrapConfig)

local Arms = require(script.Parent.Common.Arms)
local AttackAnimations = require(script.Parent.Common.AttackAnimations)
local AttackAssets = require(script.Parent.Common.AttackAssets)
local Effects = require(script.Parent.Parent.Juice.Effects)
local EnemyBrain = require(script.Parent.Parent.EnemyBrain)
local GroundCircle = require(script.Parent.Common.GroundCircle)
local HoldStill = require(script.Parent.Common.HoldStill)
local Impact = require(script.Parent.Common.Impact)
local JuiceDirector = require(script.Parent.Parent.Juice.JuiceDirector)
local Lean = require(script.Parent.Common.Lean)
local SolidWhenClear = require(script.Parent.Common.SolidWhenClear)
local Stance = require(script.Parent.Common.Stance)
local WindupGlow = require(script.Parent.Common.WindupGlow)
local WorldFilter = require(script.Parent.Parent.WorldFilter)

local FLAT = Vector3.new(1, 0, 1)
local UP = Vector3.yAxis

local get = EnemyAttacksConfig.Get

local DropRain = {}

------------------------------------------------------------------------
-- Server
------------------------------------------------------------------------

function DropRain.Validate(config, where: string)
	for _, field in { "Radius", "MaxDistance", "MaxTargets", "AimJitter" } do
		if typeof(config[field]) ~= "number" or config[field] < 0 then
			error(`{where}: a DropRain attack needs a {field}, at least 0`)
		end
	end
	if config.Radius <= 0 or config.MaxTargets < 1 or config.MaxTargets % 1 ~= 0 then
		error(`{where}: its Radius must be above 0 and MaxTargets a whole number, at least 1`)
	end
	local fall = get(config, "FallTime")
	if fall <= 0 or fall >= config.Windup then
		error(`{where}: its FallTime must be above 0 and shorter than its Windup, or the first drop shows before it starts`)
	end
	local aimAhead = get(config, "AimAhead")
	if aimAhead < 1 / EncounterConfig.TICK_RATE or aimAhead >= config.Windup - fall then
		error(`{where}: its AimAhead must be at least one server tick and shorter than its Windup less FallTime`)
	end
	-- Clients draw INTERPOLATION_DELAY behind, and the next attack cuts the
	-- pose off.
	local pose = EnemiesConfig.HitWindow(config) + get(config, "SettleTime") + EncounterConfig.INTERPOLATION_DELAY
	if (config.Recovery or 0) < pose then
		error(`{where}: its Recovery must cover its waves, SettleTime and the drawing delay ({pose}s), or it walks off with its arms up`)
	end
	local scatter = config.ScatterCount or 0
	if typeof(scatter) ~= "number" or scatter < 0 or scatter % 1 ~= 0 then
		error(`{where}: its ScatterCount must be a whole number, at least 0`)
	end
	AttackAnimations.Check(config, { "SummonAnimation" }, where)
	AttackAssets.Check(config.AssetFolder, get(config, "DropAsset"), where)
	if get(config, "LandAsset") then
		AttackAssets.Check(config.AssetFolder, get(config, "LandAsset"), where)
	end
	if config.Trap ~= nil then
		local trap = config.Trap
		if typeof(trap) ~= "table" or typeof(trap.Asset) ~= "string" or LockpickConfig.Kinds[trap.Lock] == nil then
			error(`{where}: its Trap needs an Asset and a Lock (a LockpickConfig.Kinds key)`)
		end
		AttackAssets.CheckOf(config.AssetFolder, trap.Asset, "Model", where)
	end
	if config.Sprout and get(config, "PrimeAsset") then
		AttackAssets.Check(config.AssetFolder, get(config, "PrimeAsset"), where)
		if get(config, "PrimeTime") >= fall then
			error(`{where}: its PrimeTime must be shorter than its FallTime (how long it takes to sprout)`)
		end
	end
end

-- The most drops a wave has: one per member, plus the scattered ones.
local function perWave(config): number
	return config.MaxTargets + (config.ScatterCount or 0)
end

local function membersInReach(enemy, config, context)
	local inReach = {}
	for _, target in context.Targets do
		if ((target.Root.Position - enemy.Position) * FLAT).Magnitude <= config.MaxDistance then
			table.insert(inReach, target)
		end
	end
	return inReach
end

function DropRain.Plan(enemy, config, context)
	if #membersInReach(enemy, config, context) == 0 then
		return nil
	end
	return { X = enemy.Position.X, Z = enemy.Position.Z, DirX = enemy.Facing.X, DirZ = enemy.Facing.Z }
end

-- Server time wave `wave` lands (server and render clocks).
local function landsAt(attack, wave: number): number
	return attack.LandsAt + (wave - 1) * (attack.Config.TickInterval or 0)
end

-- Whether `spot` is at least two Radii from every spot already in `points`.
local function apart(config, points: { number }, spot: Vector3): boolean
	for index = 1, #points // 2 do
		local other = Vector3.new(points[index * 2 - 1], 0, points[index * 2])
		if (spot - other).Magnitude < config.Radius * 2 then
			return false
		end
	end
	return true
end

-- A random spot in the area, apart from the wave's others if a few tries
-- find one.
local function scatteredSpot(config, points: { number }, context): Vector3
	local spot = EnemyBrain.RandomPoint(context.Bounds)
	for _ = 2, get(config, "SpotTries") do
		if apart(config, points, spot) then
			break
		end
		spot = EnemyBrain.RandomPoint(context.Bounds)
	end
	return spot
end

-- Where wave `wave`'s drops land: one at each member in reach (up to
-- MaxTargets), near where they are now, inside the area; then ScatterCount
-- anywhere.
local function chooseSpots(enemy, config, context): { number }
	local points = {}
	for index, target in membersInReach(enemy, config, context) do
		if index > config.MaxTargets then
			break
		end
		local angle = math.random() * math.pi * 2
		local spot = target.Root.Position + Vector3.new(math.cos(angle), 0, math.sin(angle)) * (math.random() * config.AimJitter)
		spot = EnemyBrain.ClampToBounds(Vector3.new(spot.X, enemy.Position.Y, spot.Z), context.Bounds)
		table.insert(points, spot.X)
		table.insert(points, spot.Z)
	end
	for _ = 1, config.ScatterCount or 0 do
		local spot = scatteredSpot(config, points, context)
		table.insert(points, spot.X)
		table.insert(points, spot.Z)
	end
	return points
end

-- Stands still with its arms up, picking each wave's spots AimAhead before
-- its shadows show. Returns them for the party: { Wave, Points = { x, z... } }.
function DropRain.Step(enemy, attack, now: number, context)
	local plan, config = attack.Plan, attack.Config
	HoldStill(enemy, plan, plan.DirX, plan.DirZ)

	attack.Waves = attack.Waves or {}
	local wave = #attack.Waves + 1
	if wave > (config.Ticks or 1) or now < landsAt(attack, wave) - get(config, "FallTime") - get(config, "AimAhead") then
		return nil
	end
	local points = chooseSpots(enemy, config, context)
	attack.Waves[wave] = points
	return { Wave = wave, Points = points }
end

------------------------------------------------------------------------
-- Both
------------------------------------------------------------------------

-- One circle per drop whose spot is known, dangerous the moment it lands.
-- Drop j of wave w is hazard (w - 1) * perWave + j, so indexes stay put
-- however many spots each wave has.
function DropRain.Hazards(attack)
	local config = attack.Config
	local waves = attack.Waves or (attack.State and attack.State.Waves) or {}
	local hazards = {}
	local trap = config.Trap and { AssetFolder = config.AssetFolder, Asset = config.Trap.Asset, Lock = config.Trap.Lock }
	for wave, points in waves do
		local landing = landsAt(attack, wave)
		for drop = 1, math.min(#points // 2, perWave(config)) do
			hazards[(wave - 1) * perWave(config) + drop] = {
				Shape = "Circle",
				Center = Vector3.new(points[drop * 2 - 1], 0, points[drop * 2]),
				Radius = config.Radius,
				From = landing,
				To = landing + CombatConfig.HAZARDS.INSTANT,
				Damage = config.Damage,
				Group = `Wave{wave}`,
				Trap = trap,
				-- Just let out of a cage: not caught again at once.
				Immune = if trap then TrapConfig.IMMUNE_ATTRIBUTE else nil,
			}
		end
	end
	return hazards
end

------------------------------------------------------------------------
-- Client
------------------------------------------------------------------------

-- A landed drop standing as an obstacle for StandTime, then crumbling: a
-- burst of sand as it sinks and fades. It outlives the attack.
local function standThenCrumble(config, part: BasePart, ground: Vector3)
	SolidWhenClear.Turn(part)
	task.delay(get(config, "StandTime"), function()
		if not part.Parent then
			return
		end
		SolidWhenClear.Release(part)
		Effects.Burst(ground + UP * (part.Size.Y / 2), get(config, "CrumbleColor"), get(config, "CrumbleParticles"))
		if Impact.DistanceTo(ground) < get(config, "ImpactRange") then
			JuiceDirector.PlaySound(get(config, "CrumbleSound"), 0.08)
		end
		local crumble = get(config, "CrumbleTime")
		local info = TweenInfo.new(crumble, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		TweenService:Create(part, info, {
			CFrame = part.CFrame - UP * (part.Size.Y * get(config, "CrumbleSink")),
			Transparency = 1,
		}):Play()
		task.delay(crumble, function()
			part:Destroy()
		end)
	end)
end

-- Drop `drop` of wave `wave` starting to fall: high above its spot, with
-- the circle under it.
local function startDrop(enemy, attack, wave: number, drop: number, x: number, z: number)
	local config, state = attack.Config, attack.State
	local ground = Vector3.new(x, enemy:GroundAt(x, z), z)
	local part = AttackAssets.Clone(config.AssetFolder, get(config, "DropAsset"))
	part.Size *= get(config, "DropScale")
	local rest = CFrame.new(ground + UP * (part.Size.Y / 2 - get(config, "DropSink")))
		* CFrame.Angles(0, math.random() * math.pi * 2, 0)
	local tilt = CFrame.Angles(math.rad((math.random() * 2 - 1) * get(config, "FallTilt")), 0, math.rad((math.random() * 2 - 1) * get(config, "FallTilt")))
	-- A sprout starts buried, a drop high above.
	part.CFrame = if config.Sprout then rest - UP * part.Size.Y else rest + UP * get(config, "DropHeight")
	part.Parent = WorldFilter.PropsFolder()
	state.Drops[`{wave}:{drop}`] = {
		Part = part,
		Rest = rest,
		Tilt = tilt,
		Ground = ground,
		LandsAt = landsAt(attack, wave),
		Circle = GroundCircle.new(config, ground, config.Radius),
	}
	if not state.Whistled[wave] and Impact.DistanceTo(ground) < get(config, "ImpactRange") then
		state.Whistled[wave] = true
		JuiceDirector.PlaySound(get(config, "FallSound"), 0.1)
	end
end

local function removeDrop(entry, keepPart: boolean)
	if entry.Circle then
		entry.Circle:Destroy()
		entry.Circle = nil
	end
	if not keepPart then
		entry.Part:Destroy()
	end
end

-- A drop reaching the ground: the thud, then what stands there. With a
-- LandAsset the drop shatters into chunks and that is left standing.
local function land(config, entry)
	entry.Part.CFrame = entry.Rest
	removeDrop(entry, true)
	Impact.Land(config, entry.Ground)
	if config.Sprout then
		-- A mine going off: nothing is left standing.
		Effects.Fireball(entry.Ground + UP, config.Radius, get(config, "BurstColor"), get(config, "BurstTime"), get(config, "CrumbleParticles"))
		entry.Part:Destroy()
		return
	end
	local landAsset = get(config, "LandAsset")
	if not landAsset then
		standThenCrumble(config, entry.Part, entry.Ground)
		return
	end
	Effects.Burst(entry.Part.Position, get(config, "CrumbleColor"), get(config, "CrumbleParticles"))
	entry.Part:Destroy()
	local pile = AttackAssets.Clone(config.AssetFolder, landAsset)
	pile.Size *= get(config, "LandScale")
	pile.CFrame = CFrame.new(entry.Ground + UP * (pile.Size.Y / 2 - get(config, "LandSink")))
		* CFrame.Angles(0, math.random() * math.pi * 2, 0)
	pile.Parent = WorldFilter.PropsFolder()
	standThenCrumble(config, pile, entry.Ground)
end

-- A sprout growing up out of the ground (`alpha` 0 to 1 of FallTime),
-- swapped for its PrimeAsset PrimeTime before it goes off, then blinking.
local function sprout(config, entry, alpha: number, clock: number)
	local grown = 1 - (1 - alpha) * (1 - alpha)
	local primeAsset = get(config, "PrimeAsset")
	if primeAsset and not entry.Primed and clock >= entry.LandsAt - get(config, "PrimeTime") then
		entry.Primed = true
		local primed = AttackAssets.Clone(config.AssetFolder, primeAsset)
		primed.Size *= get(config, "DropScale")
		primed.Parent = entry.Part.Parent
		entry.Part:Destroy()
		entry.Part = primed
		Effects.Burst(entry.Ground + UP * 2, get(config, "BurstColor"), get(config, "CrumbleParticles"))
	end
	entry.Part.CFrame = entry.Rest - UP * (entry.Part.Size.Y * (1 - grown))
	if entry.Primed then
		entry.Part.Transparency = if math.floor(clock / get(config, "BlinkPeriod")) % 2 == 0 then 0 else get(config, "BlinkTransparency")
	end
end

-- Moves every falling drop down (speeding up, as it would fall), and lands
-- the ones that have reached the ground.
local function fall(enemy, attack, clock: number, now: number)
	local config, state = attack.Config, attack.State
	local fallTime, height = get(config, "FallTime"), get(config, "DropHeight")
	for key, entry in state.Drops do
		entry.Circle:SetProgress((now - (entry.LandsAt - fallTime)) / fallTime)
		local alpha = (clock - (entry.LandsAt - fallTime)) / fallTime
		if alpha >= 1 then
			state.Drops[key] = nil
			land(config, entry)
			continue
		end
		local a = math.max(alpha, 0)
		if config.Sprout then
			sprout(config, entry, a, clock)
			continue
		end
		local lift = height * (1 - a * a)
		entry.Part.CFrame = entry.Rest * entry.Tilt:Lerp(CFrame.identity, a) + UP * lift
	end
end

function DropRain.Update(_enemy, attack, update)
	local state = attack.State
	state.Waves = state.Waves or {}
	if typeof(update) ~= "table" or typeof(update.Wave) ~= "number" or typeof(update.Points) ~= "table" then
		return
	end
	for _, value in update.Points do
		if typeof(value) ~= "number" then
			return
		end
	end
	state.Waves[update.Wave] = update.Points
end

function DropRain.Draw(enemy, attack, clock: number, now: number): (CFrame?, boolean)
	local config, state = attack.Config, attack.State
	local waves = config.Ticks or 1
	if not state.Drops then
		state.Drops = {}
		state.Waves = state.Waves or {}
		state.Started = {}
		state.Whistled = {}
	end

	-- Each wave starts falling on the clock the body is drawn at, once its
	-- spots have arrived; one whose spots come after it should have landed
	-- is skipped.
	for wave = 1, waves do
		local landing = landsAt(attack, wave)
		local points = state.Waves[wave]
		if not state.Started[wave] and points and clock >= landing - get(config, "FallTime") and clock < landing then
			state.Started[wave] = true
			for drop = 1, #points // 2 do
				startDrop(enemy, attack, wave, drop, points[drop * 2 - 1], points[drop * 2])
			end
		end
	end
	fall(enemy, attack, clock, now)

	local glowing = WindupGlow.Update(enemy, attack, clock)
	if clock < attack.StartAt then
		return nil, false
	end
	local holdUntil = landsAt(attack, waves)
	local settleTime = get(config, "SettleTime")
	local finished = clock >= holdUntil + settleTime and next(state.Drops) == nil
	if state.Animated == nil then
		state.Animated = AttackAnimations.Available(enemy, config.SummonAnimation)
	end
	if state.Animated then
		AttackAnimations.Play(enemy, state, config.SummonAnimation, clock - attack.StartAt)
		return nil, finished and not glowing
	end
	if finished then
		Arms.Lower(state.Arms)
		return nil, not glowing
	end
	local up, _, settle = Stance.Weights(attack, clock, get(config, "RaiseTime"), 0, holdUntil, settleTime)
	local forward = get(config, "RaisedForward") * up * (1 - settle)
	local lean = -get(config, "RearLean") * up * (1 - settle)
	state.Arms = Arms.Pose(enemy.Model, state.Arms, forward, get(config, "RaisedSide") * up * (1 - settle), 1, get(config, "ArmRig"))
	return Lean.Pose(enemy, 0, lean), false
end

function DropRain.Stop(enemy, attack)
	local state = attack.State
	-- Called off part way: whatever is still in the air lands now if the
	-- server already landed it, else it's gone.
	local serverNow = workspace:GetServerTimeNow()
	for key, entry in state.Drops or {} do
		if serverNow >= entry.LandsAt then
			land(attack.Config, entry)
		else
			removeDrop(entry, false)
		end
		state.Drops[key] = nil
	end
	AttackAnimations.StopAll(enemy, state)
	Arms.Lower(state.Arms)
	WindupGlow.Stop(enemy)
end

return DropRain
