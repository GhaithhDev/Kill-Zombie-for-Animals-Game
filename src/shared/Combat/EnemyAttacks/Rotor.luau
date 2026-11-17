--[[
	Rotor

	Lines of lightning sweeping round the boss for the rest of the fight: the
	Thunder Colossus's Eye of the Storm (its phase 2). It slams the ground
	(Common/Stance, or its SummonAnimation) and at Windup Lines lines start
	turning round it at Speed degrees a second, from InnerRadius to Length
	studs out, evenly spaced, from a random angle and either way round.
	Each leaves the ground behind it electrified for TrailAngle degrees.
	Keep running ahead of it.

	It's Persistent: it keeps turning after the attack ends, following the
	boss, until it dies. Its hazards (Shared.Combat.Hazards) are one turning
	Sector per line, from its leading edge (LeadAngle ahead) back over its
	trail, hitting every Rehit seconds without throwing.

	Drawn as SegmentAsset copies tiled along each line (Shared.Assets.
	BossAttacks.<AssetFolder>), TrailGhosts fading copies spread over the
	trail, a lightning strike (Common/Spikes.Bolt) on a line every
	BoltInterval and a hum (LoopSound) for a local player in ImpactRange
	(stopping only beyond ImpactRange + HumStopMargin, so it doesn't stutter
	at the edge). A client that isn't standing in the fight's area, or whose
	camera is beyond DrawDistance, doesn't draw it at all: every party member
	draws every party fight, and its parts move every frame. Its hazard
	starts at the boss (InnerRadius is only where the lines are drawn from).
	Its look is in EnemyAttacksConfig.Kinds.Rotor.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EncounterConfig = require(ReplicatedStorage.Shared.Configs.EncounterConfig)
local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local Arms = require(script.Parent.Common.Arms)
local AttackAnimations = require(script.Parent.Common.AttackAnimations)
local AttackAssets = require(script.Parent.Common.AttackAssets)
local HoldStill = require(script.Parent.Common.HoldStill)
local Impact = require(script.Parent.Common.Impact)
local InArea = require(script.Parent.Common.InArea)
local JuiceDirector = require(script.Parent.Parent.Juice.JuiceDirector)
local Spikes = require(script.Parent.Common.Spikes)
local Stance = require(script.Parent.Common.Stance)
local WindupGlow = require(script.Parent.Common.WindupGlow)
local WorldFilter = require(script.Parent.Parent.WorldFilter)

local FLAT = Vector3.new(1, 0, 1)
local UP = Vector3.yAxis
local DELAY = EncounterConfig.INTERPOLATION_DELAY

local get = EnemyAttacksConfig.Get

type Config = { [string]: any }

local Rotor = {}

Rotor.Persistent = true

------------------------------------------------------------------------
-- Server
------------------------------------------------------------------------

function Rotor.Validate(config: Config, where: string)
	for _, field in { "Lines", "Length", "Speed", "TrailAngle", "Rehit" } do
		if typeof(config[field]) ~= "number" or config[field] <= 0 then
			error(`{where}: a Rotor attack needs a {field}, above 0`)
		end
	end
	if (config.InnerRadius or 0) >= config.Length then
		error(`{where}: its InnerRadius must be below its Length`)
	end
	local pose = get(config, "SettleTime") + DELAY
	if (config.Recovery or 0) < pose then
		error(`{where}: its Recovery must cover SettleTime and the drawing delay ({pose}s)`)
	end
	AttackAnimations.Check(config, { "SummonAnimation" }, where)
	AttackAssets.Check(config.AssetFolder, get(config, "SegmentAsset"), where)
	AttackAssets.Check(config.AssetFolder, get(config, "BoltAsset"), where)
end

function Rotor.Plan(enemy, _config: Config, _context)
	return {
		X = enemy.Position.X,
		Z = enemy.Position.Z,
		DirX = enemy.Facing.X,
		DirZ = enemy.Facing.Z,
		Angle = math.random() * math.pi * 2,
		Turn = if math.random() < 0.5 then 1 else -1,
	}
end

-- Holds still through the slam; then the boss walks on and it follows.
function Rotor.Step(enemy, attack)
	local plan = attack.Plan
	if not attack.Background then
		HoldStill(enemy, plan, plan.DirX, plan.DirZ)
	end
end

------------------------------------------------------------------------
-- Both
------------------------------------------------------------------------

-- Line `line`'s angle (radians round the boss) at server time `t`.
local function angleAt(attack, line: number, t: number): number
	local plan, config = attack.Plan, attack.Config
	local turned = math.rad(config.Speed) * math.max(t - attack.LandsAt, 0) * plan.Turn
	return plan.Angle + turned + (line - 1) * (math.pi * 2 / config.Lines)
end

local function directionOf(angle: number): Vector3
	return Vector3.new(math.cos(angle), 0, math.sin(angle))
end

function Rotor.Hazards(attack, follow)
	local config, plan = attack.Config, attack.Plan
	local lead, trail = math.rad(get(config, "LeadAngle")), math.rad(config.TrailAngle)
	-- The wedge's middle sits half its width behind the leading edge.
	local back = (trail - lead) / 2 * plan.Turn
	local hazards = {}
	for line = 1, config.Lines do
		hazards[line] = {
			Shape = "Sector",
			Center = follow,
			Direction = function(t: number): Vector3
				return directionOf(angleAt(attack, line, t) - back)
			end,
			Angle = config.TrailAngle + get(config, "LeadAngle"),
			Radius = config.Length,
			From = attack.LandsAt,
			To = math.huge,
			Damage = config.Damage,
			Rehit = config.Rehit,
			Knock = false,
		}
	end
	return hazards
end

------------------------------------------------------------------------
-- Client
------------------------------------------------------------------------

-- One line's parts: SegmentAsset copies end to end from InnerRadius out.
local function newLine(config: Config, transparency: number): { BasePart }
	local template = AttackAssets.Find(config.AssetFolder, get(config, "SegmentAsset")) :: BasePart
	local span = template.Size.X * get(config, "SegmentScale")
	local count = math.max(1, math.ceil((config.Length - (config.InnerRadius or 0)) / span))
	local parts = {}
	for _ = 1, count do
		local part = AttackAssets.Clone(config.AssetFolder, get(config, "SegmentAsset"))
		part.Size *= get(config, "SegmentScale")
		part.Transparency = transparency
		part.CastShadow = false
		part.Parent = WorldFilter.PropsFolder()
		table.insert(parts, part)
	end
	return parts
end

-- Lays a line's parts out from `center` along `angle`, each segment's
-- length (its X) along the line.
local function place(config: Config, parts: { BasePart }, center: Vector3, angle: number, groundY: number)
	local direction = directionOf(angle)
	local inner = config.InnerRadius or 0
	local span = (config.Length - inner) / #parts
	for index, part in parts do
		local middle = center + direction * (inner + (index - 0.5) * span)
		local at = Vector3.new(middle.X, groundY + part.Size.Y / 2, middle.Z)
		part.CFrame = CFrame.lookAt(at, at + direction:Cross(UP))
	end
end

-- The lines and their fading ghosts, built the first time it's drawn turning.
local function build(config: Config, state)
	state.Lines = {}
	local ghosts = get(config, "TrailGhosts")
	for line = 1, config.Lines do
		local set = { Main = newLine(config, 0), Ghosts = {} }
		for ghost = 1, ghosts do
			set.Ghosts[ghost] = newLine(config, get(config, "GhostTransparency") + (1 - get(config, "GhostTransparency")) * (ghost - 1) / ghosts)
		end
		state.Lines[line] = set
	end
end

local function destroyLines(state)
	for _, set in state.Lines or {} do
		for _, part in set.Main do
			part:Destroy()
		end
		for _, ghost in set.Ghosts do
			for _, part in ghost do
				part:Destroy()
			end
		end
	end
	state.Lines = nil
end

-- Every frame once it's turning: lines and ghosts round where the boss is
-- drawn, a bolt now and then, the hum near enough to hear.
local function spin(enemy, attack, clock: number)
	local config, plan, state = attack.Config, attack.Plan, attack.State
	local camera = workspace.CurrentCamera
	local far = camera ~= nil and (camera.CFrame.Position - enemy.RenderPosition).Magnitude > get(config, "DrawDistance")
	if far or not InArea.LocalPlayerIn(enemy) then
		destroyLines(state)
		JuiceDirector.StopSound(state.Hum, EnemyAttacksConfig.SOUND_FADE)
		state.Hum = nil
		return
	end
	if not state.Lines then
		build(config, state)
		state.NextBolt = clock
	end
	local center = enemy.RenderPosition * FLAT
	local groundY = enemy:GroundAt(center.X, center.Z)
	local trail = math.rad(config.TrailAngle)
	local ghosts = get(config, "TrailGhosts")
	for line, set in state.Lines do
		local angle = angleAt(attack, line, clock)
		place(config, set.Main, center, angle, groundY)
		for ghost, parts in set.Ghosts do
			place(config, parts, center, angle - plan.Turn * trail * ghost / ghosts, groundY)
		end
	end
	if clock >= state.NextBolt then
		state.NextBolt = clock + get(config, "BoltInterval")
		local line = math.random(config.Lines)
		local distance = (config.InnerRadius or 0) + math.random() * (config.Length - (config.InnerRadius or 0))
		local point = center + directionOf(angleAt(attack, line, clock)) * distance
		Spikes.Bolt(config, Vector3.new(point.X, enemy:GroundAt(point.X, point.Z), point.Z))
	end
	local distance = Impact.DistanceTo(center + UP * groundY)
	local near = distance < get(config, "ImpactRange")
	if near and not state.Hum then
		state.Hum = JuiceDirector.PlaySound(get(config, "LoopSound"))
		if state.Hum then
			state.Hum.Looped = true
		end
	elseif distance > get(config, "ImpactRange") + get(config, "HumStopMargin") and state.Hum then
		JuiceDirector.StopSound(state.Hum, EnemyAttacksConfig.SOUND_FADE)
		state.Hum = nil
	end
end

function Rotor.Draw(enemy, attack, clock: number, _now: number): (CFrame?, boolean)
	local config, state = attack.Config, attack.State
	if clock >= attack.LandsAt then
		if not state.Started then
			state.Started = true
			Impact.Land(config, enemy.RenderPosition)
		end
		spin(enemy, attack, clock)
	end
	-- Running on after it ended: its pose is the new attack's business.
	if attack.Background then
		return nil, false
	end
	local glowing = WindupGlow.Update(enemy, attack, clock)
	if clock < attack.StartAt then
		return nil, false
	end
	local finished = clock >= attack.LandsAt + get(config, "SettleTime")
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
	return Stance.Slam(enemy, attack, clock, attack.LandsAt), false
end

-- The boss died or the fight ended: the lines go out.
function Rotor.Stop(enemy, attack)
	local state = attack.State
	destroyLines(state)
	JuiceDirector.StopSound(state.Hum, EnemyAttacksConfig.SOUND_FADE)
	state.Hum = nil
	AttackAnimations.StopAll(enemy, state)
	Arms.Lower(state.Arms)
	WindupGlow.Stop(enemy)
end

return Rotor
