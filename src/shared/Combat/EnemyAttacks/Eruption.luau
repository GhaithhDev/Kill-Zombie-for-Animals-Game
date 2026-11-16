--[[
	Eruption

	The Pharaoh Mummy's Sand Eruption. With a member within TriggerRange of
	it, it raises both fists and drives them into the ground at Windup. The
	ground round it is split into Slices pie slices out to Radius, turned to
	a random angle each time, and dealt out over the attack's Ticks waves:
	slice i goes in wave (i - 1) % Ticks + 1, so with 8 slices and 2 waves
	every other slice erupts together. Each wave erupts TickInterval after
	the last, the first at Windup.

	TelegraphTime before its wave, each slice lights up and fills
	(Common/GroundSector), so a player reads the pattern and stands in a
	slice that isn't about to go, then steps into one that just has. Then
	spikes burst up across the slice (SpikesPerSlice copies of SpikeAsset
	from Shared.Assets.BossAttacks.<AssetFolder>, popping up with an
	overshoot), stand SpikeHold and sink away; they outlive the attack. Its
	look is in EnemyAttacksConfig.Kinds.Eruption.

	Its hazards (Shared.Combat.Hazards) are one Sector per slice, dangerous
	the moment it erupts; a player is hit once per wave. With a
	SlamAnimation set on the attack (Common/AttackAnimations, built so the
	fists land at Windup) it plays that instead of its code pose (arms,
	lean, Common/Stance).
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
local Effects = require(script.Parent.Parent.Juice.Effects)
local GroundSector = require(script.Parent.Common.GroundSector)
local HoldStill = require(script.Parent.Common.HoldStill)
local Impact = require(script.Parent.Common.Impact)
local Stance = require(script.Parent.Common.Stance)
local WindupGlow = require(script.Parent.Common.WindupGlow)
local WorldFilter = require(script.Parent.Parent.WorldFilter)

local FLAT = Vector3.new(1, 0, 1)
local UP = Vector3.yAxis

local get = EnemyAttacksConfig.Get

local Eruption = {}

------------------------------------------------------------------------
-- Server
------------------------------------------------------------------------

function Eruption.Validate(config, where: string)
	for _, field in { "TriggerRange", "Radius", "Slices", "SpikesPerSlice" } do
		if typeof(config[field]) ~= "number" or config[field] <= 0 then
			error(`{where}: an Eruption attack needs a {field}, above 0`)
		end
	end
	if config.Slices % 1 ~= 0 or config.Slices < 2 or config.SpikesPerSlice % 1 ~= 0 then
		error(`{where}: its Slices must be a whole number, at least 2, and SpikesPerSlice a whole number`)
	end
	if (config.Ticks or 1) > config.Slices then
		error(`{where}: it has more waves (Ticks) than Slices, so a wave would be empty`)
	end
	local telegraph = get(config, "TelegraphTime")
	if telegraph <= 0 or telegraph > config.Windup then
		error(`{where}: its TelegraphTime must be above 0 and fit in its Windup, or the first wave erupts unwarned`)
	end
	local raise, slam = get(config, "RaiseTime"), get(config, "SlamTime")
	if raise <= 0 or slam <= 0 or raise + slam > config.Windup then
		error(`{where}: its RaiseTime and SlamTime must be above 0 and fit in its Windup`)
	end
	-- Its pose holds through the waves plus HoldTime, then settles; clients
	-- draw INTERPOLATION_DELAY behind, and the next attack cuts it off.
	local pose = EnemiesConfig.HitWindow(config) + get(config, "HoldTime") + get(config, "SettleTime") + EncounterConfig.INTERPOLATION_DELAY
	if (config.Recovery or 0) < pose then
		error(`{where}: its Recovery must cover its waves, HoldTime, SettleTime and the drawing delay ({pose}s), or it walks off mid-slam`)
	end
	AttackAnimations.Check(config, { "SlamAnimation" }, where)
	AttackAssets.Check(config.AssetFolder, get(config, "SpikeAsset"), where)
end

function Eruption.Plan(enemy, config, context)
	for _, target in context.Targets do
		if ((target.Root.Position - enemy.Position) * FLAT).Magnitude <= config.TriggerRange then
			return {
				X = enemy.Position.X,
				Z = enemy.Position.Z,
				DirX = enemy.Facing.X,
				DirZ = enemy.Facing.Z,
				-- Radians the pattern is turned, so it can't be learned.
				Turn = math.random() * math.pi * 2,
			}
		end
	end
	return nil
end

-- Stands still through the whole eruption.
function Eruption.Step(enemy, attack)
	local plan = attack.Plan
	HoldStill(enemy, plan, plan.DirX, plan.DirZ)
end

------------------------------------------------------------------------
-- Both
------------------------------------------------------------------------

-- The wave slice `slice` erupts in, and when (server and render clocks).
local function waveOf(config, slice: number): number
	return (slice - 1) % (config.Ticks or 1) + 1
end

local function eruptsAt(attack, wave: number): number
	return attack.LandsAt + (wave - 1) * (attack.Config.TickInterval or 0)
end

-- The flat direction through the middle of slice `slice`.
local function sliceDirection(config, plan, slice: number): Vector3
	local angle = plan.Turn + (slice - 0.5) * (math.pi * 2 / config.Slices)
	return Vector3.new(math.cos(angle), 0, math.sin(angle))
end

function Eruption.Hazards(attack)
	local config, plan = attack.Config, attack.Plan
	local center = Vector3.new(plan.X, 0, plan.Z)
	local hazards = {}
	for slice = 1, config.Slices do
		local wave = waveOf(config, slice)
		local at = eruptsAt(attack, wave)
		hazards[slice] = {
			Shape = "Sector",
			Center = center,
			Direction = sliceDirection(config, plan, slice),
			Angle = 360 / config.Slices,
			Radius = config.Radius,
			From = at,
			To = at + CombatConfig.HAZARDS.INSTANT,
			Damage = config.Damage,
			Group = `Wave{wave}`,
			KnockFrom = center,
		}
	end
	return hazards
end

------------------------------------------------------------------------
-- Client
------------------------------------------------------------------------

-- One spike bursting up at `ground`, standing SpikeHold, then sinking away.
-- It outlives the attack.
local function raiseSpike(config, ground: Vector3)
	local spike = AttackAssets.Clone(config.AssetFolder, get(config, "SpikeAsset"))
	local scale = get(config, "SpikeScale") * (1 + (math.random() * 2 - 1) * get(config, "SpikeScaleJitter"))
	spike.Size *= scale
	local height = spike.Size.Y
	local final = CFrame.new(ground + UP * (height / 2 - get(config, "SpikeSink")))
		* CFrame.Angles(0, math.random() * math.pi * 2, 0)
	local buried = final - UP * height
	spike.CFrame = buried
	spike.Parent = WorldFilter.PropsFolder()
	TweenService:Create(spike, TweenInfo.new(get(config, "RiseTime"), Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		CFrame = final,
	}):Play()
	Effects.Burst(ground + UP, get(config, "DustColor"), get(config, "SpikeDustParticles"))

	local sink = get(config, "SinkTime")
	task.delay(get(config, "RiseTime") + get(config, "SpikeHold"), function()
		local info = TweenInfo.new(sink, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		TweenService:Create(spike, info, { CFrame = buried, Transparency = 1 }):Play()
		task.delay(sink, function()
			spike:Destroy()
		end)
	end)
end

-- Every slice of `wave` erupting: its spikes, scattered over the slice, and
-- one landing (sound, shake, dust) at the spike nearest the local player.
local function erupt(enemy, attack, wave: number)
	local config, plan = attack.Config, attack.Plan
	local center = Vector3.new(plan.X, 0, plan.Z)
	local half = math.pi / config.Slices * (1 - get(config, "SliceMargin"))
	local inner = get(config, "SpikeInnerRadius")
	local nearest, nearestDistance = nil, math.huge
	for slice = 1, config.Slices do
		if waveOf(config, slice) ~= wave then
			continue
		end
		local middle = plan.Turn + (slice - 0.5) * (math.pi * 2 / config.Slices)
		local count = config.SpikesPerSlice
		for spike = 1, count do
			-- Spread evenly from the inside out, each at a random angle in the slice.
			local band = (spike - 1 + math.random()) / count
			local distance = inner + (config.Radius - inner) * band
			local angle = middle + (math.random() * 2 - 1) * half
			local x = center.X + math.cos(angle) * distance
			local z = center.Z + math.sin(angle) * distance
			local ground = Vector3.new(x, enemy:GroundAt(x, z), z)
			raiseSpike(config, ground)
			local away = Impact.DistanceTo(ground)
			if away < nearestDistance then
				nearest, nearestDistance = ground, away
			end
		end
	end
	if nearest then
		Impact.Land(config, nearest)
	end
end

local function removeTelegraphs(state)
	for slice, sector in state.Sectors or {} do
		sector:Destroy()
		state.Sectors[slice] = nil
	end
end

-- Each slice's warning: lit TelegraphTime before its wave (by the server's
-- time), filling until it erupts, then gone.
local function telegraph(enemy, attack, now: number)
	local config, plan, state = attack.Config, attack.Plan, attack.State
	local window = get(config, "TelegraphTime")
	local apex = Vector3.new(plan.X, enemy:GroundAt(plan.X, plan.Z), plan.Z)
	for slice = 1, config.Slices do
		local at = eruptsAt(attack, waveOf(config, slice))
		local sector = state.Sectors[slice]
		if now >= at then
			if sector then
				sector:Destroy()
				state.Sectors[slice] = nil
			end
		elseif now >= at - window then
			if not sector and not state.Warned[slice] then
				state.Warned[slice] = true
				sector = GroundSector.new(config, apex, sliceDirection(config, plan, slice), config.Radius, 360 / config.Slices)
				state.Sectors[slice] = sector
			end
			if sector then
				sector:SetProgress((now - (at - window)) / window)
			end
		end
	end
end

function Eruption.Draw(enemy, attack, clock: number, now: number): (CFrame?, boolean)
	local config, state = attack.Config, attack.State
	local waves = config.Ticks or 1
	if not state.Sectors then
		state.Sectors = {}
		state.Warned = {}
		state.Erupted = 0
	end
	telegraph(enemy, attack, now)

	-- The spikes go by the clock the body is drawn at, so the first wave
	-- bursts up as the fists land.
	while state.Erupted < waves and clock >= eruptsAt(attack, state.Erupted + 1) do
		state.Erupted += 1
		erupt(enemy, attack, state.Erupted)
	end

	local glowing = WindupGlow.Update(enemy, attack, clock)
	if clock < attack.StartAt then
		return nil, false
	end
	local holdUntil = attack.LandsAt + EnemiesConfig.HitWindow(config) + get(config, "HoldTime")
	local settleTime = get(config, "SettleTime")
	local finished = clock >= holdUntil + settleTime and state.Erupted >= waves
	if state.Animated == nil then
		state.Animated = AttackAnimations.Available(enemy, config.SlamAnimation)
	end
	if state.Animated then
		AttackAnimations.Play(enemy, state, config.SlamAnimation, clock - attack.StartAt)
		return nil, finished and not glowing
	end
	if finished then
		Arms.Lower(state.Arms)
		return nil, not glowing
	end
	return Stance.Slam(enemy, attack, clock, holdUntil), false
end

function Eruption.Stop(enemy, attack)
	local state = attack.State
	removeTelegraphs(state)
	AttackAnimations.StopAll(enemy, state)
	Arms.Lower(state.Arms)
	WindupGlow.Stop(enemy)
end

return Eruption
