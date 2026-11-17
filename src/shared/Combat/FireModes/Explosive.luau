--[[
	Explosive

	Guns whose shells burst (the Grenade Launcher). A shot aims at a landing
	point on the ground, never past its reach:
	  - the auto-target: where it will be when the shell gets there, its
	    position plus its velocity (if it has GetVelocity) times the flight
	    time, worked out a few times over since each depends on the other
	  - the point the player clicked or tapped (shot.AimPoint)
	  - otherwise Range straight ahead
	It tells the server (Combat.Shot, with that Landing, so teammates draw the
	same shell) and flies the shell (Explosives), lobbed when the gun has
	Gravity, with a ring where it will land unless the gun's LandingRing is
	false. Where it bursts, every target of the active context within
	BlastRadius (measured flat, to a big target's edge) is struck, nearest
	first and at most MaxTargets, each for its share of the damage (Falloff):
	full within EXPLOSIVE.FULL_DAMAGE_SHARE of the radius, falling off evenly
	to EDGE_DAMAGE at the edge. Each contact carries that Scale and the Blast
	point, and the server checks every hit against that one point
	(ReadBlast, WeaponValidator's PinBlast) by the distances it sees.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local WeaponsConfig = require(ReplicatedStorage.Shared.Configs.WeaponsConfig)

local WeaponStats = require(script.Parent.Parent.WeaponStats)
local Projectile = require(script.Parent.Projectile)

local EXPLOSIVE = CombatConfig.EXPLOSIVE
local stat = WeaponsConfig.GetProjectileStat
local FLAT = Vector3.new(1, 0, 1)
local MAX_SEED = 2 ^ 30
-- The lead is worked out this many times over: the flight time depends on
-- where it lands, and where it lands on the flight time.
local LEAD_PASSES = 3

local Explosive = {}

Explosive.AnnouncesShots = true
Explosive.AimsAtClick = true

-- Client only, so the server can require this module for Reach and ReadBlast.
local Explosives = nil
local ContextRouter = nil
local shotRemote: RemoteEvent? = nil

local function runner()
	if not Explosives then
		Explosives = require(script.Parent.Parent.Explosives)
		ContextRouter = require(script.Parent.Parent.ContextRouter)
	end
	return Explosives
end

-- How far from the shooter a shell can land.
function Explosive.LandingReach(weaponConfig, step: number): number
	return WeaponStats.Get(weaponConfig, "Range", step) + stat(weaponConfig, "ExtraDistance")
end

-- How far from the shooter a hit can land: a blast at its farthest, plus its
-- radius.
function Explosive.Reach(weaponConfig, step: number): number
	return Explosive.LandingReach(weaponConfig, step) + weaponConfig.BlastRadius
end

-- Seconds a shot's shell can be in the air: to its farthest landing point.
function Explosive.FlightTime(weaponConfig, step: number): number
	local time = Explosive.LandingReach(weaponConfig, step) / weaponConfig.ProjectileSpeed
	if (weaponConfig.Gravity or 0) > 0 then
		time = math.max(time, EXPLOSIVE.MIN_ARC_TIME)
	end
	return time
end

-- The share of full damage a blast does to a target `distance` studs from it
-- (all of it with Falloff = false, a special's Burst).
function Explosive.Falloff(weaponConfig, distance: number): number
	if weaponConfig.Falloff == false then
		return 1
	end
	local radius = weaponConfig.BlastRadius
	local full = radius * EXPLOSIVE.FULL_DAMAGE_SHARE
	if distance <= full then
		return 1
	end
	local towardEdge = math.clamp((distance - full) / (radius - full), 0, 1)
	return 1 + (EXPLOSIVE.EDGE_DAMAGE - 1) * towardEdge
end

-- Server: the point a hit record says its shot burst at, if that shot could
-- have burst there: within its reach (plus `tolerance`) and the same point as
-- its other hits.
function Explosive.ReadBlast(shot, record: any, tolerance: number): Vector3?
	local point = if typeof(record) == "table" then record.Blast else nil
	if typeof(point) ~= "Vector3" or point ~= point then
		return nil
	end
	if shot:DistanceTo(point) > Explosive.LandingReach(shot.Config, shot.Step) + tolerance then
		return nil
	end
	return if shot:PinBlast(point) then point else nil
end

local function spec(weaponConfig, origin: Vector3, landing: Vector3, showRing: boolean, onBlast)
	return {
		Origin = origin,
		Landing = landing,
		Speed = weaponConfig.ProjectileSpeed,
		Gravity = weaponConfig.Gravity or 0,
		HitRadius = stat(weaponConfig, "HitRadius"),
		BlastRadius = weaponConfig.BlastRadius,
		Template = Projectile.TemplateOf(weaponConfig),
		Width = stat(weaponConfig, "Width"),
		Color = stat(weaponConfig, "Color"),
		ShowRing = showRing,
		OnBlast = onBlast,
	}
end

-- Where the target will be when a shell from `muzzle` gets there.
local function lead(weaponConfig, muzzle: Vector3, target): Vector3
	local position = target:GetPosition()
	local velocity = if target.GetVelocity then target:GetVelocity() * FLAT else Vector3.zero
	if velocity.Magnitude < 0.01 then
		return position
	end
	local predicted = position
	for _ = 1, LEAD_PASSES do
		local time = runner().Plan(muzzle, predicted, weaponConfig.ProjectileSpeed, weaponConfig.Gravity or 0)
		predicted = position + velocity * time
	end
	return predicted
end

local function landingOf(shot): Vector3
	local config, step = shot.Config, shot.Step
	local root: CFrame = shot.Root
	local origin = root.Position
	local point
	if shot.AimPoint then
		point = shot.AimPoint
	elseif shot.Target then
		point = lead(config, shot.Muzzle, shot.Target)
	else
		point = origin + root.LookVector * WeaponStats.Get(config, "Range", step)
	end
	-- Never past its reach.
	local flat = (point - origin) * FLAT
	local reach = Explosive.LandingReach(config, step)
	if flat.Magnitude > reach then
		point = Vector3.new(origin.X, point.Y, origin.Z) + flat.Unit * reach
	end
	return runner().GroundUnder(point)
end

-- Studs from `point` to a target, flat, to its edge when it's big.
local function gapTo(point: Vector3, target): number
	return math.max(((target:GetPosition() - point) * FLAT).Magnitude - (target.Radius or 0), 0)
end

-- Where on a target the blast at `point` meets it: its edge nearest the
-- blast when it's big (the world boss), so the hit shows on that side.
local function nearSide(point: Vector3, target): Vector3
	local center = target:GetPosition()
	local radius = target.Radius or 0
	local toward = (point - center) * FLAT
	if radius > 0 and toward.Magnitude > radius then
		return center + toward.Unit * radius
	end
	return center
end

-- Every target the blast at `point` catches, for its share of the damage.
-- Also how FireModes/Burst strikes.
function Explosive.StrikeAt(shot, point: Vector3)
	runner()
	local config = shot.Config
	local radius = config.BlastRadius
	local caught = {}
	for _, target in ContextRouter.GetTargets() do
		local distance = gapTo(point, target)
		if distance <= radius then
			table.insert(caught, { Target = target, Distance = distance })
		end
	end
	table.sort(caught, function(a, b)
		return a.Distance < b.Distance
	end)

	local contacts = {}
	for i = 1, math.min(#caught, WeaponStats.Get(config, "MaxTargets", shot.Step)) do
		local entry = caught[i]
		table.insert(contacts, {
			Target = entry.Target,
			Position = nearSide(point, entry.Target),
			Scale = Explosive.Falloff(config, entry.Distance),
			Blast = point,
		})
	end
	if #contacts > 0 then
		shot.Report(contacts)
	end
end

function Explosive.Fire(shot)
	local landing = landingOf(shot)
	local seed = math.random(0, MAX_SEED)
	local direction = (landing - shot.Muzzle) * FLAT
	direction = if direction.Magnitude > 0.01 then direction.Unit else (shot.Root :: CFrame).LookVector

	if not shotRemote then
		local Net = require(ReplicatedStorage.Shared.Packages.Net)
		shotRemote = Net:RemoteEvent(RemoteConfig.Combat.Shot.Name)
	end
	-- Before any of its hits, which the server won't count without it.
	(shotRemote :: RemoteEvent):FireServer({
		Seq = shot.Intent.Seq,
		WeaponId = shot.Intent.WeaponId,
		ChainStep = shot.Step,
		Strike = shot.Intent.Strike,
		Direction = direction,
		Seed = seed,
		Landing = landing,
	})

	local showRing = shot.Config.LandingRing ~= false
	runner().Fire(spec(shot.Config, shot.Muzzle, landing, showRing, function(point: Vector3)
		Explosive.StrikeAt(shot, point)
	end))
end

-- Someone else's shot, drawn from `origin` (their gun's muzzle here) to the
-- Landing they announced, or Range along `direction` without one.
function Explosive.Replay(weaponConfig, origin: Vector3, direction: Vector3, _seed: number, _weapon, landing: Vector3?)
	local point = landing or runner().GroundUnder(origin + direction * Explosive.LandingReach(weaponConfig, 1))
	runner().Fire(spec(weaponConfig, origin, point, false, nil))
end

return Explosive
