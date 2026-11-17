--[[
	Stream

	The Flamethrower and the Freeze Gun. While the trigger is held it ticks
	once per Cooldown, and each tick hits every target of the active context
	inside a cone in front of the attacker: its edge within Range of the
	HumanoidRootPart (flat, to a big target's edge), some of it within
	ConeAngle degrees of the aim, nearest first and at most MaxTargets. Struck
	at once, like a melee swing: the spray (flames or snow) is drawn by the
	gun's FlameStream juice, to the same length and width. A weapon's Freeze
	is the server's (EncounterService).

	Aim, like a gun's: at the auto-target, or toward the point the player
	clicked or tapped (shot.AimPoint), otherwise straight ahead, always level.
	Each tick is announced (Combat.Shot) like a gun's shot, so its hits count
	against it and teammates see the flames: Replay draws nothing, since
	FlameStream runs on the Fired that comes with it. The server checks a
	tick's hits like any shot's: reach (Reach, plus the fight's tolerance),
	and each target at most once.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

local ContextRouter = require(script.Parent.Parent.ContextRouter)
local WeaponStats = require(script.Parent.Parent.WeaponStats)

local FLAT = Vector3.new(1, 0, 1)
-- A tick's Seed means nothing (no pellets to scatter); the server only wants
-- a number.
local MAX_SEED = 2 ^ 30
-- Studs from the attacker within which a target is in the flames whatever
-- its angle: right on top of the nozzle.
local POINT_BLANK = 3

local Stream = {}

Stream.AnnouncesShots = true
Stream.AimsAtClick = true

local shotRemote: RemoteEvent? = nil

-- How far from the attacker a hit can land.
function Stream.Reach(weaponConfig, step: number): number
	return WeaponStats.Get(weaponConfig, "Range", step)
end

local function aimOf(shot): Vector3
	local root: CFrame = shot.Root
	local toward = shot.AimPoint or (shot.Target and shot.Target:GetPosition())
	if toward then
		local flat = (toward - root.Position) * FLAT
		if flat.Magnitude > 0.01 then
			return flat.Unit
		end
	end
	local look = root.LookVector * FLAT
	return if look.Magnitude > 0.01 then look.Unit else Vector3.new(0, 0, -1)
end

-- How far a target is into the flames from `origin` along `aim`, or nil if
-- it isn't in the cone: its edge within `range`, and some of it within
-- `halfAngle` radians of the aim.
local function depthInCone(origin: Vector3, aim: Vector3, range: number, halfAngle: number, target): number?
	local offset = (target:GetPosition() - origin) * FLAT
	local distance = offset.Magnitude
	local radius = target.Radius or 0
	local gap = math.max(distance - radius, 0)
	if gap > range then
		return nil
	end
	if distance <= radius + POINT_BLANK then
		return gap
	end
	local angle = math.acos(math.clamp(aim:Dot(offset.Unit), -1, 1))
	-- A big target (the world boss) is in it when any of its width is.
	local halfWidth = math.asin(math.min(radius / distance, 1))
	return if angle - halfWidth <= halfAngle then gap else nil
end

-- Where the flames meet a target: its edge facing the attacker when it's big,
-- so the hit shows on that side.
local function nearSide(origin: Vector3, target): Vector3
	local center = target:GetPosition()
	local radius = target.Radius or 0
	local toward = (origin - center) * FLAT
	if radius > 0 and toward.Magnitude > radius then
		return center + toward.Unit * radius
	end
	return center
end

function Stream.Fire(shot)
	local config, step = shot.Config, shot.Step
	local aim = aimOf(shot)

	if not shotRemote then
		local Net = require(ReplicatedStorage.Shared.Packages.Net)
		shotRemote = Net:RemoteEvent(RemoteConfig.Combat.Shot.Name)
	end
	-- Before its hits, which the server won't count without it.
	(shotRemote :: RemoteEvent):FireServer({
		Seq = shot.Intent.Seq,
		WeaponId = shot.Intent.WeaponId,
		ChainStep = step,
		Strike = shot.Intent.Strike,
		Direction = aim,
		Seed = math.random(0, MAX_SEED),
	})

	local origin = (shot.Root :: CFrame).Position
	local range = WeaponStats.Get(config, "Range", step)
	local halfAngle = math.rad(config.ConeAngle)
	local caught = {}
	for _, target in ContextRouter.GetTargets() do
		local depth = depthInCone(origin, aim, range, halfAngle, target)
		if depth then
			table.insert(caught, { Target = target, Depth = depth })
		end
	end
	table.sort(caught, function(a, b)
		return a.Depth < b.Depth
	end)

	local contacts = {}
	for i = 1, math.min(#caught, WeaponStats.Get(config, "MaxTargets", step)) do
		local target = caught[i].Target
		table.insert(contacts, { Target = target, Position = nearSide(origin, target) })
	end
	if #contacts > 0 then
		shot.Report(contacts)
	end
end

-- Someone else's tick. Nothing to draw: their gun's FlameStream juice runs on
-- the Fired that RemoteWeaponsController fires with this.
function Stream.Replay() end

return Stream
