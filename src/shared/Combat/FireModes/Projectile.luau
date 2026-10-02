--[[
	Projectile

	Guns. A shot tells the server where it was aimed (Combat.Shot) the moment
	it fires, then flies one projectile per pellet from the gun's Muzzle
	(Projectiles). Whatever they touch is reported as it happens. The server
	only counts those hits against a shot it was told about
	(WeaponValidator.OpenShot), and passes the shot on to the shooter's party,
	whose clients draw it with Replay.

	Aim: at the auto-attack target's centre; level, toward the point the player
	clicked or tapped (shot.AimPoint); otherwise straight ahead. Each pellet
	strays up to Spread degrees, drawn from the shot's Seed so every client
	draws the same pellets. How far they fly past Range, how forgiving they are
	and how they look come from WeaponsConfig.GetProjectileStat (the gun's
	Projectile entry over CombatConfig.PROJECTILE).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local WeaponsConfig = require(ReplicatedStorage.Shared.Configs.WeaponsConfig)

local WeaponStats = require(script.Parent.Parent.WeaponStats)

local stat = WeaponsConfig.GetProjectileStat
local FLAT = Vector3.new(1, 0, 1)
local MAX_SEED = 2 ^ 30

local Projectile = {}

Projectile.AnnouncesShots = true
Projectile.AimsAtClick = true

-- Client only, so the server can require this module for Reach.
local Projectiles = nil
local shotRemote: RemoteEvent? = nil

local function runner()
	if not Projectiles then
		Projectiles = require(script.Parent.Parent.Projectiles)
	end
	return Projectiles
end

-- How far a shot's projectiles fly, and so how far from the shooter a hit
-- can land.
function Projectile.Reach(weaponConfig, step: number): number
	return WeaponStats.Get(weaponConfig, "Range", step) + stat(weaponConfig, "ExtraDistance")
end

-- Seconds a shot's projectiles can stay in the air.
function Projectile.FlightTime(weaponConfig, step: number): number
	return Projectile.Reach(weaponConfig, step) / weaponConfig.ProjectileSpeed
end

-- Each pellet's direction: the aim turned up to Spread degrees, any way round.
function Projectile.Directions(weaponConfig, aim: Vector3, seed: number): { Vector3 }
	local random = Random.new(seed)
	local spread = math.rad(weaponConfig.Spread or 0)
	local up = if math.abs(aim.Y) > 0.99 then Vector3.xAxis else Vector3.yAxis
	local base = CFrame.lookAt(Vector3.zero, aim, up)
	local directions = {}
	for _ = 1, weaponConfig.Pellets or 1 do
		if spread <= 0 then
			table.insert(directions, aim)
			continue
		end
		-- sqrt spreads them evenly over the cone instead of bunching at its middle.
		local angle = spread * math.sqrt(random:NextNumber())
		local around = random:NextNumber() * 2 * math.pi
		table.insert(directions, (base * CFrame.Angles(0, 0, around) * CFrame.Angles(angle, 0, 0)).LookVector)
	end
	return directions
end

local function spec(weaponConfig, step: number, origin: Vector3, aim: Vector3, seed: number, onContacts)
	return {
		Origin = origin,
		Directions = Projectile.Directions(weaponConfig, aim, seed),
		Speed = weaponConfig.ProjectileSpeed,
		Distance = Projectile.Reach(weaponConfig, step),
		MaxTargets = WeaponStats.Get(weaponConfig, "MaxTargets", step),
		HitRadius = stat(weaponConfig, "HitRadius"),
		Color = stat(weaponConfig, "Color"),
		Width = stat(weaponConfig, "Width"),
		Length = stat(weaponConfig, "Length"),
		OnContacts = onContacts,
	}
end

local function aimOf(shot): Vector3
	local root: CFrame = shot.Root
	if shot.AimPoint then
		local flat = (shot.AimPoint - root.Position) * FLAT
		if flat.Magnitude > 0.01 then
			return flat.Unit
		end
	elseif shot.Target then
		local toTarget = shot.Target:GetPosition() - shot.Muzzle
		if toTarget.Magnitude > 0.01 then
			return toTarget.Unit
		end
	end
	return root.LookVector
end

function Projectile.Fire(shot)
	local aim = aimOf(shot)
	local seed = math.random(0, MAX_SEED)

	if not shotRemote then
		local Net = require(ReplicatedStorage.Shared.Packages.Net)
		shotRemote = Net:RemoteEvent(RemoteConfig.Combat.Shot.Name)
	end
	-- Before any of its hits, which the server won't count without it.
	(shotRemote :: RemoteEvent):FireServer({
		Seq = shot.Intent.Seq,
		WeaponId = shot.Intent.WeaponId,
		ChainStep = shot.Step,
		Direction = aim,
		Seed = seed,
	})

	runner().Fire(spec(shot.Config, shot.Step, shot.Muzzle, aim, seed, shot.Report))
end

-- Someone else's shot, drawn from `origin` (their gun's muzzle here).
function Projectile.Replay(weaponConfig, origin: Vector3, direction: Vector3, seed: number)
	runner().Fire(spec(weaponConfig, 1, origin, direction, seed, nil))
end

return Projectile
