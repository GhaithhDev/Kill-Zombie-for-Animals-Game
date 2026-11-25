--[[
	WorldBossService

	The server-wide boss fight: its schedule, who's in it, its arena, its
	boss's shield and objective, and how it ends. The boss itself is an
	enemy of an event fight in EncounterService (StartEvent), so it moves,
	attacks and takes hits exactly like an area boss, and every enemy attack
	kind works for it.

	Phases (mirrored to clients through ReplicatedStorage.WorldBossState):
	  Idle      waiting for the next fight
	  Warning   the join window (WARNING_TIME). The boss for this fight is
	            picked from Pool and its arena is cloned in from
	            ServerStorage.ServerAssets.BossArenas, where it was built;
	            joiners wait in it. With nobody joined it goes straight back
	            to Idle.
	  Intro     the boss is spawned and makes its entrance (its
	            EntranceAttack) while every participant's client plays the
	            intro cutscene (WorldBossController). Its objective starts
	            (Objectives/<name>: the Cagebreaker's rescue cages) and it's
	            shielded (EncounterService.SetHittable) until that's done.
	  Fighting  until the boss dies (Defeated) or FightTime runs out (Escaped)
	  Defeated / Escaped   END_TIME for the moment to land, then everyone
	            still in the arena is sent back to where they joined from,
	            and the arena is removed.

	The arena is sealed: the Join button is the only way in, and the Leave
	button or giving up after dying are the only ways out. A participant who
	dies gets the death popup (RespawnService, through RegisterDeathSite):
	Revive puts them back where they fell, still in the fight; Give Up, its
	timer running out, or nothing to buy respawns them and sends them to the
	hub (Workspace.Functional.GoHomeSpot), out of the fight. The fight only
	ends for want of players once nobody is left in it, dead or alive; when
	it ends, anyone still on the popup is sent home the same way. Damage per player (EncounterService's
	OnHit) feeds the leaderboard; the boss's health is copied to the state for
	the HUD.

	WorldBossState attributes: Phase, PhaseEndsAt, BossKey, BossName,
	BossHealth, BossMaxHealth, Shielded, ObjectiveDone, ObjectiveTotal,
	EncounterId, BossEnemyId. The arena is Workspace.WorldBossArena while a
	fight is on.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local EnemiesConfig = require(ReplicatedStorage.Shared.Configs.EnemiesConfig)
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local WorldBossConfig = require(ReplicatedStorage.Shared.Configs.WorldBossConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Signal = require(ReplicatedStorage.Shared.Packages.Signal)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Modules
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Services
local CharacterMover = require(ServerScriptService.Server.World.CharacterMover)
local EncounterService = require(ServerScriptService.Server.Combat.EncounterService)
local MonetizationService = require(ServerScriptService.Server.Monetization.MonetizationService)
local RespawnService = require(ServerScriptService.Server.Combat.RespawnService)
local TrapService = require(ServerScriptService.Server.Combat.TrapService)
local WorldBossRewards = require(ServerScriptService.Server.Combat.WorldBossRewards)

local Objectives = {}
for _, module in script.Parent.WorldBossObjectives:GetChildren() do
	if module:IsA("ModuleScript") then
		Objectives[module.Name] = require(module) :: any
	end
end

local IN_WORLD_BOSS_ATTRIBUTE = "InWorldBoss"
local ARENA_NAME = "WorldBossArena"
local FLAT = Vector3.new(1, 0, 1)

-- A missing arena or objective would break a fight minutes in; stop at load.
for key, boss in WorldBossConfig.Bosses do
	if not EnemiesConfig.Items[boss.Enemy] then
		error(`WorldBossConfig.Bosses.{key}: its Enemy "{boss.Enemy}" isn't an EnemiesConfig entry`)
	end
	if boss.Objective and not Objectives[boss.Objective] then
		error(`WorldBossConfig.Bosses.{key}: no objective module "{boss.Objective}" in WorldBossObjectives`)
	end
end

type Participant = {
	ReturnCFrame: CFrame,
}

-- The fight being set up or run, from the join window on.
type Fight = {
	Key: string,
	Boss: WorldBossConfig.Boss,
	Arena: Model,
	EncounterId: number?,
	BossId: number?,
	StopObjective: (() -> ())?,
}

local WorldBossService = {}

-- Fires (players) when a world boss is defeated, with everyone still in the
-- fight (BadgesService awards its badge).
WorldBossService.Defeated = Signal.new()

local state: Folder
local phase = "Idle"
local phaseEndsAt = 0
local fight: Fight? = nil
-- The boss the next join window opens for, picked as the wait starts so the
-- countdown can name it.
local nextKey: string = WorldBossConfig.PickBoss()
local participants: { [Player]: Participant } = {}
-- Players being sent home, until the teleport lands.
local returning: { [Player]: boolean } = {}
local lastRequestAt: { [Player]: number } = {}
-- Skips bought while a fight was already coming or running, by the buyer's
-- name: each one skips a later wait, in order, so nobody pays for nothing.
-- Kept in memory only (a server shutting down loses them).
local queuedSkips: { string } = {}
local lastSkipAt: { [Player]: number } = {}
-- What each player has done this fight (damage to the boss, animals freed,
-- enemies killed), kept after they leave it, for the rewards at its end.
local statsBy: { [Player]: WorldBossRewards.Stats } = {}
local healthAccumulator = 0

------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function getLivingRoot(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return nil
	end
	return character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function setPhase(newPhase: string, duration: number)
	phase = newPhase
	phaseEndsAt = now() + duration
	state:SetAttribute("Phase", newPhase)
	state:SetAttribute("PhaseEndsAt", phaseEndsAt)
end

local function nextInterval(): number
	if RunService:IsStudio() and WorldBossConfig.STUDIO_INTERVAL then
		return WorldBossConfig.STUDIO_INTERVAL
	end
	return math.random(WorldBossConfig.MIN_INTERVAL, WorldBossConfig.MAX_INTERVAL)
end

local function participantList(): { Player }
	local list = {}
	for player in participants do
		table.insert(list, player)
	end
	return list
end

local function arenaPart(name: string): BasePart
	local current = fight :: Fight
	return current.Arena:FindFirstChild(name) :: BasePart
end

------------------------------------------------------------------------
-- The arena
------------------------------------------------------------------------

-- Clones the boss's arena into Workspace where it was built.
local function loadArena(boss: WorldBossConfig.Boss): Model?
	local assets = ServerStorage:FindFirstChild("ServerAssets")
	local folder = assets and assets:FindFirstChild("BossArenas")
	local template = folder and folder:FindFirstChild(boss.Arena) :: Model?
	if not template then
		warn(`WorldBossService: no ServerStorage.ServerAssets.BossArenas.{boss.Arena}`)
		return nil
	end
	for _, name in { "Bounds", "BossSpawn", "PlayerSpawn" } do
		if not template:FindFirstChild(name) then
			warn(`WorldBossService: BossArenas.{boss.Arena} has no {name}`)
			return nil
		end
	end
	local arena = template:Clone()
	arena.Name = ARENA_NAME
	arena.Parent = Workspace
	return arena
end

------------------------------------------------------------------------
-- Participants
------------------------------------------------------------------------

local function removeParticipant(player: Player, sendBack: boolean)
	local participant = participants[player]
	if not participant then
		return
	end
	participants[player] = nil
	player:SetAttribute(IN_WORLD_BOSS_ATTRIBUTE, nil)
	TrapService.Release(player)
	local current = fight
	if current and current.EncounterId then
		EncounterService.RefreshEvent(current.EncounterId, { player })
	end

	if sendBack then
		-- Joining again before this trip lands would save a spot inside the
		-- arena as the way home, so onJoin waits for it.
		returning[player] = true
		task.spawn(function()
			CharacterMover.Move(player, participant.ReturnCFrame)
			returning[player] = nil
		end)
	end
end

-- Join and Leave each teleport (and stream) on the server, so one player
-- can't ask more often than REQUEST_COOLDOWN.
local function tooSoon(player: Player): boolean
	local clock = os.clock()
	if clock - (lastRequestAt[player] or -math.huge) < WorldBossConfig.REQUEST_COOLDOWN then
		return true
	end
	lastRequestAt[player] = clock
	return false
end

local function onJoin(player: Player)
	if phase ~= "Warning" or not fight then
		Notify.Send(player, "error", WorldBossConfig.JOIN_CLOSED_TEXT)
		return
	end
	if participants[player] or returning[player] or tooSoon(player) then
		return
	end
	local root = getLivingRoot(player)
	if not root then
		Notify.Send(player, "error", WorldBossConfig.JOIN_DEAD_TEXT)
		return
	end
	-- Dying doesn't take them out: the death popup decides (deathSite).
	local participant: Participant = { ReturnCFrame = root.CFrame }
	participants[player] = participant
	statsBy[player] = statsBy[player] or { Damage = 0, Rescued = 0, Kills = 0 }
	player:SetAttribute(IN_WORLD_BOSS_ATTRIBUTE, true)

	-- A row across PlayerSpawn's middle: 0, +1, -1, +2... spacings across,
	-- kept inside the part.
	local spawnArea = arenaPart("PlayerSpawn")
	local slot = #participantList() - 1
	local side = if slot % 2 == 1 then 1 else -1
	local across = math.ceil(slot / 2) * side * WorldBossConfig.PLAYER_SPACING
	local halfWidth = spawnArea.Size.X / 2 - 2
	across = math.clamp(across, -halfWidth, halfWidth)
	local destination = spawnArea.CFrame:PointToWorldSpace(Vector3.new(across, spawnArea.Size.Y / 2 + 3, 0))
	local bossSpawn = arenaPart("BossSpawn").Position
	task.spawn(CharacterMover.Move, player, CFrame.lookAt(destination, Vector3.new(bossSpawn.X, destination.Y, bossSpawn.Z)))
end

local function onLeave(player: Player)
	if not participants[player] or tooSoon(player) or not getLivingRoot(player) then
		return
	end
	removeParticipant(player, true)
end

-- Where a player who gave up goes: the hub's Go Home spot, else the
-- place's spawn.
local function hubCFrame(): CFrame?
	local spot = Workspace:FindFirstChild("Functional") and Workspace.Functional:FindFirstChild("GoHomeSpot")
	if spot and spot:IsA("BasePart") then
		return spot.CFrame + Vector3.new(0, spot.Size.Y / 2 + WorldBossConfig.HUB_LIFT, 0)
	end
	local spawn = Workspace:FindFirstChildWhichIsA("SpawnLocation", true)
	return spawn and spawn.CFrame + Vector3.new(0, WorldBossConfig.HUB_LIFT, 0)
end

-- A participant's death, as RespawnService asks about it: they can be
-- revived into the fight while it's on; giving up takes them out of it and
-- home.
local function deathSite(player: Player): RespawnService.DeathSite?
	if not participants[player] then
		return nil
	end
	return {
		CanRevive = function(): boolean
			return participants[player] ~= nil and fight ~= nil and (phase == "Warning" or phase == "Intro" or phase == "Fighting")
		end,
		OnGaveUp = function(given: Player)
			removeParticipant(given, false)
			local home = hubCFrame()
			if home then
				task.spawn(CharacterMover.Move, given, home)
			end
		end,
	}
end

------------------------------------------------------------------------
-- Results and health
------------------------------------------------------------------------

-- Pays everyone who fought and shows each of them the results screen.
local function sendResults(result: string)
	local rows = WorldBossRewards.Pay(statsBy, participants, result)
	local remote = Net:RemoteEvent(RemoteConfig.WorldBoss.Results.Name)
	for _, row in rows do
		local player = Players:GetPlayerByUserId(row.UserId)
		if player then
			remote:FireClient(player, result, rows, row.Tokens)
		end
	end
	table.clear(statsBy)
end

local function copyHealth()
	local current = fight
	if not current or not current.BossId then
		return
	end
	local health, maxHealth = EncounterService.GetEnemyHealth(current.BossId)
	if health and maxHealth then
		state:SetAttribute("BossHealth", math.max(health, 0))
		state:SetAttribute("BossMaxHealth", maxHealth)
	end
end

------------------------------------------------------------------------
-- The boss
------------------------------------------------------------------------

local function setShielded(shielded: boolean)
	local current = fight
	state:SetAttribute("Shielded", shielded)
	if current and current.EncounterId and current.BossId then
		EncounterService.SetHittable(current.EncounterId, current.BossId, not shielded)
	end
end

local function endFight(result: "Defeated" | "Escaped")
	local current = fight
	if current then
		if current.StopObjective then
			current.StopObjective()
			current.StopObjective = nil
		end
		if current.EncounterId then
			if result == "Defeated" then
				-- The boss's minions drop with it.
				EncounterService.KillAll(current.EncounterId)
			else
				-- It escapes, and everything it brought goes with it.
				EncounterService.EndEvent(current.EncounterId, "Escaped")
				current.EncounterId = nil
			end
		end
	end
	for player in participants do
		TrapService.Release(player)
	end
	setPhase(result, WorldBossConfig.END_TIME)
	sendResults(result)
	if result == "Defeated" then
		local fighters = {}
		for player in participants do
			table.insert(fighters, player)
		end
		WorldBossService.Defeated:Fire(fighters)
	end
end

local function onHit(player: Player, enemyId: number, damage: number)
	local current = fight
	if not current or enemyId ~= current.BossId or not participants[player] then
		return
	end
	local stats = statsBy[player]
	if stats then
		stats.Damage += damage
	end
end

local function onKilled(enemyId: number, killer: Player?)
	local current = fight
	local stats = killer and statsBy[killer]
	if stats then
		stats.Kills += 1
	end
	-- An unshielded boss can fall during its intro too.
	if current and enemyId == current.BossId and (phase == "Intro" or phase == "Fighting") then
		state:SetAttribute("BossHealth", 0)
		endFight("Defeated")
	end
end

-- The event fight, the boss making its entrance, and its objective.
local function startBoss(current: Fight)
	local boss = current.Boss
	local bounds = arenaPart("Bounds")
	local spawnPart = arenaPart("BossSpawn")
	local playerSpawn = arenaPart("PlayerSpawn").Position

	current.EncounterId = EncounterService.StartEvent({
		Name = "WorldBoss",
		CFrame = bounds.CFrame,
		Size = bounds.Size,
		Members = participantList,
		HealthPerExtraMember = boss.HealthPerExtraMember,
		OnHit = onHit,
		OnKilled = onKilled,
	})
	local encounterId = current.EncounterId :: number
	local facing = (playerSpawn - spawnPart.Position) * FLAT
	current.BossId = EncounterService.SpawnIn(encounterId, boss.Enemy, spawnPart.Position, true, facing)
	state:SetAttribute("EncounterId", encounterId)
	state:SetAttribute("BossEnemyId", current.BossId)
	if not current.BossId then
		warn(`WorldBossService: couldn't spawn {boss.Enemy}`)
		return
	end
	EncounterService.ForceAttack(encounterId, current.BossId, boss.EntranceAttack)

	local objective = boss.Objective and Objectives[boss.Objective]
	if not objective then
		setShielded(false)
		return
	end
	setShielded(true)
	current.StopObjective = objective.Begin({
		Arena = current.Arena,
		Boss = boss,
		IsParticipant = function(player: Player): boolean
			return participants[player] ~= nil
		end,
		Participants = participantList,
		OnRescued = function(player: Player)
			local stats = statsBy[player]
			if stats then
				stats.Rescued += 1
			end
		end,
		OnProgress = function(done: number, total: number)
			state:SetAttribute("ObjectiveDone", done)
			state:SetAttribute("ObjectiveTotal", total)
		end,
		OnComplete = function()
			if fight == current then
				setShielded(false)
			end
		end,
	})
end

------------------------------------------------------------------------
-- Phases
------------------------------------------------------------------------

local function clearFightState()
	for _, name in { "BossHealth", "BossMaxHealth", "Shielded", "ObjectiveDone", "ObjectiveTotal", "EncounterId", "BossEnemyId" } do
		state:SetAttribute(name, nil)
	end
end

-- Picks the boss for the next fight and names it on the countdown.
local function pickNext()
	nextKey = WorldBossConfig.PickBoss()
	state:SetAttribute("BossKey", nextKey)
	state:SetAttribute("BossName", WorldBossConfig.Bosses[nextKey].Name)
end

-- Opens the join window. False if the boss's arena is missing (it waits
-- for the next one).
local function startWarning(): boolean
	local key = nextKey
	local boss = WorldBossConfig.Bosses[key]
	local arena = loadArena(boss)
	if not arena then
		pickNext()
		setPhase("Idle", nextInterval())
		return false
	end
	table.clear(statsBy)
	fight = { Key = key, Boss = boss, Arena = arena }
	clearFightState()
	state:SetAttribute("BossKey", key)
	state:SetAttribute("BossName", boss.Name)
	state:SetAttribute("BossMaxHealth", EnemiesConfig.Items[boss.Enemy].MaxHealth)
	state:SetAttribute("BossHealth", EnemiesConfig.Items[boss.Enemy].MaxHealth)
	setPhase("Warning", WorldBossConfig.WARNING_TIME)
	return true
end

local function startIntro()
	local current = fight :: Fight
	setPhase("Intro", current.Boss.Intro.Time)
	startBoss(current)
	copyHealth()
end

local function startFight()
	local current = fight :: Fight
	if not current.BossId then
		-- The boss never spawned: nothing was fought, so nobody is paid.
		table.clear(statsBy)
		endFight("Escaped")
		return
	end
	setPhase("Fighting", current.Boss.FightTime)
end

local function finishFight()
	local current = fight
	for _, player in participantList() do
		-- Anyone still on the death popup goes home through it; the living
		-- go back to where they joined from.
		if not RespawnService.GiveUp(player) then
			removeParticipant(player, getLivingRoot(player) ~= nil)
		end
	end
	if current then
		if current.StopObjective then
			current.StopObjective()
		end
		if current.EncounterId then
			EncounterService.EndEvent(current.EncounterId, "Removed")
		end
		current.Arena:Destroy()
	end
	fight = nil
	clearFightState()
	pickNext()
	local skippedBy = table.remove(queuedSkips, 1)
	setPhase("Idle", if skippedBy then 0 else nextInterval())
	if skippedBy then
		Notify.All("info", TextTemplate.Fill(WorldBossConfig.SKIP.SKIPPED_ALL, { name = skippedBy }))
	end
end

------------------------------------------------------------------------
-- Skipping the wait (the SkipBossWait developer product)
------------------------------------------------------------------------

local SKIP = WorldBossConfig.SKIP

local function onSkipBought(player: Player)
	if phase == "Idle" and startWarning() then
		Notify.All("info", TextTemplate.Fill(SKIP.SKIPPED_ALL, { name = player.DisplayName }))
	else
		-- A fight is already coming (or this one couldn't start): the next
		-- wait is skipped instead, so nobody pays for nothing.
		table.insert(queuedSkips, player.DisplayName)
		Notify.Send(player, "info", SKIP.QUEUED)
	end
end

local function onRequestSkip(player: Player)
	-- Its own cooldown, so a free Studio skip never eats the Join after it.
	local clock = os.clock()
	if clock - (lastSkipAt[player] or -math.huge) < WorldBossConfig.REQUEST_COOLDOWN then
		return
	end
	lastSkipAt[player] = clock
	if phase ~= "Idle" then
		Notify.Send(player, "error", SKIP.NOT_NOW)
		return
	end
	local productId = MonetizationConfig.DevProducts.SkipBossWait
	if productId > 0 then
		MonetizationService.PromptPurchaseById(player, productId)
	elseif RunService:IsStudio() then
		onSkipBought(player)
	else
		Notify.Send(player, "error", SKIP.UNAVAILABLE)
	end
end

local function onHeartbeat(dt: number)
	local clock = now()
	if phase == "Idle" then
		if clock >= phaseEndsAt then
			startWarning()
		end
	elseif phase == "Warning" then
		if clock >= phaseEndsAt then
			if next(participants) then
				startIntro()
			else
				finishFight()
			end
		end
	elseif (phase == "Intro" or phase == "Fighting") and not next(participants) then
		-- Everyone left or died, and nobody can join any more: end it now
		-- rather than keep a fight nobody can reach running for minutes.
		-- Whoever freed animals or hurt the boss before giving up is still paid.
		sendResults("Escaped")
		finishFight()
	elseif phase == "Intro" then
		if clock >= phaseEndsAt then
			startFight()
		end
	elseif phase == "Fighting" then
		if clock >= phaseEndsAt then
			endFight("Escaped")
			return
		end
	elseif clock >= phaseEndsAt then
		finishFight()
	end

	if phase == "Intro" or phase == "Fighting" then
		healthAccumulator += dt
		if healthAccumulator >= WorldBossConfig.HEALTH_INTERVAL then
			healthAccumulator = 0
			copyHealth()
		end
	end
end

local function onSpawnNow(player: Player)
	if not RunService:IsStudio() then
		return
	end
	-- Opens the join window now; pressed again during it, closes it early
	-- (an empty window ends with no fight, as when it runs out).
	if phase == "Idle" then
		startWarning()
	elseif phase == "Warning" then
		phaseEndsAt = now()
	else
		Notify.Send(player, "error", WorldBossConfig.ALREADY_RUNNING_TEXT)
	end
end

function WorldBossService.Start()
	state = Instance.new("Folder")
	state.Name = "WorldBossState"
	state.Parent = ReplicatedStorage

	pickNext()
	setPhase("Idle", nextInterval())

	Net:Connect(RemoteConfig.WorldBoss.Join.Name, onJoin)
	Net:Connect(RemoteConfig.WorldBoss.Leave.Name, onLeave)
	Net:Connect(RemoteConfig.WorldBoss.SpawnNow.Name, onSpawnNow)
	Net:Connect(RemoteConfig.WorldBoss.RequestSkip.Name, onRequestSkip)
	RespawnService.RegisterDeathSite(deathSite)
	if MonetizationConfig.DevProducts.SkipBossWait > 0 then
		MonetizationService.RegisterConsumable(MonetizationConfig.DevProducts.SkipBossWait, onSkipBought)
	end

	RunService.Heartbeat:Connect(onHeartbeat)
	Players.PlayerRemoving:Connect(function(player)
		removeParticipant(player, false)
		statsBy[player] = nil
		returning[player] = nil
		lastRequestAt[player] = nil
		lastSkipAt[player] = nil
	end)
end

return WorldBossService
