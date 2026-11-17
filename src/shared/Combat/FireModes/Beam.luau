--[[
	Beam

	The Laser Rifle. While the trigger is held it ticks once per Cooldown, and
	each tick is a straight, level beam along the aim that hits at once
	(hitscan) the targets of the active context it reaches: within BeamWidth
	studs of its line (flat, to a big target's edge), nearest first. It stops
	at the first wall in the way, at Range, or at its MaxTargets'th target,
	which it ends against where it meets its body; any before that it burns
	through. The Laser Rifle's MaxTargets is 1, so it stops at the first. A
	gun with SpinUpTime spins up before its first tick, as the Minigun does.

	Aim, like a gun's: at the auto-target, or toward the point the player
	clicked or tapped (shot.AimPoint), otherwise straight ahead, always level.
	Each tick is announced (Combat.Shot) like a gun's shot, so its hits count
	against it and teammates see the beam. Replay draws nothing: the gun's
	LaserBeam juice runs on the Fired that comes with each tick, and ends the
	beam where Trace says, as this does, so the beam shows exactly what it
	hits. The server checks a tick's hits like any shot's: reach (Reach, plus
	the fight's tolerance), and each target at most once.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

local ContextRouter = require(script.Parent.Parent.ContextRouter)
local WeaponStats = require(script.Parent.Parent.WeaponStats)

local FLAT = Vector3.new(1, 0, 1)
-- A tick's Seed means nothing (no pellets to scatter); the server only wants
-- a number.
local MAX_SEED = 2 ^ 30
-- Studs past a target's centre (or its Radius, if bigger) the beam looks for
-- its body.
local BODY_SEARCH = 3

local Beam = {}

Beam.AnnouncesShots = true
Beam.AimsAtClick = true

-- Client only, so the server can require this module for Reach.
local Projectiles = nil
local shotRemote: RemoteEvent? = nil

local bodyParams = RaycastParams.new()
bodyParams.FilterType = Enum.RaycastFilterType.Include

-- How far from the attacker a hit can land.
function Beam.Reach(weaponConfig, step: number): number
	return WeaponStats.Get(weaponConfig, "Range", step)
end

-- Studs along `aim` from `root` to the first wall between `muzzle` and
-- `range` out, or `range` itself.
local function wallDistance(root: Vector3, muzzle: Vector3, aim: Vector3, range: number): number
	if not Projectiles then
		Projectiles = require(script.Parent.Parent.Projectiles)
	end
	-- The muzzle is already a way along the beam.
	local ahead = ((muzzle - root) * FLAT):Dot(aim)
	local left = math.max(range - ahead, 0)
	local stop = if left > 0 then Projectiles.WorldStop(muzzle, aim * left) else nil
	return ahead + (stop or left)
end

-- Every target the beam from `root` along `aim` passes within `width` of (to
-- its edge), out to `length` along it, nearest first, as { Target, Along,
-- Radius }.
local function caughtBy(root: Vector3, aim: Vector3, length: number, width: number): { any }
	local caught = {}
	for _, target in ContextRouter.GetTargets() do
		local offset = (target:GetPosition() - root) * FLAT
		local radius = target.Radius or 0
		local along = offset:Dot(aim)
		local aside = (offset - aim * along).Magnitude
		if along >= -radius and along - radius <= length and aside <= width + radius then
			table.insert(caught, { Target = target, Along = along, Radius = radius })
		end
	end
	table.sort(caught, function(a, b)
		return a.Along < b.Along
	end)
	return caught
end

-- Studs along `aim` from `root` to where the beam from `muzzle` meets
-- `entry`'s body (a ray against its model alone), or nil if it passes beside
-- it. A big target's Radius is a flat circle around it, often wider than its
-- body at the beam's height (the Bog Bloater's is 8, its body 4 deep in
-- front), so stopping there would leave the beam short of it.
local function bodyDistance(root: Vector3, muzzle: Vector3, aim: Vector3, entry): number?
	local model = entry.Target.Model
	if not model then
		return nil
	end
	local ahead = ((muzzle - root) * FLAT):Dot(aim)
	local reach = entry.Along + math.max(entry.Radius, BODY_SEARCH) - ahead
	if reach <= 0 then
		return nil
	end
	bodyParams.FilterDescendantsInstances = { model }
	local result = Workspace:Raycast(muzzle, aim * reach, bodyParams)
	return result and ahead + result.Distance
end

-- A tick's beam from `root` (the attacker's position) along the level `aim`,
-- leaving from `muzzle`: where it ends, at the muzzle's height, and the
-- targets it hits, nearest first, as { Target, Along, Radius, Meets }. It
-- ends at the first wall, at Range, or against its MaxTargets'th target,
-- whichever comes first: where it meets that one's body (Meets, studs along
-- the aim), or its near edge if it passes beside it. Client only.
function Beam.Trace(weaponConfig, step: number, root: Vector3, muzzle: Vector3, aim: Vector3): (Vector3, { any })
	local length = wallDistance(root, muzzle, aim, WeaponStats.Get(weaponConfig, "Range", step))
	local caught = caughtBy(root, aim, length, weaponConfig.BeamWidth)
	local maxTargets = WeaponStats.Get(weaponConfig, "MaxTargets", step)
	local hits = table.move(caught, 1, math.min(#caught, maxTargets), 1, {})
	if #caught >= maxTargets then
		local last = caught[maxTargets]
		last.Meets = bodyDistance(root, muzzle, aim, last) or math.max(last.Along - last.Radius, 0)
		length = last.Meets
	end
	-- Never behind the muzzle, for a target right on top of it.
	length = math.max(length, ((muzzle - root) * FLAT):Dot(aim))
	local finish = root + aim * length
	return Vector3.new(finish.X, muzzle.Y, finish.Z), hits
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

function Beam.Fire(shot)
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

	local root = (shot.Root :: CFrame).Position
	local muzzle: Vector3 = shot.Muzzle
	local _, hits = Beam.Trace(config, step, root, muzzle, aim)

	-- Each struck where the beam meets it: its body for the one it stops
	-- against, otherwise its near edge, on the beam.
	local contacts = {}
	for _, entry in hits do
		local point = root + aim * (entry.Meets or math.max(entry.Along - entry.Radius, 0))
		table.insert(contacts, { Target = entry.Target, Position = Vector3.new(point.X, muzzle.Y, point.Z) })
	end
	if #contacts > 0 then
		shot.Report(contacts)
	end
end

-- Someone else's tick. Nothing to draw: their gun's LaserBeam juice runs on
-- the Fired that RemoteWeaponsController fires with this.
function Beam.Replay() end

return Beam
