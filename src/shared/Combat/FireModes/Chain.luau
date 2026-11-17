--[[
	Chain

	The Tesla Gun. Each shot is a bolt that strikes at once (hitscan): its
	first target, then the nearest target not yet struck within JumpRange of
	the last one (flat, edge to edge), and so on, up to MaxTargets in all.
	Each jump does JumpFalloff of the damage before it (HitScale: full, then
	JumpFalloff, then its square...). A gun with SpinUpTime spins up first,
	as the Minigun does.

	Its first target: the auto-target; with a click or tap (shot.AimPoint),
	the target nearest that point within CHAIN.CLICK_RADIUS of it; otherwise
	(R2, the Attack button) the nearest within Range and CHAIN.AIM_CONE
	degrees of where the character faces. With none, the bolt crackles out
	to Range and strikes nothing.

	Each shot is announced (Combat.Shot) with its Path, the points the bolt
	ran through, which ShotService relays so teammates draw the same bolt from
	their copy of the gun (Replay). Lightning draws it. The server checks
	hits like any shot's: reach (Reach: Range plus a jump to every further
	target), each target at most once, and each hit's damage scaled by its
	place among the shot's claims (HitScale), so a client gains nothing by
	reordering them.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

local ContextRouter = require(script.Parent.Parent.ContextRouter)
local WeaponStats = require(script.Parent.Parent.WeaponStats)

local CHAIN = CombatConfig.CHAIN
local FLAT = Vector3.new(1, 0, 1)
-- A shot's Seed means nothing (nothing random to share); the server only
-- wants a number.
local MAX_SEED = 2 ^ 30

local Chain = {}

Chain.AnnouncesShots = true
Chain.AimsAtClick = true

-- Client only, so the server can require this module for Reach and
-- HitScale.
local Lightning = nil
local shotRemote: RemoteEvent? = nil

local function lightning()
	if not Lightning then
		Lightning = require(script.Parent.Parent.Lightning)
	end
	return Lightning
end

-- How far from the attacker a hit can land: its first target at Range, and
-- each further one a jump on.
function Chain.Reach(weaponConfig, step: number): number
	local jumps = WeaponStats.Get(weaponConfig, "MaxTargets", step) - 1
	return WeaponStats.Get(weaponConfig, "Range", step) + jumps * weaponConfig.JumpRange
end

-- The share of full damage a shot's `index`th hit does (0 for its first).
function Chain.HitScale(weaponConfig, index: number): number
	return weaponConfig.JumpFalloff ^ index
end

-- Studs from `from` to a target's edge, flat.
local function gap(from: Vector3, target): number
	return math.max(((target:GetPosition() - from) * FLAT).Magnitude - (target.Radius or 0), 0)
end

local function firstTarget(shot, targets: { any }): any?
	if shot.Target and shot.Target.Alive then
		return shot.Target
	end
	local root: CFrame = shot.Root
	local origin = root.Position
	local range = WeaponStats.Get(shot.Config, "Range", shot.Step)
	local best, bestScore = nil, math.huge
	if shot.AimPoint then
		for _, target in targets do
			local fromPoint = gap(shot.AimPoint, target)
			if fromPoint <= CHAIN.CLICK_RADIUS and gap(origin, target) <= range and fromPoint < bestScore then
				best, bestScore = target, fromPoint
			end
		end
		return best
	end
	local look = root.LookVector * FLAT
	look = if look.Magnitude > 0.01 then look.Unit else Vector3.new(0, 0, -1)
	local cone = math.cos(math.rad(CHAIN.AIM_CONE))
	for _, target in targets do
		local offset = (target:GetPosition() - origin) * FLAT
		local distance = gap(origin, target)
		local ahead = offset.Magnitude < 0.01 or look:Dot(offset.Unit) >= cone
		if ahead and distance <= range and distance < bestScore then
			best, bestScore = target, distance
		end
	end
	return best
end

-- The bolt's targets in order: the first, then each jump.
local function chainFrom(first, targets: { any }, maxTargets: number, jumpRange: number): { any }
	local chain = { first }
	local struck = { [first] = true }
	while #chain < maxTargets do
		local last = chain[#chain]
		local from, fromRadius = last:GetPosition(), last.Radius or 0
		local nextTarget, nextGap = nil, math.huge
		for _, target in targets do
			if not struck[target] then
				-- Edge to edge.
				local distance = math.max(gap(from, target) - fromRadius, 0)
				if distance <= jumpRange and distance < nextGap then
					nextTarget, nextGap = target, distance
				end
			end
		end
		if not nextTarget then
			break
		end
		struck[nextTarget] = true
		table.insert(chain, nextTarget)
	end
	return chain
end

-- Where the bolt strikes a target, coming from `from`: its edge facing that
-- way when it's big (the world boss), else its middle.
local function strikePoint(from: Vector3, target): Vector3
	local center = target:GetPosition()
	local radius = target.Radius or 0
	local toward = (from - center) * FLAT
	if radius > 0 and toward.Magnitude > radius then
		return center + toward.Unit * radius
	end
	return center
end

function Chain.Fire(shot)
	local config, step = shot.Config, shot.Step
	local root: CFrame = shot.Root
	local muzzle: Vector3 = shot.Muzzle
	local targets = ContextRouter.GetTargets()

	local first = firstTarget(shot, targets)
	local chain = if first
		then chainFrom(first, targets, WeaponStats.Get(config, "MaxTargets", step), config.JumpRange)
		else {}
	local path = { muzzle }
	for _, target in chain do
		table.insert(path, strikePoint(path[#path], target))
	end
	if #chain == 0 then
		-- Nothing to strike: it crackles out to Range, toward the click or ahead.
		local toward = if shot.AimPoint then (shot.AimPoint - root.Position) * FLAT else root.LookVector * FLAT
		toward = if toward.Magnitude > 0.01 then toward.Unit else Vector3.new(0, 0, -1)
		local reach = WeaponStats.Get(config, "Range", step)
		table.insert(path, Vector3.new(root.Position.X, muzzle.Y, root.Position.Z) + toward * reach)
	end
	local direction = (path[2] - root.Position) * FLAT
	direction = if direction.Magnitude > 0.01 then direction.Unit else Vector3.new(0, 0, -1)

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
		Direction = direction,
		Seed = math.random(0, MAX_SEED),
		Path = path,
	})

	lightning().Strike(path)

	local contacts = {}
	for i, target in chain do
		table.insert(contacts, {
			Target = target,
			Position = path[i + 1],
			Scale = Chain.HitScale(config, i - 1),
		})
	end
	if #contacts > 0 then
		shot.Report(contacts)
	end
end

-- Someone else's shot, drawn from `origin` (their gun's muzzle here) through
-- the Path they announced, or out to Range along `direction` without one.
function Chain.Replay(weaponConfig, origin: Vector3, direction: Vector3, _seed: number, _weapon, _landing, path: { Vector3 }?)
	local points = { origin }
	if path and #path >= 2 then
		table.move(path, 2, #path, 2, points)
	else
		table.insert(points, origin + direction * WeaponStats.Get(weaponConfig, "Range", 1))
	end
	lightning().Strike(points)
end

return Chain
