--[[
	Charge

	A boss charging down a lane: the Swampjaw's Gator Lunge (one charge) and
	the Thornstalker's Antler Rampage (Dashes charges in a row). It picks a
	member between MinDistance and MaxDistance, and a red strip
	(Common/GroundStrip) shoots out toward them, Overshoot studs past where
	they stand (kept inside the area). Through the wind-up it crouches, leans
	in and opens its jaws (Common/Jaw, if it has one); at Windup it charges
	down the strip in DashTime. Everyone it passes within HitWidth of the
	strip's middle is hit, once per charge, and thrown sideways out of the
	line.

	With Dashes above 1 it skids to a stop at the end of each charge, and
	turns for TurnTime while a new strip fills toward the member nearest it
	(at any distance), then charges again. Each further charge is picked on
	the server AimAhead before the one before it ends (Step returns it;
	Update takes it), so it reaches clients before its strip shows. At the
	end of the last charge it snaps its jaws shut and stays there.

	Its hazards (Shared.Combat.Hazards) are a circle HitWidth across moving
	down each charge's path through its dash, so every side places it
	alike; each charge is its own KnockGroup, so it can throw a player again.
	Running straight away doesn't help, the dash covers the strip; stepping
	off it does. Its look is in EnemyAttacksConfig.Kinds.Charge.

	With a TrailTime each charge leaves its line burning behind it (the
	Thunder Colossus's Static Charge, Moldmaw's Fungal Charge): TrailWidth
	wide, from the charge's start to the boss as it goes, hurting TrailDamage
	every TrailRehit seconds without a throw until TrailTime after the
	charge ends; three charges fence players in. Drawn as TrailAsset copies
	(Shared.Assets.BossAttacks.<AssetFolder>) laid along the line as the boss
	passes, fading at the end.

	With animations set on the attack (WindupAnimation, ChargeAnimation
	looped through each dash, SnapAnimation at the end, and TurnAnimation
	between dashes; Common/AttackAnimations) it plays those instead of its
	code pose (crouch, lean, jaw). With AnimatedJawOpen too, the jaw is held
	that many degrees open over the animations (Common/Jaw.Hold): opening
	through the wind-up, open through the charges, shut over SnapTime.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EncounterConfig = require(ReplicatedStorage.Shared.Configs.EncounterConfig)
local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local AttackAnimations = require(script.Parent.Common.AttackAnimations)
local AttackAssets = require(script.Parent.Common.AttackAssets)
local Effects = require(script.Parent.Parent.Juice.Effects)
local ease = require(script.Parent.Common.Ease)
local EnemyBrain = require(script.Parent.Parent.EnemyBrain)
local GroundStrip = require(script.Parent.Common.GroundStrip)
local Hazards = require(script.Parent.Parent.Hazards)
local Impact = require(script.Parent.Common.Impact)
local Jaw = require(script.Parent.Common.Jaw)
local JuiceDirector = require(script.Parent.Parent.Juice.JuiceDirector)
local Lean = require(script.Parent.Common.Lean)
local Spikes = require(script.Parent.Common.Spikes)
local WindupGlow = require(script.Parent.Common.WindupGlow)
local WorldFilter = require(script.Parent.Parent.WorldFilter)

local FLAT = Vector3.new(1, 0, 1)

local get = EnemyAttacksConfig.Get

local Charge = {}

-- One charge: from (X, Z) to (EndX, EndZ), along (DirX, DirZ).
type Leg = { X: number, Z: number, EndX: number, EndZ: number, DirX: number, DirZ: number }

local function dashesOf(config): number
	return config.Dashes or 1
end

-- Seconds from the end of one charge to the start of the next.
local function turnTimeOf(config): number
	return if dashesOf(config) > 1 then config.TurnTime else 0
end

-- Server times charge `index` starts and ends.
local function dashStart(attack, index: number): number
	local config = attack.Config
	return attack.LandsAt + (index - 1) * (config.DashTime + turnTimeOf(config))
end

local function dashEnd(attack, index: number): number
	return dashStart(attack, index) + attack.Config.DashTime
end

-- The charges known so far: the server's own list, or on a client the ones
-- its plan and Updates have brought. The first is the plan.
local function legsOf(attack): { Leg }
	if attack.State then
		attack.State.Legs = attack.State.Legs or { attack.Plan }
		return attack.State.Legs
	end
	attack.Legs = attack.Legs or { attack.Plan }
	return attack.Legs
end

------------------------------------------------------------------------
-- Server
------------------------------------------------------------------------

function Charge.Validate(config, where: string)
	for _, field in { "MinDistance", "MaxDistance", "Overshoot", "HitWidth", "DashTime" } do
		if typeof(config[field]) ~= "number" or config[field] < 0 then
			error(`{where}: a Charge attack needs a {field}, at least 0`)
		end
	end
	if config.MaxDistance <= config.MinDistance or config.DashTime <= 0 or config.HitWidth <= 0 then
		error(`{where}: its MaxDistance must be above its MinDistance, and DashTime and HitWidth above 0`)
	end
	local dashes = dashesOf(config)
	if typeof(dashes) ~= "number" or dashes < 1 or dashes % 1 ~= 0 then
		error(`{where}: its Dashes must be a whole number, at least 1`)
	end
	if dashes > 1 then
		-- Each further charge is picked AimAhead before the last one ends, and
		-- the server only looks every tick.
		local aimAhead = get(config, "AimAhead")
		if typeof(config.TurnTime) ~= "number" or config.TurnTime <= 0 then
			error(`{where}: with Dashes above 1 it needs a TurnTime above 0`)
		end
		if aimAhead < 1 / EncounterConfig.TICK_RATE or aimAhead >= config.DashTime then
			error(`{where}: its AimAhead must be at least one server tick and shorter than its DashTime`)
		end
	end
	local busy = dashes * config.DashTime + (dashes - 1) * turnTimeOf(config) + get(config, "SettleTime")
	if (config.Recovery or 0) < busy then
		error(`{where}: its Recovery must cover its dashes, the turns between them and its SettleTime ({busy}s)`)
	end
	AttackAnimations.Check(config, { "WindupAnimation", "ChargeAnimation", "SnapAnimation" }, where, true)
	AttackAnimations.Check(config, { "TurnAnimation" }, where)
	if config.TrailTime ~= nil then
		for _, field in { "TrailTime", "TrailWidth", "TrailDamage", "TrailRehit" } do
			if typeof(config[field]) ~= "number" or config[field] <= 0 then
				error(`{where}: a Charge with a TrailTime needs a {field}, above 0`)
			end
		end
		AttackAssets.Check(config.AssetFolder, get(config, "TrailAsset"), where)
	end
end

-- A charge from `from` toward `toward`, Overshoot past it, kept in the area.
-- `fallback` is the way it goes when `toward` is right on top of it.
local function legToward(config, from: Vector3, toward: Vector3, fallback: Vector3, bounds): Leg
	local offset = (toward - from) * FLAT
	local direction = if offset.Magnitude > 0.5 then offset.Unit else fallback
	local length = math.max(offset.Magnitude + config.Overshoot, config.MinDistance)
	local finish = EnemyBrain.ClampToBounds(from + direction * length, bounds)
	-- Clamping slides the end along the wall, so the strip is drawn along the
	-- path it really runs.
	local path = (finish - from) * FLAT
	if path.Magnitude > 0.5 then
		direction = path.Unit
	end
	return { X = from.X, Z = from.Z, EndX = finish.X, EndZ = finish.Z, DirX = direction.X, DirZ = direction.Z }
end

function Charge.Plan(enemy, config, context)
	local chosen, chosenDistance = nil, math.huge
	for _, target in context.Targets do
		local distance = ((target.Root.Position - enemy.Position) * FLAT).Magnitude
		if distance >= config.MinDistance and distance <= config.MaxDistance and distance < chosenDistance then
			chosen, chosenDistance = target, distance
		end
	end
	if not chosen then
		return nil
	end
	return legToward(config, enemy.Position, chosen.Root.Position, enemy.Facing, context.Bounds)
end

-- Where the charge is at server time `t`, flat: at the start of the next
-- charge while it waits for it, at the end of the last one known after.
local function positionAt(attack, t: number): Vector3
	local legs = legsOf(attack)
	local index = 1
	while index < #legs and t > dashEnd(attack, index) do
		index += 1
	end
	local leg = legs[index]
	local alpha = math.clamp((t - dashStart(attack, index)) / attack.Config.DashTime, 0, 1)
	return Vector3.new(leg.X + (leg.EndX - leg.X) * alpha, 0, leg.Z + (leg.EndZ - leg.Z) * alpha)
end

-- The charge it's on or about to start at server time `t`: the latest known
-- one whose turn (or wind-up) has begun.
local function legAt(attack, t: number): Leg
	local legs = legsOf(attack)
	local current = legs[1]
	for index = 2, #legs do
		if t >= dashEnd(attack, index - 1) then
			current = legs[index]
		end
	end
	return current
end

-- Picks each further charge AimAhead before the one before it ends: from
-- that one's end toward the member nearest it. Returns it for the party:
-- { Index, Leg }.
local function chooseNextLeg(enemy, attack, now: number, context)
	local config = attack.Config
	local legs = legsOf(attack)
	local index = #legs + 1
	if index > dashesOf(config) or now < dashEnd(attack, index - 1) - get(config, "AimAhead") then
		return nil
	end
	local last = legs[#legs]
	local from = Vector3.new(last.EndX, enemy.Position.Y, last.EndZ)
	local chosen, chosenDistance = nil, math.huge
	for _, target in context.Targets do
		local distance = ((target.Root.Position - from) * FLAT).Magnitude
		if distance < chosenDistance then
			chosen, chosenDistance = target, distance
		end
	end
	if not chosen then
		-- Nobody left to chase: it stops here.
		attack.Legs = legs
		return nil
	end
	local leg = legToward(config, from, chosen.Root.Position, Vector3.new(last.DirX, 0, last.DirZ), context.Bounds)
	table.insert(legs, leg)
	return { Index = index, Leg = leg }
end

-- Faces the charge it's on (turning to the next as its strip appears), stands
-- at the start through the wind-up, runs down each one, and stays at the end.
function Charge.Step(enemy, attack, now: number, context)
	local update = chooseNextLeg(enemy, attack, now, context)
	local leg = legAt(attack, now)
	enemy.Facing = Vector3.new(leg.DirX, 0, leg.DirZ)
	local at = positionAt(attack, now)
	enemy.Position = Vector3.new(at.X, enemy.Position.Y, at.Z)
	return update
end

-- Throws a hit player sideways out of `leg`'s line, never back through the
-- boss.
local function sideways(leg: Leg): (Vector3) -> Vector3
	return Hazards.Sideways(Vector3.new(leg.X, 0, leg.Z), Vector3.new(leg.DirX, 0, leg.DirZ))
end

------------------------------------------------------------------------
-- Both
------------------------------------------------------------------------

function Charge.Hazards(attack)
	local config = attack.Config
	local hazards = {}
	for index, leg in legsOf(attack) do
		local from, to = dashStart(attack, index), dashEnd(attack, index)
		hazards[index] = {
			Shape = "Circle",
			Center = function(t: number): Vector3
				local alpha = math.clamp((t - from) / config.DashTime, 0, 1)
				return Vector3.new(leg.X + (leg.EndX - leg.X) * alpha, 0, leg.Z + (leg.EndZ - leg.Z) * alpha)
			end,
			Radius = config.HitWidth / 2,
			From = from,
			To = to,
			Damage = config.Damage,
			KnockGroup = `Dash{index}`,
			KnockFrom = sideways(leg),
		}
	end
	-- The burning trails, after the charges' own hazards so neither's
	-- indexes move as legs arrive.
	if config.TrailTime then
		for index, leg in legsOf(attack) do
			local from = dashStart(attack, index)
			local start = Vector3.new(leg.X, 0, leg.Z)
			local finish = Vector3.new(leg.EndX, 0, leg.EndZ)
			local direction = finish - start
			local full = math.max(direction.Magnitude, 0.01)
			direction = if direction.Magnitude > 0.01 then direction.Unit else Vector3.zAxis
			local function burnt(t: number): number
				return math.max(full * math.clamp((t - from) / config.DashTime, 0, 1), 0.01)
			end
			hazards[dashesOf(config) + index] = {
				Shape = "Box",
				Center = function(t: number): Vector3
					return start + direction * (burnt(t) / 2)
				end,
				Direction = direction,
				Length = burnt,
				Width = config.TrailWidth,
				From = from,
				To = dashEnd(attack, index) + config.TrailTime,
				Damage = config.TrailDamage,
				Rehit = config.TrailRehit,
				Knock = false,
				Group = `Trail{index}`,
			}
		end
	end
	return hazards
end

------------------------------------------------------------------------
-- Client
------------------------------------------------------------------------

function Charge.Update(_enemy, attack, update)
	if typeof(update) ~= "table" or typeof(update.Index) ~= "number" or typeof(update.Leg) ~= "table" then
		return
	end
	local legs = legsOf(attack)
	-- Charges come in order; a late or repeated one is dropped.
	if update.Index == #legs + 1 then
		table.insert(legs, update.Leg)
	end
end

local function removeStrips(state)
	for index, strip in state.Strips or {} do
		strip:Destroy()
		state.Strips[index] = nil
	end
end

-- The end of a charge: a burst at its head, a sound and a shake. The last
-- one snaps its jaws (SnapSound); one it turns from skids (SkidSound).
local function finishDash(enemy, config, last: boolean)
	local head = enemy.Model:FindFirstChild("Head")
	local at = if head and head:IsA("BasePart") then head.Position else enemy.Root.Position
	Effects.Burst(at, get(config, "DustColor"), get(config, "SnapParticles"))
	local range = get(config, "ImpactRange")
	local distance = Impact.DistanceTo(at)
	if distance < range then
		JuiceDirector.PlaySound(if last then get(config, "SnapSound") else get(config, "SkidSound") or get(config, "SnapSound"), 0.05)
		JuiceDirector.Shake(get(config, "SnapShake") * (1 - distance / range))
	end
end

-- Each charge's strip, by the server's time: it appears as that charge's
-- wind-up or turn starts, fills until the charge starts, and is gone once
-- the charge is over.
local function drawStrips(enemy, attack, now: number)
	local config, state = attack.Config, attack.State
	state.Strips = state.Strips or {}
	state.Stripped = state.Stripped or {}
	for index, leg in legsOf(attack) do
		local shownAt = if index == 1 then attack.StartAt else dashEnd(attack, index - 1)
		local strip = state.Strips[index]
		if now >= dashEnd(attack, index) then
			if strip then
				strip:Destroy()
				state.Strips[index] = nil
			end
		elseif now >= shownAt then
			if not strip and not state.Stripped[index] then
				state.Stripped[index] = true
				local start = Vector3.new(leg.X, enemy:GroundAt(leg.X, leg.Z), leg.Z)
				local length = math.max(((Vector3.new(leg.EndX, 0, leg.EndZ) - start) * FLAT).Magnitude, 1)
				strip = GroundStrip.new(config, start, Vector3.new(leg.DirX, 0, leg.DirZ), length, config.HitWidth)
				state.Strips[index] = strip
				if Impact.DistanceTo(start) < get(config, "ImpactRange") then
					JuiceDirector.PlaySound(get(config, "WindupSound"), 0.05)
				end
			end
			if strip then
				strip:SetProgress((now - shownAt) / math.max(dashStart(attack, index) - shownAt, 0.01))
			end
		end
	end
end

-- With a TrailTime: TrailAsset copies laid end to end along each charge as
-- the boss passes, each burning until TrailTime after its charge ends, then
-- sinking away. They outlive the attack.
local function layTrail(enemy, attack, clock: number)
	local config, state = attack.Config, attack.State
	state.Laid = state.Laid or {}
	local template = AttackAssets.Find(config.AssetFolder, get(config, "TrailAsset")) :: BasePart
	local span = template.Size.X * get(config, "TrailScale")
	for index, leg in legsOf(attack) do
		local start = Vector3.new(leg.X, 0, leg.Z)
		local offset = Vector3.new(leg.EndX, 0, leg.EndZ) - start
		local full = offset.Magnitude
		if full < 0.01 then
			continue
		end
		local direction = offset.Unit
		local reached = full * math.clamp((clock - dashStart(attack, index)) / config.DashTime, 0, 1)
		local laid = state.Laid[index] or 0
		while (laid + 1) * span <= reached + span / 2 and laid * span < full do
			laid += 1
			local middle = start + direction * ((laid - 0.5) * span)
			local part = AttackAssets.Clone(config.AssetFolder, get(config, "TrailAsset"))
			part.Size *= get(config, "TrailScale")
			local at = Vector3.new(middle.X, enemy:GroundAt(middle.X, middle.Z) + part.Size.Y / 2, middle.Z)
			-- Its length (X) along the charge.
			part.CFrame = CFrame.lookAt(at, at + direction:Cross(Vector3.yAxis))
			part.Parent = WorldFilter.PropsFolder()
			task.delay(math.max(dashEnd(attack, index) + config.TrailTime - clock, 0), function()
				Spikes.Sink(config, part)
			end)
		end
		state.Laid[index] = laid
	end
end

-- What it's doing at `clock`: "Windup", "Dash" or "Turn" (with the charge's
-- index; a Turn's is the charge it turns from), or "Done" after the last.
local function phaseAt(attack, clock: number): (string, number)
	if clock < attack.LandsAt then
		return "Windup", 1
	end
	local legs = legsOf(attack)
	for index = 1, #legs do
		if clock < dashEnd(attack, index) then
			return "Dash", index
		end
		local more = index < dashesOf(attack.Config)
		if more and clock < dashStart(attack, index + 1) then
			return "Turn", index
		end
	end
	-- Past the last charge known: the last one, or a turn into one that
	-- hasn't arrived yet (or never will: nobody left to chase).
	return "Done", #legs
end

-- With its own animations, plays the one for the phase it just entered,
-- from the top, stopping the last phase's.
local function animate(enemy, attack, phase: string, index: number, clock: number)
	local config, state = attack.Config, attack.State
	local key = `{phase}{index}`
	local name = if phase == "Windup" then config.WindupAnimation
		elseif phase == "Dash" then config.ChargeAnimation
		elseif phase == "Turn" then config.TurnAnimation or config.WindupAnimation
		else config.SnapAnimation
	if state.AnimationKey ~= key then
		AttackAnimations.Restart(enemy, state, state.AnimationName, get(config, "AnimationBlend"))
		state.AnimationKey, state.AnimationName = key, name
	end
	local since = if phase == "Windup" then attack.StartAt
		elseif phase == "Dash" then dashStart(attack, index)
		else dashEnd(attack, index)
	AttackAnimations.Play(enemy, state, name, clock - since, phase == "Dash")
end

function Charge.Draw(enemy, attack, clock: number, now: number): (CFrame?, boolean)
	local config, state = attack.Config, attack.State
	drawStrips(enemy, attack, now)

	local glowing = WindupGlow.Update(enemy, attack, clock)
	if clock < attack.StartAt then
		return nil, false
	end
	local phase, index = phaseAt(attack, clock)

	-- The end of each charge, on the clock the body is drawn at.
	state.Finished = state.Finished or 0
	while state.Finished < #legsOf(attack) and clock >= dashEnd(attack, state.Finished + 1) do
		state.Finished += 1
		finishDash(enemy, config, state.Finished >= dashesOf(config))
	end
	if config.TrailTime then
		layTrail(enemy, attack, clock)
	end
	if phase == "Dash" and clock - (state.TrailAt or 0) >= get(config, "TrailInterval") then
		-- Dirt kicked up behind it.
		state.TrailAt = clock
		Effects.Burst(enemy.Root.Position - Vector3.new(0, enemy.HipHeight, 0), get(config, "DustColor"), get(config, "TrailParticles"))
	end

	local settled = phase == "Done" and clock >= dashEnd(attack, index) + get(config, "SettleTime")
	if state.Animated == nil then
		state.Animated = AttackAnimations.Available(enemy, config.WindupAnimation)
	end
	if state.Animated then
		animate(enemy, attack, phase, index, clock)
		local animatedJaw = config.AnimatedJawOpen
		if animatedJaw then
			-- Opens through the wind-up, held open through the charges, snapped
			-- shut at the end, whatever the animations do with the jaw.
			local amount = if phase == "Done" then 1 - math.clamp((clock - dashEnd(attack, index)) / get(config, "SnapTime"), 0, 1)
				elseif phase == "Windup" then math.clamp((clock - attack.StartAt) / config.Windup, 0, 1)
				else 1
			Jaw.Hold(enemy.Model, config, state, animatedJaw * amount)
		end
		return nil, settled and not glowing
	end

	-- The code pose: crouched with jaws open through the wind-up and each
	-- turn, tipped into each charge, straightening up after the last.
	local jawOpen = get(config, "JawOpen")
	local crouch, crouchLean, dashLean = get(config, "CrouchDepth"), get(config, "CrouchLean"), get(config, "DashLean")
	if phase == "Windup" or phase == "Turn" then
		local from = if phase == "Windup" then attack.StartAt else dashEnd(attack, index)
		local to = if phase == "Windup" then attack.LandsAt else dashStart(attack, index + 1)
		local alpha = ease((clock - from) / math.max(to - from, 0.01), Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		Jaw.Set(enemy.Model, config, state, jawOpen * alpha)
		return Lean.Pose(enemy, 0, crouchLean * alpha) * CFrame.new(0, -crouch * alpha, 0), false
	elseif phase == "Dash" then
		Jaw.Set(enemy.Model, config, state, jawOpen)
		return Lean.Pose(enemy, 0, dashLean) * CFrame.new(0, -crouch, 0), false
	end
	local finish = dashEnd(attack, index)
	local shut = math.clamp((clock - finish) / get(config, "SnapTime"), 0, 1)
	Jaw.Set(enemy.Model, config, state, jawOpen * (1 - shut))
	local settle = ease((clock - finish) / get(config, "SettleTime"), Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	if settle >= 1 then
		Jaw.Close(state)
		return nil, not glowing
	end
	return Lean.Pose(enemy, 0, dashLean * (1 - settle)) * CFrame.new(0, -crouch * (1 - settle), 0), false
end

function Charge.Stop(enemy, attack)
	removeStrips(attack.State)
	Jaw.Release(attack.State)
	AttackAnimations.StopAll(enemy, attack.State)
	Jaw.Close(attack.State)
	WindupGlow.Stop(enemy)
end

return Charge
