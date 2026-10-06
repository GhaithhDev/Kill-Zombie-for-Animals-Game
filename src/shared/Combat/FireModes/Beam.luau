--[[
	Beam

	The Laser Rifle. While the trigger is held it ticks once per Cooldown, and
	each tick is a straight, level beam along the aim that hits at once
	(hitscan) every target of the active context it passes through: within
	BeamWidth studs of its line (flat, to a big target's edge), from the
	attacker out to Range or the first wall in the way, nearest first and at
	most MaxTargets (it pierces). A gun with SpinUpTime spins up before its
	first tick, as the Minigun does.

	Aim, like a gun's: at the auto-target, or toward the point the player
	clicked or tapped (shot.AimPoint), otherwise straight ahead, always level.
	Each tick is announced (Combat.Shot) like a gun's shot, so its hits count
	against it and teammates see the beam. Replay draws nothing: the gun's
	LaserBeam juice runs on the Fired that comes with each tick, and ends the
	beam where EndOf says, as this does. The server checks a tick's hits like
	any shot's: reach (Reach, plus the fight's tolerance), and each target at
	most once.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

local ContextRouter = require(script.Parent.Parent.ContextRouter)
local WeaponStats = require(script.Parent.Parent.WeaponStats)

local FLAT = Vector3.new(1, 0, 1)
-- A tick's Seed means nothing (no pellets to scatter); the server only wants
-- a number.
local MAX_SEED = 2 ^ 30

local Beam = {}

Beam.AnnouncesShots = true
Beam.AimsAtClick = true

-- Client only, so the server can require this module for Reach.
local Projectiles = nil
local shotRemote: RemoteEvent? = nil

-- How far from the attacker a hit can land.
function Beam.Reach(weaponConfig, step: number): number
	return WeaponStats.Get(weaponConfig, "Range", step)
end

-- Where a beam ends: `range` along the level `aim` from `root` (the
-- attacker's position), at the height of `muzzle`, where it leaves, or the
-- first wall between the muzzle and there. Client only.
function Beam.EndOf(root: Vector3, muzzle: Vector3, aim: Vector3, range: number): Vector3
	if not Projectiles then
		Projectiles = require(script.Parent.Parent.Projectiles)
	end
	-- The muzzle is already a way along the beam.
	local left = math.max(range - ((muzzle - root) * FLAT):Dot(aim), 0)
	local stop = if left > 0 then Projectiles.WorldStop(muzzle, aim * left) else nil
	return muzzle + aim * (stop or left)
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

-- Every target the beam from `origin` along `aim` passes within `width` of
-- (to its edge), out to `length` along it, as { Target, Along }.
local function caughtBy(origin: Vector3, aim: Vector3, length: number, width: number): { any }
	local caught = {}
	for _, target in ContextRouter.GetTargets() do
		local offset = (target:GetPosition() - origin) * FLAT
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
		Direction = aim,
		Seed = math.random(0, MAX_SEED),
	})

	local origin = (shot.Root :: CFrame).Position
	local muzzle: Vector3 = shot.Muzzle
	local finish = Beam.EndOf(origin, muzzle, aim, WeaponStats.Get(config, "Range", step))
	local length = ((finish - origin) * FLAT):Dot(aim)
	local caught = caughtBy(origin, aim, length, config.BeamWidth)

	-- Each struck where the beam meets it: its near edge, on the beam.
	local contacts = {}
	for i = 1, math.min(#caught, WeaponStats.Get(config, "MaxTargets", step)) do
		local entry = caught[i]
		local point = origin + aim * math.max(entry.Along - entry.Radius, 0)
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
