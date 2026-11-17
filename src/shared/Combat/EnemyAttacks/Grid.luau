--[[
	Grid

	The whole area cut into tiles that strike in waves, a few left safe each
	time: the Cosmic Behemoth's Gravity Grid, the Blossom Colossus's Root
	Lattice, Moldmaw's Minefield and the Thunder Colossus's Storm Lanes. With
	any member standing in the area, the boss raises its fists (Common/Stance,
	or its SlamAnimation) and slams them down at Windup.

	The area (its box, sent in the plan, Common/AreaFrame) is cut into
	Columns across its width by Rows along its length. Each wave strikes
	WaveTimes[w] seconds after Windup (the first at 0); Warnings (seconds, one
	for every wave or a list) before it, its tiles light up red and fill, and
	with ShowSafe the ones it spares light up green. Three layouts pick them:

	  Checker  every other tile, the other colour each wave: hop across.
	  Lanes    strips (Columns or Rows of them, the other count 1): every
	           strip but SafeCount strike. The first wave's safe strips are
	           within reach of every member (AreaFrame.Reach of its warning);
	           each later one moves 1 to MaxSafeShift strips from the last,
	           as far as a player can run in its warning. Sprint across.
	  Path     a winding safe path PathWidth tiles wide from one end of the
	           area to the other; every other tile strikes. Each wave shifts
	           it sideways. A member it passes out of reach of gets the tile
	           they stand on spared too.
	  All      every tile, every wave: with Dodge "Airborne" the whole floor
	           strikes on a beat and the only way through is to be in the air
	           as each wave lands (the Thunder Colossus's Static Floor).

	A struck tile throws up StrikeStyle "Rise" props (Common/Spikes.Raise:
	roots, crystals, mushrooms) about every AssetSpacing studs, or "Bolt"
	(lightning, Spikes.Bolt), with one landing (Impact.Land) at the struck
	tile nearest the local player. Its hazards (Shared.Combat.Hazards) are a
	Box per struck tile per wave, dangerous for StrikeHold seconds from the
	strike, dodged by being outside it (or with Dodge "Airborne", by being in
	the air); a player is hit, and thrown, once a wave. Its look is in
	EnemyAttacksConfig.Kinds.Grid.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)
local EncounterConfig = require(ReplicatedStorage.Shared.Configs.EncounterConfig)
local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local AreaFrame = require(script.Parent.Common.AreaFrame)
local Arms = require(script.Parent.Common.Arms)
local AttackAnimations = require(script.Parent.Common.AttackAnimations)
local AttackAssets = require(script.Parent.Common.AttackAssets)
local GroundStrip = require(script.Parent.Common.GroundStrip)
local HoldStill = require(script.Parent.Common.HoldStill)
local Impact = require(script.Parent.Common.Impact)
local Spikes = require(script.Parent.Common.Spikes)
local Stance = require(script.Parent.Common.Stance)
local WindupGlow = require(script.Parent.Common.WindupGlow)

local DELAY = EncounterConfig.INTERPOLATION_DELAY

local get = EnemyAttacksConfig.Get

type Config = { [string]: any }
type Area = AreaFrame.Area

local Grid = {}

------------------------------------------------------------------------
-- Tiles (both sides)
------------------------------------------------------------------------

local function tileCount(config: Config): number
	return config.Columns * config.Rows
end

-- Tile `index`'s column and row (1-based; index = (row - 1) * Columns + column).
local function cellOf(config: Config, index: number): (number, number)
	return (index - 1) % config.Columns + 1, (index - 1) // config.Columns + 1
end

local function indexOf(config: Config, column: number, row: number): number
	return (row - 1) * config.Columns + column
end

local function tileSize(config: Config, area: Area): (number, number)
	return area.W / config.Columns, area.L / config.Rows
end

-- Tile `index`'s middle, flat.
local function tileCenter(config: Config, area: Area, index: number): Vector3
	local column, row = cellOf(config, index)
	local width, length = tileSize(config, area)
	return AreaFrame.Point(area, -area.W / 2 + (column - 0.5) * width, -area.L / 2 + (row - 0.5) * length)
end

-- The tile under `point`, kept inside the grid.
local function tileAt(config: Config, area: Area, point: Vector3): (number, number)
	local x, z = AreaFrame.ToLocal(area, point)
	local width, length = tileSize(config, area)
	local column = math.clamp(math.floor((x + area.W / 2) / width) + 1, 1, config.Columns)
	local row = math.clamp(math.floor((z + area.L / 2) / length) + 1, 1, config.Rows)
	return column, row
end

local function warningOf(config: Config, wave: number): number
	local warnings = config.Warnings
	if typeof(warnings) == "table" then
		return warnings[math.min(wave, #warnings)]
	end
	return warnings
end

local function strikesAt(attack, wave: number): number
	return attack.LandsAt + attack.Config.WaveTimes[wave]
end

------------------------------------------------------------------------
-- Server
------------------------------------------------------------------------

local LAYOUTS = { Checker = true, Lanes = true, Path = true, All = true }

function Grid.Validate(config: Config, where: string)
	if not LAYOUTS[config.Layout] then
		error(`{where}: a Grid's Layout must be "Checker", "Lanes", "Path" or "All"`)
	end
	if config.Dodge ~= nil and config.Dodge ~= "Outside" and config.Dodge ~= "Airborne" then
		error(`{where}: its Dodge must be "Outside" or "Airborne"`)
	end
	for _, field in { "Columns", "Rows" } do
		local value = config[field]
		if typeof(value) ~= "number" or value < 1 or value % 1 ~= 0 then
			error(`{where}: its {field} must be a whole number, at least 1`)
		end
	end
	if config.Layout == "Lanes" and (config.Columns > 1) == (config.Rows > 1) then
		error(`{where}: a Lanes Grid is strips: one of Columns and Rows must be 1, the other at least 2`)
	end
	if config.Layout == "Path" and config.Columns <= get(config, "PathWidth") then
		error(`{where}: a Path Grid needs more Columns than its PathWidth, or nothing strikes`)
	end
	if config.Layout == "Checker" and config.Columns * config.Rows < 2 then
		error(`{where}: a Checker Grid needs at least 2 tiles`)
	end
	local times = config.WaveTimes
	if typeof(times) ~= "table" or #times == 0 or times[1] ~= 0 then
		error(`{where}: its WaveTimes must list each wave's seconds after Windup, the first 0`)
	end
	for wave = 2, #times do
		if times[wave] <= times[wave - 1] then
			error(`{where}: its WaveTimes must go up`)
		end
	end
	for wave = 1, #times do
		local warning = warningOf(config, wave)
		if typeof(warning) ~= "number" or warning <= 0 then
			error(`{where}: its Warnings must be above 0`)
		end
	end
	if warningOf(config, 1) > config.Windup then
		error(`{where}: its first warning must fit in its Windup, or the first wave strikes unwarned`)
	end
	local pose = times[#times] + get(config, "HoldTime") + get(config, "SettleTime") + DELAY
	if (config.Recovery or 0) < pose then
		error(`{where}: its Recovery must cover its waves, HoldTime, SettleTime and the drawing delay ({pose}s)`)
	end
	AttackAnimations.Check(config, { "SlamAnimation" }, where)
	local style = get(config, "StrikeStyle")
	if style == "Rise" then
		AttackAssets.Check(config.AssetFolder, get(config, "SpikeAsset"), where)
	elseif style == "Bolt" then
		AttackAssets.Check(config.AssetFolder, get(config, "BoltAsset"), where)
	else
		error(`{where}: its StrikeStyle must be "Rise" or "Bolt"`)
	end
end

-- Every tile not in `safe` ([index] = true).
local function allBut(config: Config, safe: { [number]: boolean }): { number }
	local struck = {}
	for index = 1, tileCount(config) do
		if not safe[index] then
			table.insert(struck, index)
		end
	end
	return struck
end

local function checker(config: Config): { { number } }
	local parity = math.random(0, 1)
	local waves = {}
	for wave = 1, #config.WaveTimes do
		local struck = {}
		for index = 1, tileCount(config) do
			local column, row = cellOf(config, index)
			if (column + row + parity + wave) % 2 == 0 then
				table.insert(struck, index)
			end
		end
		waves[wave] = struck
	end
	return waves
end

-- Strips: which way they run, how many, and how wide each is (studs).
local function strips(config: Config, area: Area): (boolean, number, number)
	local byColumn = config.Columns > 1
	local count = if byColumn then config.Columns else config.Rows
	return byColumn, count, (if byColumn then area.W else area.L) / count
end

-- The strip a member stands in.
local function stripOf(config: Config, area: Area, point: Vector3): number
	local column, row = tileAt(config, area, point)
	return if config.Columns > 1 then column else row
end

local function stripTiles(config: Config, strip: number): { number }
	local tiles = {}
	for index = 1, tileCount(config) do
		local column, row = cellOf(config, index)
		if (if config.Columns > 1 then column else row) == strip then
			table.insert(tiles, index)
		end
	end
	return tiles
end

local function lanes(config: Config, area: Area, context): { { number } }
	local _, count, width = strips(config, area)
	local safeCount = math.min(get(config, "SafeCount"), count - 1)
	local waves = {}
	local safe: { number } = {}

	-- Wave 1: a safe strip within reach of every member, then any others.
	local reachStrips = math.max(1, math.floor(AreaFrame.Reach(warningOf(config, 1)) / width))
	for _, target in context.Targets do
		local own = stripOf(config, area, target.Root.Position)
		local covered = false
		for _, strip in safe do
			covered = covered or math.abs(strip - own) <= reachStrips
		end
		if not covered and #safe < math.max(safeCount, #context.Targets) then
			local low, high = math.max(1, own - reachStrips), math.min(count, own + reachStrips)
			table.insert(safe, math.random(low, high))
		end
	end
	while #safe < safeCount do
		local strip = math.random(count)
		if not table.find(safe, strip) then
			table.insert(safe, strip)
		end
	end

	for wave = 1, #config.WaveTimes do
		if wave > 1 then
			-- Each safe strip moves on, no further than a player can run in
			-- this wave's warning; with too short a warning to cross a whole
			-- strip, it stays put.
			local shift = math.min(math.floor(AreaFrame.Reach(warningOf(config, wave)) / width), get(config, "MaxSafeShift"))
			for i, strip in safe do
				local step = if shift >= 1 then math.random(1, shift) * (if math.random() < 0.5 then 1 else -1) else 0
				local moved = strip + step
				if moved < 1 or moved > count then
					moved = strip - step
				end
				safe[i] = math.clamp(moved, 1, count)
			end
		end
		local spared = {}
		for _, strip in safe do
			for _, index in stripTiles(config, strip) do
				spared[index] = true
			end
		end
		waves[wave] = allBut(config, spared)
	end
	return waves
end

-- A path PathWidth tiles wide winding along the area's length: the first
-- column of each row's stretch.
local function windingPath(config: Config): { number }
	local pathWidth = math.min(get(config, "PathWidth"), config.Columns)
	local last = config.Columns - pathWidth + 1
	local columns = {}
	local column = math.random(1, last)
	for row = 1, config.Rows do
		columns[row] = column
		column = math.clamp(column + math.random(-1, 1), 1, last)
	end
	return columns
end

local function path(config: Config, area: Area, context): { { number } }
	local pathWidth = math.min(get(config, "PathWidth"), config.Columns)
	local last = config.Columns - pathWidth + 1
	local width = tileSize(config, area)
	local columns = windingPath(config)
	local waves = {}
	-- Tiles kept safe for members the path missed (an island), checked again
	-- every wave against the moved path.
	local islands: { number } = {}
	for wave = 1, #config.WaveTimes do
		if wave > 1 then
			-- Sideways by its own width if a player can get there in time,
			-- else by one tile, bouncing off the edges.
			local shift = if pathWidth * width <= AreaFrame.Reach(warningOf(config, wave)) then pathWidth else 1
			local sign = if math.random() < 0.5 then 1 else -1
			for row, column in columns do
				local moved = column + shift * sign
				if moved < 1 or moved > last then
					moved = column - shift * sign
				end
				columns[row] = math.clamp(moved, 1, last)
			end
		end
		local spared = {}
		for row, column in columns do
			for offset = 0, pathWidth - 1 do
				spared[indexOf(config, column + offset, row)] = true
			end
		end
		-- A member the path passes out of reach of keeps their own tile, and
		-- keeps it in later waves while the moved path is still out of reach
		-- of it (they're presumably still standing there).
		local reach = AreaFrame.Reach(warningOf(config, wave))
		local function outOfReach(position: Vector3): boolean
			for index in spared do
				if (tileCenter(config, area, index) - position).Magnitude <= reach then
					return false
				end
			end
			return true
		end
		if wave == 1 then
			for _, target in context.Targets do
				local position = target.Root.Position * Vector3.new(1, 0, 1)
				if outOfReach(position) then
					table.insert(islands, indexOf(config, tileAt(config, area, position)))
				end
			end
		else
			for i = #islands, 1, -1 do
				if not outOfReach(tileCenter(config, area, islands[i])) then
					table.remove(islands, i)
				end
			end
		end
		for _, index in islands do
			spared[index] = true
		end
		waves[wave] = allBut(config, spared)
	end
	return waves
end

function Grid.Plan(enemy, config: Config, context)
	if #context.Targets == 0 then
		return nil
	end
	local area = AreaFrame.FromBounds(context.Bounds)
	local waves
	if config.Layout == "All" then
		waves = {}
		for wave = 1, #config.WaveTimes do
			waves[wave] = allBut(config, {})
		end
	elseif config.Layout == "Checker" then
		waves = checker(config)
	elseif config.Layout == "Lanes" then
		waves = lanes(config, area, context)
	else
		waves = path(config, area, context)
	end
	return { X = enemy.Position.X, Z = enemy.Position.Z, DirX = enemy.Facing.X, DirZ = enemy.Facing.Z, Area = area, Waves = waves }
end

-- Stands still through every wave.
function Grid.Step(enemy, attack)
	local plan = attack.Plan
	HoldStill(enemy, plan, plan.DirX, plan.DirZ)
end

------------------------------------------------------------------------
-- Both
------------------------------------------------------------------------

function Grid.Hazards(attack)
	local config, plan = attack.Config, attack.Plan
	local width, length = tileSize(config, plan.Area)
	local back = AreaFrame.Back(plan.Area)
	local hold = math.max(get(config, "StrikeHold"), CombatConfig.HAZARDS.INSTANT)
	local count = tileCount(config)
	local hazards = {}
	for wave, struck in plan.Waves do
		local at = strikesAt(attack, wave)
		for _, index in struck do
			local center = tileCenter(config, plan.Area, index)
			hazards[(wave - 1) * count + index] = {
				Shape = "Box",
				Center = center,
				Direction = back,
				Length = length,
				Width = width,
				From = at,
				To = at + hold,
				Dodge = config.Dodge,
				Damage = config.Damage,
				Group = `Wave{wave}`,
				KnockGroup = `Wave{wave}`,
				KnockFrom = center,
			}
		end
	end
	return hazards
end

------------------------------------------------------------------------
-- Client
------------------------------------------------------------------------

-- The safe look: the attack's telegraph colours, green.
local function safeLook(config: Config)
	return {
		TelegraphColor = get(config, "SafeColor"),
		TelegraphTransparency = get(config, "TelegraphTransparency"),
		TelegraphFillTransparency = get(config, "TelegraphFillTransparency"),
	}
end

-- One tile's warning, lying on the ground over it, filling along its length.
local function tileStrip(enemy, look, config: Config, area: Area, index: number)
	local center = tileCenter(config, area, index)
	local width, length = tileSize(config, area)
	local back = AreaFrame.Back(area)
	local start = center - back * (length / 2)
	local ground = Vector3.new(start.X, enemy:GroundAt(center.X, center.Z), start.Z)
	return GroundStrip.new(look, ground, back, length, width)
end

-- Wave `wave`'s warning: its struck tiles red, and with ShowSafe the rest green.
local function warn(enemy, attack, wave: number)
	local config, plan = attack.Config, attack.Plan
	local strips = {}
	local struck = {}
	for _, index in plan.Waves[wave] do
		struck[index] = true
		table.insert(strips, tileStrip(enemy, config, config, plan.Area, index))
	end
	if get(config, "ShowSafe") then
		local look = safeLook(config)
		for index = 1, tileCount(config) do
			if not struck[index] then
				table.insert(strips, tileStrip(enemy, look, config, plan.Area, index))
			end
		end
	end
	return strips
end

-- Points about AssetSpacing studs apart across a tile (kept off its edges),
-- fewer when a wave would throw up more than MaxAssetsPerWave in all.
local function propPoints(config: Config, area: Area, index: number, tilesInWave: number): { Vector3 }
	local width, length = tileSize(config, area)
	local spacing = get(config, "AssetSpacing")
	local columns = math.max(1, math.floor(width / spacing + 0.5))
	local rows = math.max(1, math.floor(length / spacing + 0.5))
	local cap = math.max(1, math.floor(get(config, "MaxAssetsPerWave") / math.max(tilesInWave, 1)))
	while columns * rows > cap and (columns > 1 or rows > 1) do
		if rows >= columns then
			rows -= 1
		else
			columns -= 1
		end
	end
	local center = tileCenter(config, area, index)
	local right, back = AreaFrame.Right(area), AreaFrame.Back(area)
	local inset = 1 - get(config, "TileInset") * 2
	local points = {}
	for i = 1, columns do
		for j = 1, rows do
			local x = ((i - 0.5) / columns - 0.5 + (math.random() - 0.5) * 0.3 / columns) * width * inset
			local z = ((j - 0.5) / rows - 0.5 + (math.random() - 0.5) * 0.3 / rows) * length * inset
			table.insert(points, center + right * x + back * z)
		end
	end
	return points
end

-- Wave `wave` striking: props on every struck tile, one landing nearby.
local function strike(enemy, attack, wave: number)
	local config, plan = attack.Config, attack.Plan
	local struck = plan.Waves[wave]
	local style = get(config, "StrikeStyle")
	local nearest, nearestDistance = nil, math.huge
	for _, index in struck do
		for _, point in propPoints(config, plan.Area, index, #struck) do
			local ground = Vector3.new(point.X, enemy:GroundAt(point.X, point.Z), point.Z)
			if style == "Bolt" then
				Spikes.Bolt(config, ground)
			else
				Spikes.Raise(config, ground)
			end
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

local function clearWarning(state, wave: number)
	for _, strip in state.Warnings[wave] or {} do
		strip:Destroy()
	end
	state.Warnings[wave] = nil
end

function Grid.Draw(enemy, attack, clock: number, now: number): (CFrame?, boolean)
	local config, state = attack.Config, attack.State
	local waves = #config.WaveTimes
	if not state.Warnings then
		state.Warnings, state.Warned, state.Struck = {}, {}, 0
	end

	-- Warnings by the server's time, so every player sees them at once.
	for wave = 1, waves do
		local at = strikesAt(attack, wave)
		local window = warningOf(config, wave)
		if clock >= at then
			clearWarning(state, wave)
		elseif now >= at - window then
			if not state.Warned[wave] then
				state.Warned[wave] = true
				state.Warnings[wave] = warn(enemy, attack, wave)
			end
			for _, strip in state.Warnings[wave] or {} do
				strip:SetProgress((now - (at - window)) / window)
			end
		end
	end
	-- Strikes on the clock the body is drawn at, so the first lands as the fists do.
	while state.Struck < waves and clock >= strikesAt(attack, state.Struck + 1) do
		state.Struck += 1
		strike(enemy, attack, state.Struck)
	end

	local glowing = WindupGlow.Update(enemy, attack, clock)
	if clock < attack.StartAt then
		return nil, false
	end
	local holdUntil = strikesAt(attack, waves) + get(config, "HoldTime")
	local finished = clock >= holdUntil + get(config, "SettleTime") and state.Struck >= waves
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

function Grid.Stop(enemy, attack)
	local state = attack.State
	for wave in state.Warnings or {} do
		clearWarning(state, wave)
	end
	AttackAnimations.StopAll(enemy, state)
	Arms.Lower(state.Arms)
	WindupGlow.Stop(enemy)
end

return Grid
