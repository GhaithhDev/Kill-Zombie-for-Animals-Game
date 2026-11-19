--[[
	Grab

	A zombie lunging to grab the nearest member within Range of its edge. A
	short red strip (Common/GroundStrip) shows its reach while it raises both
	arms (Common/Arms) and leans back; at Windup it lunges along it, and the
	first player in the strip (HitWidth wide, Range plus its Radius long;
	Victims 1) is caught: hurt for Damage and pulled into its arms (its
	Knockback with Pull, stopping StopShort studs in front of it).

	Held, the player can't move, jump or attack (Shared.Combat.GrabHold) and
	is squeezed for HoldDamage every HoldInterval (a hazard on that player
	Only). They break free by mashing (Presses presses fill the bar,
	GrabEscapeController): their client sends Combat.BreakFree and pushes
	them out (EscapePush). Otherwise it lets go HoldTime after Windup. Either
	way it stumbles back for StumbleTime. With nobody caught it stands empty
	handed for MissRecovery. Killing or freezing it lets go at once.

	One grab at a time: a held player can't be grabbed by another zombie,
	nor for ImmuneTime seconds after being let go (the server keeps it in
	the player's IMMUNE_ATTRIBUTE, a server time the catch's hazard skips).

	Who's caught: the caught player's own client knows the moment its judge
	calls the hit; the server tells everyone else (Step's update, as Lash
	does), and when it let go. Its look is in EnemyAttacksConfig.Kinds.Grab.

	With ReachAnimation, HoldAnimation and ReleaseAnimation set (all or none,
	Common/AttackAnimations) it acts them out: reaching from the attack's
	start through the lunge, the hold looping while it has someone, the
	release from the moment it lets go. Without them the code poses the arms
	(Common/Arms) and leans the body.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)
local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

local Net = require(ReplicatedStorage.Shared.Packages.Net)

local AttackAnimations = require(script.Parent.Common.AttackAnimations)
local Arms = require(script.Parent.Common.Arms)
local ease = require(script.Parent.Common.Ease)
local GrabHold = require(script.Parent.Parent.GrabHold)
local GroundStrip = require(script.Parent.Common.GroundStrip)
local HazardJudge = require(script.Parent.Parent.Hazards.Judge)
local HoldStill = require(script.Parent.Common.HoldStill)
local Impact = require(script.Parent.Common.Impact)
local JuiceDirector = require(script.Parent.Parent.Juice.JuiceDirector)
local Lean = require(script.Parent.Common.Lean)
local WindupGlow = require(script.Parent.Common.WindupGlow)

local FLAT = Vector3.new(1, 0, 1)
-- The group its catch hits under, which is also the key the caught
-- player's own judge keeps it under.
local GROUP = "Grab"
-- The Player attribute (server time) until which no grab can catch them.
local IMMUNE_ATTRIBUTE = "GrabImmuneUntil"
-- The group the squeeze on the held player hits under.
local SQUEEZE_GROUP = "Squeeze"

local get = EnemyAttacksConfig.Get

type Config = { [string]: any }

local Grab = {}

------------------------------------------------------------------------
-- Server
------------------------------------------------------------------------

function Grab.Validate(config: Config, where: string)
	for _, field in { "Range", "HitWidth", "HoldTime", "HoldDamage", "HoldInterval", "Presses", "StumbleTime", "MissRecovery" } do
		if typeof(config[field]) ~= "number" or config[field] <= 0 then
			error(`{where}: a Grab attack needs a {field}, above 0`)
		end
	end
	local knockback = config.Knockback
	if typeof(knockback) ~= "table" or not knockback.Pull then
		error(`{where}: a Grab attack needs a Knockback with Pull (it pulls the caught player in)`)
	end
	if (config.Recovery or 0) < config.HoldTime + config.StumbleTime then
		error(`{where}: its Recovery must cover HoldTime and StumbleTime ({config.HoldTime + config.StumbleTime}s)`)
	end
	if config.MissRecovery > config.Recovery then
		error(`{where}: its MissRecovery can't be longer than its Recovery`)
	end
	AttackAnimations.Check(config, { "ReachAnimation", "HoldAnimation", "ReleaseAnimation" }, where, true)
end

function Grab.Plan(enemy, config: Config, context)
	local edge = enemy.Config.Radius or 0
	local nearest, nearestGap = nil, config.Range
	for _, target in context.Targets do
		local gap = ((target.Root.Position - enemy.Position) * FLAT).Magnitude - edge
		if gap <= nearestGap then
			nearest, nearestGap = target, gap
		end
	end
	if not nearest then
		return nil
	end
	local offset = (nearest.Root.Position - enemy.Position) * FLAT
	local facing = if offset.Magnitude > 0.01 then offset.Unit else enemy.Facing
	return { X = enemy.Position.X, Z = enemy.Position.Z, FaceX = facing.X, FaceZ = facing.Z, Reach = config.Range + edge }
end

-- No grab catches the player with `userId` until server time `untilTime`.
local function makeImmune(userId: number, untilTime: number)
	local player = Players:GetPlayerByUserId(userId)
	if player then
		player:SetAttribute(IMMUNE_ATTRIBUTE, untilTime)
	end
end

-- Lets go: from now it stumbles back for StumbleTime, and whoever it held
-- can't be grabbed again for ImmuneTime.
local function letGo(attack, now: number)
	attack.ReleasedAt = now
	attack.EndsAt = math.min(attack.EndsAt, now + attack.Config.StumbleTime)
	-- A squeeze the server found just before and was still waiting to
	-- confirm (HazardJudge's pending clear hits) doesn't land after it.
	for key in attack.JudgePending or {} do
		if string.sub(key, -#SQUEEZE_GROUP - 1) == ":" .. SQUEEZE_GROUP then
			attack.JudgePending[key] = nil
		end
	end
	if attack.CaughtUserId then
		makeImmune(attack.CaughtUserId, now + get(attack.Config, "ImmuneTime"))
	end
end

-- Stands still facing where it grabbed; tells the party who it caught, and
-- when it let go (time out, or the player broke free: Release). With nobody
-- caught it gives up after MissRecovery.
function Grab.Step(enemy, attack, now: number, context)
	local config, plan = attack.Config, attack.Plan
	HoldStill(enemy, plan, plan.FaceX, plan.FaceZ)
	if now < attack.LandsAt then
		return nil
	end
	if not attack.CaughtUserId then
		for userId in HazardJudge.VictimsOf(attack, Grab.Hazards(attack)[1], 1) do
			attack.CaughtUserId = userId
			-- Held, then a while after: no other grab takes them meanwhile.
			makeImmune(userId, attack.LandsAt + config.HoldTime + get(config, "ImmuneTime"))
			-- A catch whose report came in after it gave up holds on after all.
			attack.Missed = false
			attack.EndsAt = attack.LandsAt + config.HoldTime + config.StumbleTime
			return { Caught = userId }
		end
		if not attack.Missed and now >= attack.LandsAt + config.MissRecovery * get(config, "MissWaitShare") then
			attack.Missed = true
			attack.EndsAt = math.min(attack.EndsAt, attack.LandsAt + config.MissRecovery)
		end
		return nil
	end
	-- Time's up, or the one it holds died or left the area.
	local stillHere = false
	for _, target in context.Targets do
		if target.Player.UserId == attack.CaughtUserId then
			stillHere = true
			break
		end
	end
	if not attack.ReleasedAt and (now >= attack.LandsAt + config.HoldTime or not stillHere) then
		letGo(attack, now)
	end
	if attack.ReleasedAt and not attack.ReleaseSent then
		attack.ReleaseSent = true
		return { Released = attack.ReleasedAt }
	end
	return nil
end

-- The caught player broke free (Combat.BreakFree). Not sooner than its
-- Presses could be pressed at MaxPressRate, so a client can't skip the mash.
function Grab.Release(_enemy, attack, player: Player, now: number): boolean
	if attack.CaughtUserId ~= player.UserId or attack.ReleasedAt then
		return false
	end
	local config = attack.Config
	if now < attack.LandsAt + config.Presses / get(config, "MaxPressRate") then
		return false
	end
	letGo(attack, now)
	return true
end

------------------------------------------------------------------------
-- Both
------------------------------------------------------------------------

-- Who it holds (a UserId) and when it let go, as this side knows them.
local function holdOf(attack): (number?, number?)
	if attack.State then
		local state = attack.State
		local caught = state.CaughtUserId
		if not caught and state.JudgeHits and state.JudgeHits[GROUP] then
			caught = Players.LocalPlayer.UserId
		end
		return caught, state.ReleasedAt
	end
	return attack.CaughtUserId, attack.ReleasedAt
end

-- [1] the grab: a strip from its middle along its reach, catching one
-- player; [2] the squeeze on the one it holds.
function Grab.Hazards(attack)
	local config, plan = attack.Config, attack.Plan
	local start = Vector3.new(plan.X, 0, plan.Z)
	local direction = Vector3.new(plan.FaceX, 0, plan.FaceZ)
	local caught, releasedAt = holdOf(attack)
	local holdEnds = attack.LandsAt + config.HoldTime
	-- A local player already held (by another zombie) can't be caught: the
	-- server's word (Immune) may not have arrived yet.
	local heldHere = attack.State ~= nil and GrabHold.IsHeld() and not caught
	return {
		{
			Shape = "Box",
			Center = start + direction * (plan.Reach / 2),
			Direction = direction,
			Length = plan.Reach,
			Width = config.HitWidth,
			From = attack.LandsAt,
			To = attack.LandsAt + CombatConfig.HAZARDS.INSTANT,
			Damage = config.Damage,
			Group = GROUP,
			Victims = 1,
			Immune = IMMUNE_ATTRIBUTE,
			Only = if heldHere then -1 else nil,
			ClaimOrder = function(position: Vector3): number
				return ((position - start) * FLAT):Dot(direction)
			end,
			KnockFrom = start,
		},
		{
			Shape = "Circle",
			Center = start + direction * config.Knockback.StopShort,
			Radius = get(config, "SqueezeRadius"),
			From = attack.LandsAt + config.HoldInterval,
			To = if releasedAt then math.min(releasedAt, holdEnds) else holdEnds,
			Damage = config.HoldDamage,
			Rehit = config.HoldInterval,
			Knock = false,
			Only = caught or -1,
			Group = SQUEEZE_GROUP,
		},
	}
end

------------------------------------------------------------------------
-- Client
------------------------------------------------------------------------

local function caughtLocally(state): boolean
	return state.JudgeHits ~= nil and state.JudgeHits[GROUP] ~= nil
end

-- The local player broke free: pushed out of its arms, and the server told.
local function escape(enemy, attack)
	local state = attack.State
	state.ReleasedAt = state.Clock
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		local away = (root.Position - enemy.RenderPosition) * FLAT
		away = if away.Magnitude > 0.01 then away.Unit else -root.CFrame.LookVector
		local push = get(attack.Config, "EscapePush")
		root.AssemblyLinearVelocity = away * push + Vector3.yAxis * get(attack.Config, "EscapeHop")
	end
	JuiceDirector.PlaySound(get(attack.Config, "EscapeSound"))
	Net:RemoteEvent(RemoteConfig.Combat.BreakFree.Name):FireServer(enemy.EncounterId, enemy.Id, attack.StartAt)
end

function Grab.Update(_enemy, attack, update)
	if typeof(update) ~= "table" then
		return
	end
	local state = attack.State
	if typeof(update.Caught) == "number" then
		state.CaughtUserId = update.Caught
		-- This client thought it was caught, but the server caught someone else.
		if update.Caught ~= Players.LocalPlayer.UserId then
			GrabHold.End(attack)
		end
	end
	if typeof(update.Released) == "number" and not state.ReleasedAt then
		state.ReleasedAt = update.Released
		GrabHold.End(attack)
	end
end

-- The zombie's pose: arms coming up and leaning back through the wind-up,
-- lunging in at Windup, shaking its catch, stumbling back on letting go.
-- Animated, only the body's shove is left to the code (no lean or arms).
local function pose(enemy, attack, clock: number, caught: boolean): (CFrame?, number)
	local config, state = attack.Config, attack.State
	local raise = get(config, "ArmsForward")
	local leans = if state.Animated then 0 else 1
	if clock < attack.LandsAt then
		local alpha = ease((clock - attack.StartAt) / math.max(attack.LandsAt - attack.StartAt, 0.01), Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
		return Lean.Pose(enemy, 0, -get(config, "WindupLean") * alpha * leans), raise * alpha
	end
	local released = state.ReleasedAt
	if released and clock >= released then
		local alpha = math.clamp((clock - released) / config.StumbleTime, 0, 1)
		local back = math.sin(alpha * math.pi)
		return Lean.Pose(enemy, -get(config, "StumbleDistance") * back, -get(config, "StumbleLean") * back * leans), raise * (1 - alpha)
	end
	local lunge = math.clamp((clock - attack.LandsAt) / get(config, "LungeTime"), 0, 1)
	local shove = get(config, "LungeDistance") * math.sin(lunge * math.pi / 2)
	if caught then
		-- Shaking its catch.
		local wobble = math.sin(clock * get(config, "ShakeSpeed")) * get(config, "ShakeLean")
		return Lean.Pose(enemy, shove, (get(config, "HoldLean") + wobble) * leans), raise
	end
	return Lean.Pose(enemy, shove * (1 - lunge), 0), raise * (1 - lunge)
end

-- The animations, when it has them: reaching, holding (looped) or letting go.
local function animate(enemy, attack, clock: number, holding: boolean)
	local config, state = attack.Config, attack.State
	local released = state.ReleasedAt
	if released and clock >= released then
		AttackAnimations.Halt(enemy, state, config.HoldAnimation, get(config, "AnimationBlend"))
		AttackAnimations.Play(enemy, state, config.ReleaseAnimation, clock - released)
	elseif holding and clock >= attack.LandsAt then
		if not state.ReachHalted then
			state.ReachHalted = true
			AttackAnimations.Halt(enemy, state, config.ReachAnimation, get(config, "AnimationBlend"))
		end
		AttackAnimations.Play(enemy, state, config.HoldAnimation, 0, true)
	else
		AttackAnimations.Play(enemy, state, config.ReachAnimation, clock - attack.StartAt)
	end
end

function Grab.Draw(enemy, attack, clock: number, now: number): (CFrame?, boolean)
	local config, plan, state = attack.Config, attack.Plan, attack.State
	state.Clock = clock
	local direction = Vector3.new(plan.FaceX, 0, plan.FaceZ)
	if not state.Telegraphed then
		state.Telegraphed = true
		local start = Vector3.new(plan.X, enemy:GroundAt(plan.X, plan.Z), plan.Z)
		state.Strip = GroundStrip.new(config, start, direction, plan.Reach, config.HitWidth)
	end
	if state.Strip then
		if now >= attack.LandsAt then
			state.Strip:Destroy()
			state.Strip = nil
		else
			state.Strip:SetProgress((now - attack.StartAt) / math.max(attack.LandsAt - attack.StartAt, 0.01))
		end
	end

	local holdEnds = attack.LandsAt + config.HoldTime
	-- The server's word wins: it may have judged the catch itself (no report
	-- in time), or named someone else first.
	local localId = Players.LocalPlayer.UserId
	local mine = if state.CaughtUserId then state.CaughtUserId == localId else caughtLocally(state)
	local caught = mine or state.CaughtUserId ~= nil
	-- The local player was just caught: held until they break free or it
	-- lets go.
	if mine and not state.HoldBegun then
		state.HoldBegun = true
		if Impact.DistanceTo(enemy.RenderPosition) < get(config, "ImpactRange") then
			JuiceDirector.PlaySound(get(config, "CatchSound"))
		end
		GrabHold.Begin(attack, math.max(holdEnds - clock, 0), config.Presses, function()
			escape(enemy, attack)
		end)
	end
	if mine and clock >= holdEnds then
		GrabHold.End(attack)
	end

	WindupGlow.Update(enemy, attack, clock)
	if clock < attack.StartAt or not enemy.Model then
		return nil, false
	end
	if state.Animated == nil then
		state.Animated = AttackAnimations.Available(enemy, config.ReachAnimation)
	end
	local offset, raise = pose(enemy, attack, clock, caught and not state.ReleasedAt)
	if state.Animated then
		animate(enemy, attack, clock, caught)
	else
		state.Lifted = Arms.Pose(enemy.Model, state.Lifted, raise, get(config, "ArmsIn"), if raise > 0 then 1 else 0)
	end

	local finished
	if state.ReleasedAt then
		finished = clock >= state.ReleasedAt + config.StumbleTime
	elseif caught then
		finished = clock >= holdEnds + config.StumbleTime
	else
		finished = clock >= attack.LandsAt + config.MissRecovery
	end
	return offset, finished
end

function Grab.Stop(enemy, attack)
	local state = attack.State
	if state.Strip then
		state.Strip:Destroy()
		state.Strip = nil
	end
	Arms.Lower(state.Lifted)
	state.Lifted = nil
	AttackAnimations.StopAll(enemy, state)
	WindupGlow.Stop(enemy)
	-- Dead, frozen or done: whoever it held is free.
	GrabHold.End(attack)
end

return Grab
