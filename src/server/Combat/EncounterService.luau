--[[
	EncounterService

	Area fights. A fight belongs to a party and an area: walking into an area
	starts one for your party unless it already has one there or has already
	cleared that area on this run (AreaRunService). Walking out doesn't end
	it: with no party member inside it pauses (nothing moves, attacks or is
	sent, and hits on it are refused, so it can't be won from outside), its
	enemies waiting as hurt as they were until someone comes back. It ends Cleared when its last wave is beaten (Cleared fires
	with everyone inside, for the rewards), or Reset when the party's run
	resets, with every member back in the safe zone.

	Enemies exist here only as data: position, health, knockback. The server
	moves them (EnemyBrain) TICK_RATE times a second and sends their positions
	to every member of the owning party, who all see every one of the party's
	fights from anywhere; each client builds and draws its own models
	(EncounterContext). Nobody outside the party receives anything.

	A wave spawns its enemies together; if it has a boss, the boss appears
	once they're all dead, and the wave ends when the boss dies. Enemy health
	is scaled by how many party members are inside (PARTY_HEALTH_PER_EXTRA_
	MEMBER), live: when someone walks in or out, every enemy keeps its health
	percentage under the new maximum.

	Enemies hit back with their Attacks (EnemiesConfig), each run by its kind
	(Shared.Combat.EnemyAttacks). This does what all attacks share: an enemy
	not attacking picks one that's off cooldown and whose kind has a plan
	(by Weight), stops, and every viewer is told (EnemyAttack) so they can
	show it. Windup seconds later the kind says who the hit lands on, and they
	take its Damage and Knockback; the enemy walks again after Recovery.
	Only members standing in the area are attacked. Damage doesn't scale with
	the party.

	A boss can have Phases (EnemiesConfig): when its health first drops below
	a phase's HealthBelow share, it calls off what it's doing and starts that
	phase's attack (the Molten Colossus raising its volcano). An attack set
	Invulnerable can't be hurt from its start to its end (a phase's cutscene).
	A Persistent kind keeps going after the enemy walks on (Background): its
	Step still runs, its hazards still hit and its Obstacles keep enemies out,
	until the enemy dies.

	Regular enemies take turns at their special attacks: at most
	SPECIAL_ATTACK_LIMIT of a fight's are in the middle of one not marked
	Basic at once. An enemy with a DeathAttack (an exploder's blast, a puddle)
	stays in its fight's Remains after it dies until that has gone off where
	it fell and nothing more can come of it. A kind that KillsSelf (an
	exploder's fuse) kills its enemy as it lands. A player held by an attack
	(a Grab) tells the server they broke free (BreakFree), and the attack's
	kind lets go.

	Hits arrive batched from clients. WeaponValidator decides whether each
	swing or shot could have happened, and how many hits it may still claim;
	this checks each target is a living, hittable enemy of the attacker's
	party within reach of where they attacked from (the fire mode's Reach),
	then applies the damage and knockback and tells the party. Targets it
	refuses go back to the attacker in HitsRejected so their prediction can be
	undone.

	A weapon with a Freeze (the Freeze Gun) chills what it hits: an enemy that
	takes its Freeze.Share of max health from such hits without a gap longer
	than FREEZE.CHILL_GAP freezes for Freeze.Duration. A frozen enemy doesn't
	move, turn, attack or get knocked back, and the attack it was in the
	middle of is called off; it can still be hurt. Every viewer is told
	(EnemyFrozen) and draws the ice; it thaws on time with no chill left.

	When parties change (PartyService), fights follow the rules:
	  joining     your fights come with you; one in an area your new party is
	              already fighting in merges into theirs
	  leaving     a fight where you're the only member inside comes with you;
	              you stop seeing the rest
	  disbanding  each fight goes to the member inside it, and every other
	              member inside gets their own copy
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

--//Configs
local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)
local EncounterConfig = require(ReplicatedStorage.Shared.Configs.EncounterConfig)
local EnemiesConfig = require(ReplicatedStorage.Shared.Configs.EnemiesConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Signal = require(ReplicatedStorage.Shared.Packages.Signal)

--//Modules
local DamageMath = require(ReplicatedStorage.Shared.Combat.DamageMath)
local EncounterSnapshot = require(ReplicatedStorage.Shared.Combat.EncounterSnapshot)
local EnemyAttacks = require(ReplicatedStorage.Shared.Combat.EnemyAttacks)
local EnemyBrain = require(ReplicatedStorage.Shared.Combat.EnemyBrain)
local Knock = require(ReplicatedStorage.Shared.Combat.Knock)
local HazardJudge = require(ReplicatedStorage.Shared.Combat.Hazards.Judge)
local Hazards = require(ReplicatedStorage.Shared.Combat.Hazards)

--//Services
local AreaPresence = require(ServerScriptService.Server.Combat.AreaPresence)
local AreaRunService = require(ServerScriptService.Server.Combat.AreaRunService)
local KnockbackService = require(ServerScriptService.Server.Combat.KnockbackService)
local PartyService = require(ServerScriptService.Server.Party.PartyService)
local WeaponValidator = require(ServerScriptService.Server.Combat.WeaponValidator)

local MAX_RECORDS_PER_BATCH = 20
local MAX_TICKS_PER_FRAME = 3
local SPAWN_ATTEMPTS = 12
local FLAT = Vector3.new(1, 0, 1)

local FireModes = {}
for _, module in ReplicatedStorage.Shared.Combat.FireModes:GetChildren() do
	FireModes[module.Name] = require(module)
end

type Phase = "Starting" | "Wave" | "Between" | "BossIncoming" | "Boss"

type Enemy = {
	Id: number,
	Type: string,
	Config: EnemiesConfig.Enemy,
	Encounter: Encounter,
	Position: Vector3,
	Facing: Vector3,
	Knockback: Vector3,
	BaseHealth: number,
	Health: number,
	MaxHealth: number,
	SpawnAt: number,
	HittableAt: number,
	Alive: boolean,
	IsBoss: boolean,
	-- The attack it's in the middle of, if any; it's Rooted while it is.
	Attack: ActiveAttack?,
	-- Attacks with hazards (Shared.Combat.Hazards) whose hits can still come
	-- in, by StartAt: the one it's in, and recent ones whose late reports
	-- are still taken (HazardJudge.OpenUntil).
	OpenAttacks: { [number]: ActiveAttack }?,
	-- [attack name] = when it's off cooldown (from HittableAt until used).
	AttackReadyAt: { [string]: number },
	Rooted: boolean,
	-- Frozen (a weapon's Freeze) until server time FrozenUntil, by the
	-- weapon FrozenBy (for its sounds).
	Frozen: boolean,
	FrozenUntil: number,
	FrozenBy: string?,
	-- Damage from freezing weapons in the current unbroken run, and when the
	-- last of it landed.
	Chill: number,
	ChillAt: number,
	-- The next of its Phases to start (1 first), and whether its health has
	-- dropped below that one's HealthBelow (it starts on the next tick).
	NextPhase: number,
	PhaseDue: boolean,
	-- Persistent attacks still running after it moved on, by StartAt.
	Background: { [number]: ActiveAttack },
	-- Its attacks' cooldowns and its AttackGap are multiplied by this (a
	-- phase can lower it).
	CooldownScale: number,
	-- No new attack before this server time: its AttackGap after the last.
	NextAttackAt: number,
	-- A boost to its walk speed (a Howl): BoostScale times, until server time
	-- BoostUntil. SpeedMultiplier is what EnemyBrain reads this tick.
	BoostUntil: number?,
	BoostScale: number?,
	SpeedMultiplier: number?,
	-- Dead, with its DeathAttack still to start (Remains), DeathFuse seconds
	-- after (default the attack's Windup; 0 for one that blew itself up).
	DeathDue: boolean?,
	DeathFuse: number?,
}

type ActiveAttack = {
	Name: string,
	Config: EnemiesConfig.Attack,
	Kind: any,
	Plan: any,
	StartAt: number,
	-- Its first hit.
	LandsAt: number,
	-- LandsAt plus its Recovery, or its last tick if that's later.
	EndsAt: number,
	-- True from its first hit on.
	Landed: boolean,
	-- Hits still to come (its Ticks, counting down), and when the next one is.
	TicksLeft: number,
	NextTickAt: number,
	-- Players it has already knocked back, so later ticks only hurt them. A
	-- hazard kind keys them by KnockGroup too (Hazards.KnockKeyOf).
	KnockedBack: { [any]: true },
	-- Called off (the enemy froze): its hazards stop hitting.
	Cancelled: boolean?,
	-- HazardJudge's own state (its trail, hits and waiting clear hits).
	[string]: any,
}

-- A party member standing in the area, alive.
type Target = { Player: Player, Root: BasePart }

type Encounter = {
	Id: number,
	PartyId: number,
	Area: AreaPresence.Area,
	WaveIndex: number,
	Phase: Phase,
	-- Server time of the phase's timed step (Starting, Between, BossIncoming).
	NextAt: number,
	Enemies: { [number]: Enemy },
	Alive: number,
	Scale: number,
	-- Players this fight's state has been sent to.
	Viewers: { [Player]: true },
	-- Nobody was inside at the last tick, so it didn't run (see tickEncounter).
	Paused: boolean?,
	-- Dead enemies whose DeathAttack is still due or still running, by id.
	Remains: { [number]: Enemy },
}

local EncounterService = {}

-- (areaName, players): a fight was won; `players` are the party members
-- inside the area at that moment, each of whom earns the area's reward.
EncounterService.Cleared = Signal.new()

local encounters: { [number]: Encounter } = {}
local enemies: { [number]: Enemy } = {}
-- Every fight's Remains by enemy id, for hazard reports on them.
local remains: { [number]: Enemy } = {}
local nextEncounterId = 0
local nextEnemyId = 0

local function serverNow(): number
	return Workspace:GetServerTimeNow()
end

local function remote(name: string): RemoteEvent
	return Net:RemoteEvent(name)
end

local function fireViewers(encounter: Encounter, remoteName: string, ...)
	local event = remote(remoteName)
	for viewer in encounter.Viewers do
		event:FireClient(viewer, ...)
	end
end

local function livingRoot(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function partyEncounter(partyId: number, areaName: string): Encounter?
	for _, encounter in encounters do
		if encounter.PartyId == partyId and encounter.Area.Name == areaName then
			return encounter
		end
	end
	return nil
end

local function membersInside(encounter: Encounter): { Player }
	local inside = {}
	for _, member in PartyService.GetMembers(encounter.PartyId) do
		if AreaPresence.IsInside(member, encounter.Area.Name) then
			table.insert(inside, member)
		end
	end
	return inside
end

local function hasMemberInside(encounter: Encounter): boolean
	for _, member in PartyService.GetMembers(encounter.PartyId) do
		if AreaPresence.IsInside(member, encounter.Area.Name) then
			return true
		end
	end
	return false
end

local function scaleFor(insideCount: number): number
	return 1 + EncounterConfig.PARTY_HEALTH_PER_EXTRA_MEMBER * math.max(0, insideCount - 1)
end

local function floorY(area: AreaPresence.Area): number
	return area.CFrame.Position.Y - area.Size.Y / 2
end

local function currentBoss(encounter: Encounter): string?
	local wave = encounter.Area.Config.Waves[encounter.WaveIndex]
	return wave and wave.Boss
end

------------------------------------------------------------------------
-- What clients are sent
------------------------------------------------------------------------

local function describeEnemy(enemy: Enemy)
	-- Its running Persistent attacks, so a late viewer sees them too (later
	-- updates reach them as they come), and one it's still in the middle of.
	-- A kind's Recap is what has already happened that they still need.
	local now = serverNow()
	local function running(attack: ActiveAttack)
		local recap = if attack.Kind.Recap then attack.Kind.Recap(attack, now) else nil
		return { Name = attack.Name, StartAt = attack.StartAt, LandsAt = attack.LandsAt, Plan = attack.Plan, Recap = recap }
	end
	local background = {}
	for _, attack in enemy.Background do
		table.insert(background, running(attack))
	end
	local current = enemy.Attack
	local persistent = if current and current.Kind.Persistent and not current.Cancelled then running(current) else nil
	return {
		Id = enemy.Id,
		Type = enemy.Type,
		X = enemy.Position.X,
		Z = enemy.Position.Z,
		SpawnAt = enemy.SpawnAt,
		HittableAt = enemy.HittableAt,
		Health = enemy.Health,
		MaxHealth = enemy.MaxHealth,
		IsBoss = enemy.IsBoss,
		FrozenUntil = if enemy.Frozen then enemy.FrozenUntil else nil,
		FrozenBy = if enemy.Frozen then enemy.FrozenBy else nil,
		Background = if #background > 0 then background else nil,
		Persistent = persistent,
	}
end

local function describe(encounter: Encounter)
	local list = {}
	for _, enemy in encounter.Enemies do
		table.insert(list, describeEnemy(enemy))
	end
	return {
		Id = encounter.Id,
		Area = encounter.Area.Name,
		Wave = encounter.WaveIndex,
		Phase = encounter.Phase,
		-- The area box's floor and top, for clients finding the ground under
		-- enemies (or falling back to the floor where it hasn't streamed in).
		FloorY = floorY(encounter.Area),
		TopY = floorY(encounter.Area) + encounter.Area.Size.Y,
		-- The box itself, so a client only aims at fights it stands in.
		AreaCFrame = encounter.Area.CFrame,
		AreaSize = encounter.Area.Size,
		Enemies = list,
	}
end

-- Makes what this player sees match their party's fights: every fight of
-- their party is sent in full, and every other fight they were sent ends for
-- them. All the syncs go out before any of the endings, so an enemy that
-- moved from one fight to another keeps its model on the client.
local function reconcile(player: Player)
	if player.Parent ~= Players then
		return
	end
	local party = PartyService.GetParty(player)
	local partyId = party and party.Id

	local removed = {}
	for _, encounter in encounters do
		local shouldSee = encounter.PartyId == partyId
		if shouldSee and not encounter.Viewers[player] then
			encounter.Viewers[player] = true
			remote(RemoteConfig.Combat.EncounterSync.Name):FireClient(player, describe(encounter))
		elseif not shouldSee and encounter.Viewers[player] then
			encounter.Viewers[player] = nil
			table.insert(removed, encounter.Id)
		end
	end
	for _, encounterId in removed do
		remote(RemoteConfig.Combat.EncounterEnded.Name):FireClient(player, encounterId, "Removed")
	end
end

local function reconcileMembers(partyId: number)
	for _, member in PartyService.GetMembers(partyId) do
		reconcile(member)
	end
end

local function setPhase(encounter: Encounter, phase: Phase, nextAt: number?)
	encounter.Phase = phase
	encounter.NextAt = nextAt or 0
	fireViewers(encounter, RemoteConfig.Combat.EncounterPhase.Name, encounter.Id, {
		Wave = encounter.WaveIndex,
		Phase = phase,
	})
end

------------------------------------------------------------------------
-- Lifecycle
------------------------------------------------------------------------

local function endEncounter(encounter: Encounter, reason: string)
	if encounters[encounter.Id] ~= encounter then
		return
	end
	local inside = membersInside(encounter)
	encounters[encounter.Id] = nil
	for id in encounter.Enemies do
		enemies[id] = nil
	end
	for id in encounter.Remains do
		remains[id] = nil
	end
	fireViewers(encounter, RemoteConfig.Combat.EncounterEnded.Name, encounter.Id, reason)
	table.clear(encounter.Viewers)

	if reason == "Cleared" then
		-- The run first, so the area already counts as cleared (and the next
		-- one as open) for whatever the rewards do.
		AreaRunService.MarkCleared(encounter.PartyId, encounter.Area.Name)
		EncounterService.Cleared:Fire(encounter.Area.Name, inside)
	end
end

local function newEncounter(partyId: number, area: AreaPresence.Area): Encounter
	nextEncounterId += 1
	local encounter: Encounter = {
		Id = nextEncounterId,
		PartyId = partyId,
		Area = area,
		WaveIndex = 0,
		Phase = "Starting",
		NextAt = serverNow() + EncounterConfig.START_DELAY,
		Enemies = {},
		Alive = 0,
		Scale = 1,
		Viewers = {},
		Remains = {},
	}
	encounter.Scale = scaleFor(#membersInside(encounter))
	encounters[encounter.Id] = encounter
	return encounter
end

-- Back to full health for everyone alive in the area as its fight starts
-- (EncounterConfig.FULL_HEAL_ON_START).
local function healMembersInside(encounter: Encounter)
	if not EncounterConfig.FULL_HEAL_ON_START then
		return
	end
	for _, member in membersInside(encounter) do
		local character = member.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health > 0 then
			humanoid.Health = humanoid.MaxHealth
		end
	end
end

-- `heal` only when a player walked in: a fight restarted by a party change
-- (leaving mid-boss) mustn't hand out a free full heal.
local function startEncounter(partyId: number, areaName: string, heal: boolean?)
	local area = AreaPresence.GetArea(areaName)
	if not area or partyEncounter(partyId, areaName) or AreaRunService.IsCleared(partyId, areaName) then
		return
	end
	local encounter = newEncounter(partyId, area)
	if heal then
		healMembersInside(encounter)
	end
	reconcileMembers(partyId)
end

-- Starts a fight where the player is standing, if their party has none there
-- and hasn't cleared it on this run.
local function startWhereStanding(player: Player)
	local party = PartyService.GetParty(player)
	local areaName = AreaPresence.GetStandingArea(player)
	if party and areaName then
		startEncounter(party.Id, areaName)
	end
end

------------------------------------------------------------------------
-- Spawning
------------------------------------------------------------------------

-- A random spot inside the area, as far as it can find from every member
-- inside, up to SPAWN_MIN_DISTANCE.
local function pickSpawnPosition(encounter: Encounter, avoid: { Vector3 }): Vector3
	local area = encounter.Area
	local margin = EncounterConfig.SPAWN_EDGE_MARGIN
	local halfX = math.max(0, area.Size.X / 2 - margin)
	local halfZ = math.max(0, area.Size.Z / 2 - margin)
	local bottom = -area.Size.Y / 2

	local best, bestGap = nil, -1
	for _ = 1, SPAWN_ATTEMPTS do
		local localPosition = Vector3.new((math.random() * 2 - 1) * halfX, bottom, (math.random() * 2 - 1) * halfZ)
		local position = area.CFrame:PointToWorldSpace(localPosition)
		local gap = math.huge
		for _, point in avoid do
			gap = math.min(gap, ((point - position) * FLAT).Magnitude)
		end
		if gap >= EncounterConfig.SPAWN_MIN_DISTANCE then
			return position
		end
		if gap > bestGap then
			best, bestGap = position, gap
		end
	end
	return best :: Vector3
end

local function spawnEnemies(encounter: Encounter, types: { string }, isBoss: boolean)
	local avoid = {}
	for _, member in membersInside(encounter) do
		local root = livingRoot(member)
		if root then
			table.insert(avoid, root.Position)
		end
	end

	local now = serverNow()
	local spawned = {}
	for i, enemyType in types do
		local config = EnemiesConfig.Items[enemyType]
		if not config then
			warn(`EncounterService: no EnemiesConfig entry "{enemyType}" in area {encounter.Area.Name}`)
			continue
		end
		nextEnemyId += 1
		local spawnAt = now + (i - 1) * EncounterConfig.SPAWN_SPACING
		local enemy: Enemy = {
			Id = nextEnemyId,
			Type = enemyType,
			Config = config,
			Encounter = encounter,
			Position = pickSpawnPosition(encounter, avoid),
			Facing = Vector3.new(0, 0, -1),
			Knockback = Vector3.zero,
			BaseHealth = config.MaxHealth,
			Health = config.MaxHealth * encounter.Scale,
			MaxHealth = config.MaxHealth * encounter.Scale,
			SpawnAt = spawnAt,
			HittableAt = spawnAt + CombatConfig.HITTABLE_AFTER,
			Alive = true,
			IsBoss = isBoss,
			Attack = nil,
			AttackReadyAt = {},
			Rooted = false,
			Frozen = false,
			FrozenUntil = 0,
			Chill = 0,
			ChillAt = 0,
			NextPhase = 1,
			PhaseDue = false,
			Background = {},
			CooldownScale = 1,
			NextAttackAt = 0,
		}
		encounter.Enemies[enemy.Id] = enemy
		enemies[enemy.Id] = enemy
		encounter.Alive += 1
		table.insert(spawned, describeEnemy(enemy))
	end
	fireViewers(encounter, RemoteConfig.Combat.EnemiesSpawned.Name, encounter.Id, spawned)
end

local function spawnWave(encounter: Encounter)
	local wave = encounter.Area.Config.Waves[encounter.WaveIndex]
	local types = {}
	for _, group in wave.Enemies do
		for _ = 1, group.Count do
			table.insert(types, group.Type)
		end
	end
	spawnEnemies(encounter, types, false)
end

------------------------------------------------------------------------
-- Deaths
------------------------------------------------------------------------

-- The enemy is dead: out of the fight, whatever it was doing called off.
-- With `goesOff` and a DeathAttack, it stays in the fight's Remains until
-- that has started (the next tick: tickRemains) and played out; `fuse` is
-- seconds from now until it goes off (default its Windup). A Revenge's wipe
-- passes neither, so nothing goes off on the player it brought back.
local function kill(enemy: Enemy, goesOff: boolean?, fuse: number?)
	enemy.Alive = false
	enemy.Health = 0
	local encounter = enemy.Encounter
	encounter.Enemies[enemy.Id] = nil
	encounter.Alive -= 1
	enemies[enemy.Id] = nil
	-- Its attacks die with it (viewers drop them as they see it die).
	if enemy.Attack then
		enemy.Attack.Cancelled = true
	end
	enemy.Attack = nil
	enemy.OpenAttacks = nil
	table.clear(enemy.Background)
	if goesOff and enemy.Config.DeathAttack then
		enemy.DeathDue = true
		enemy.DeathFuse = fuse
		encounter.Remains[enemy.Id] = enemy
		remains[enemy.Id] = enemy
	end
end

local function dropRemains(encounter: Encounter, enemy: Enemy)
	encounter.Remains[enemy.Id] = nil
	if remains[enemy.Id] == enemy then
		remains[enemy.Id] = nil
	end
end

------------------------------------------------------------------------
-- Ticking
------------------------------------------------------------------------

local function finishWave(encounter: Encounter)
	if encounter.WaveIndex >= #encounter.Area.Config.Waves then
		endEncounter(encounter, "Cleared")
	else
		setPhase(encounter, "Between", serverNow() + EncounterConfig.WAVE_DELAY)
	end
end

-- Whether a dead enemy's DeathAttack is still to start, or went off too
-- recently for its hits to be settled (DEATH_ATTACK_CLEAR_WAIT): the wave
-- waits for it, so the last enemy's blast still lands.
local function remainsGoingOff(encounter: Encounter, now: number): boolean
	for _, enemy in encounter.Remains do
		local attack = enemy.Attack
		if enemy.DeathDue or (attack and now < attack.LandsAt + EncounterConfig.DEATH_ATTACK_CLEAR_WAIT) then
			return true
		end
	end
	return false
end

local function advance(encounter: Encounter)
	local now = serverNow()
	local phase = encounter.Phase
	if (phase == "Wave" or phase == "Boss") and encounter.Alive <= 0 and remainsGoingOff(encounter, now) then
		return
	end
	if phase == "Starting" or phase == "Between" then
		if now >= encounter.NextAt then
			encounter.WaveIndex += 1
			setPhase(encounter, "Wave")
			spawnWave(encounter)
		end
	elseif phase == "Wave" then
		if encounter.Alive <= 0 then
			if currentBoss(encounter) then
				setPhase(encounter, "BossIncoming", now + EncounterConfig.BOSS_DELAY)
			else
				finishWave(encounter)
			end
		end
	elseif phase == "BossIncoming" then
		if now >= encounter.NextAt then
			setPhase(encounter, "Boss")
			spawnEnemies(encounter, { currentBoss(encounter) :: string }, true)
		end
	elseif phase == "Boss" then
		if encounter.Alive <= 0 then
			finishWave(encounter)
		end
	end
end

-- Every living enemy keeps its health percentage under the new maximum.
local function rescale(encounter: Encounter, scale: number)
	encounter.Scale = scale
	local changes = {}
	for _, enemy in encounter.Enemies do
		local fraction = enemy.Health / enemy.MaxHealth
		enemy.MaxHealth = enemy.BaseHealth * scale
		enemy.Health = fraction * enemy.MaxHealth
		table.insert(changes, { Id = enemy.Id, Health = enemy.Health, MaxHealth = enemy.MaxHealth })
	end
	if #changes > 0 then
		fireViewers(encounter, RemoteConfig.Combat.EnemyHealth.Name, encounter.Id, changes)
	end
end

local function sendSnapshot(encounter: Encounter, moving: { Enemy })
	if #moving == 0 or next(encounter.Viewers) == nil then
		return
	end
	local entries = table.create(#moving)
	for i, enemy in moving do
		entries[i] = {
			Id = enemy.Id,
			X = enemy.Position.X,
			Z = enemy.Position.Z,
			Yaw = EncounterSnapshot.YawOf(enemy.Facing),
		}
	end
	local event = Net:UnreliableRemoteEvent(RemoteConfig.Combat.EnemySnapshot.Name)
	for _, packet in EncounterSnapshot.Encode(serverNow(), encounter.Id, entries) do
		for viewer in encounter.Viewers do
			event:FireClient(viewer, packet)
		end
	end
end

-- One hit of the attack: its first at LandsAt, then one per tick. The
-- cooldown counts from the last.
local function landAttack(enemy: Enemy, attack: ActiveAttack, context)
	attack.Landed = true
	attack.TicksLeft -= 1
	attack.NextTickAt += attack.Config.TickInterval or 0
	local config = attack.Config
	enemy.AttackReadyAt[attack.Name] = context.Now + config.Cooldown * enemy.CooldownScale

	-- A kind with hazards hits through HazardJudge instead; its ticks only
	-- time the attack and its cooldown.
	if not attack.Kind.Hits then
		return
	end
	for _, player in attack.Kind.Hits(enemy, attack, context) do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not humanoid then
			continue
		end
		humanoid:TakeDamage(config.Damage)
		local knockback = config.Knockback
		if knockback and not attack.KnockedBack[player] then
			attack.KnockedBack[player] = true
			KnockbackService.Throw(character, enemy.Position, knockback.Force, knockback.Up, knockback.Stun)
		end
	end
end

-- A hazard hit on `player` (HazardJudge): the damage, and for a hit the
-- server judged itself, the throw their client still owes (a hit their
-- client judged was thrown there already). Knockback lands once per attack,
-- or once per KnockGroup for hazards that have one.
local function applyHazardHit(enemy: Enemy, attack: ActiveAttack, player: Player, hazard: Hazards.Hazard, byServer: boolean)
	local root = livingRoot(player)
	local humanoid = root and (root.Parent :: Model):FindFirstChildOfClass("Humanoid")
	if not root or not humanoid then
		return
	end
	humanoid:TakeDamage(hazard.Damage)
	local knockback = attack.Config.Knockback
	local knockKey = Hazards.KnockKeyOf(hazard)
	local thrownKey = `{player.UserId}/{knockKey}`
	if knockback and Hazards.Throws(hazard) and not attack.KnockedBack[thrownKey] then
		attack.KnockedBack[thrownKey] = true
		if byServer then
			-- A pulling Knockback sends how far short of the point to stop, which
			-- tells the client to pull rather than throw.
			local from = Hazards.KnockFrom(hazard, root.Position, serverNow() - EncounterConfig.INTERPOLATION_DELAY)
			local stopShort = if knockback.Pull then knockback.StopShort else nil
			remote(RemoteConfig.Combat.Knockback.Name)
				:FireClient(player, enemy.Encounter.Id, enemy.Id, attack.StartAt, from.X, from.Z, knockback.Force, knockback.Up, knockback.Stun, stopShort, knockKey)
		end
	end
end

-- Every open attack's hazards for one tick (HazardJudge.Tick), dropping the
-- ones nothing more can come of.
local function judgeHazards(enemy: Enemy, targets: { Target }, now: number)
	local open = enemy.OpenAttacks
	if not open then
		return
	end
	for startAt, attack in open do
		-- A Persistent attack running on stays open for as long as the enemy lives.
		local running = enemy.Background[startAt] == attack
		if attack.Cancelled or (not running and now > HazardJudge.OpenUntil(enemy, attack)) then
			open[startAt] = nil
		else
			HazardJudge.Tick(enemy, attack, targets, now, applyHazardHit)
		end
	end
end

-- One of the enemy's attacks that's off cooldown and whose kind has a plan
-- for right now, picked at random by Weight. An attack with Weight 0 is never
-- picked.
-- Without `allowSpecial` only its Basic attacks can start (the fight's
-- special-attack turns are all taken: SPECIAL_ATTACK_LIMIT).
local function chooseAttack(enemy: Enemy, context, allowSpecial: boolean): { Name: string, Plan: any }?
	local options = {}
	local total = 0
	-- How many of its Phases have started: an attack can join at one
	-- (FromPhase) or retire at one (UntilPhase), for a harder version later.
	local phasesStarted = enemy.NextPhase - 1
	for name, config in enemy.Config.Attacks :: { [string]: EnemiesConfig.Attack } do
		local weight = config.Weight or 1
		if weight <= 0 or context.Now < (enemy.AttackReadyAt[name] or enemy.HittableAt) then
			continue
		end
		if not allowSpecial and not config.Basic then
			continue
		end
		if (config.FromPhase and phasesStarted < config.FromPhase) or (config.UntilPhase and phasesStarted >= config.UntilPhase) then
			continue
		end
		local plan = EnemyAttacks[config.Kind].Plan(enemy, config, context)
		if plan then
			total += weight
			table.insert(options, { Name = name, Plan = plan, Weight = weight })
		end
	end
	if #options == 0 then
		return nil
	end

	local roll = math.random() * total
	for _, option in options do
		roll -= option.Weight
		if roll <= 0 then
			return option
		end
	end
	return options[#options]
end

-- `cutOff`: it called off what came before (a phase), whose hazards stop;
-- viewers are told, so they stop showing and judging them too.
-- Sets the enemy going with attack `name` from `now`, its first hit
-- `windup` seconds later (default its Windup), kept open for hazard reports.
local function beginAttack(enemy: Enemy, name: string, plan: any, now: number, windup: number?): ActiveAttack
	local config = (enemy.Config.Attacks :: { [string]: EnemiesConfig.Attack })[name]
	local landsAt = now + (windup or config.Windup)
	local attack: ActiveAttack = {
		Name = name,
		Config = config,
		Kind = EnemyAttacks[config.Kind],
		Plan = plan,
		StartAt = now,
		LandsAt = landsAt,
		EndsAt = EnemiesConfig.AttackEnd(config, landsAt),
		Landed = false,
		TicksLeft = config.Ticks or 1,
		NextTickAt = landsAt,
		KnockedBack = {},
	}
	enemy.Attack = attack
	if attack.Kind.Hazards then
		enemy.OpenAttacks = enemy.OpenAttacks or {}
		;(enemy.OpenAttacks :: { [number]: ActiveAttack })[now] = attack
	end
	return attack
end

local function startAttack(encounter: Encounter, enemy: Enemy, name: string, plan: any, now: number, cutOff: boolean?)
	local config = (enemy.Config.Attacks :: { [string]: EnemiesConfig.Attack })[name]
	local landsAt = beginAttack(enemy, name, plan, now).LandsAt
	-- Clients work out the same from its config (EncounterContext).
	if config.Invulnerable then
		enemy.HittableAt = math.max(enemy.HittableAt, (enemy.Attack :: ActiveAttack).EndsAt)
	end
	enemy.Rooted = true
	fireViewers(encounter, RemoteConfig.Combat.EnemyAttack.Name, encounter.Id, enemy.Id, name, now, landsAt, plan, cutOff == true)
end

-- Starts the enemy's next phase once its health has dropped below it
-- (PhaseDue): what it was doing is called off and the phase's attack starts.
-- Not while a phase's own attack is running, nor before the phase's kind has
-- a plan (it tries again next tick). True if it started.
local function startPhase(encounter: Encounter, enemy: Enemy, context): boolean
	local current = enemy.Attack
	if current and current.Config.Invulnerable then
		return false
	end
	local phase = (enemy.Config.Phases :: { EnemiesConfig.Phase })[enemy.NextPhase]
	local config = (enemy.Config.Attacks :: { [string]: EnemiesConfig.Attack })[phase.Attack]
	local plan = EnemyAttacks[config.Kind].Plan(enemy, config, context)
	if not plan then
		return false
	end
	-- What it was doing, and what finished attacks left still hurting (a
	-- burning crack), stop: players are about to be held still to watch.
	-- Persistent attacks running on (a volcano) carry on. Clients are told
	-- (cutOff) and stop them too.
	for startAt, attack in enemy.OpenAttacks or {} do
		if enemy.Background[startAt] ~= attack then
			attack.Cancelled = true
		end
	end
	if current then
		current.Cancelled = true
		enemy.Attack = nil
	end
	enemy.NextPhase += 1
	enemy.PhaseDue = false
	if phase.CooldownScale then
		enemy.CooldownScale = phase.CooldownScale
	end
	startAttack(encounter, enemy, phase.Attack, plan, context.Now, true)
	return true
end

-- Whether the enemy's health has dropped below its next phase (it starts on
-- the next tick, startPhase).
local function checkPhase(enemy: Enemy)
	local phases = enemy.Config.Phases
	local phase = phases and phases[enemy.NextPhase]
	if phase and enemy.Alive and enemy.Health <= enemy.MaxHealth * phase.HealthBelow then
		enemy.PhaseDue = true
	end
end

-- The attack's Step for this tick, and anything it decided goes to every
-- viewer (EnemyAttackUpdate), for the attack that started at its StartAt.
local function stepAttack(encounter: Encounter, enemy: Enemy, attack: ActiveAttack, context)
	if not attack.Kind.Step then
		return
	end
	local update = attack.Kind.Step(enemy, attack, context.Now, context)
	if update ~= nil then
		fireViewers(encounter, RemoteConfig.Combat.EnemyAttackUpdate.Name, encounter.Id, enemy.Id, attack.StartAt, update)
	end
end

-- How many more of the fight's regular enemies may start a special attack
-- now (SPECIAL_ATTACK_LIMIT, by the members standing in the area).
local function specialTurnsLeft(encounter: Encounter, context): number
	local limit = EncounterConfig.SPECIAL_ATTACK_LIMIT
	local busy = 0
	for _, enemy in encounter.Enemies do
		local attack = enemy.Attack
		if attack and not enemy.IsBoss and not attack.Config.Basic then
			busy += 1
		end
	end
	return limit.SOLO + limit.PER_EXTRA_MEMBER * math.max(#context.Targets - 1, 0) - busy
end

-- An attack that kills its own enemy (KillsSelf: an exploder) went off: it
-- dies, nobody's kill, and its DeathAttack goes off at once.
local function blowUp(encounter: Encounter, enemy: Enemy)
	kill(enemy, true, 0)
	fireViewers(encounter, RemoteConfig.Combat.EnemyHealth.Name, encounter.Id, {
		{ Id = enemy.Id, Health = 0, MaxHealth = enemy.MaxHealth },
	})
end

-- Moves every attack along: its kind's Step until it ends, each hit (or tick)
-- when it's due, and the end after Recovery. An enemy not attacking starts
-- one if it can, its next phase first. Persistent attacks it has moved on
-- from keep stepping, even while it's frozen.
-- With `context.Resting` (nobody is inside, so the enemies are walking home)
-- only the attack each is in the middle of runs out: nothing new starts and
-- Persistent ones wait (their own times catch up when the fight resumes).
local function tickAttacks(encounter: Encounter, moving: { Enemy }, context)
	local turnsLeft = specialTurnsLeft(encounter, context)
	for _, enemy in moving do
		if not enemy.Alive or not enemy.Config.Attacks then
			continue
		end
		if not context.Resting then
			for _, background in enemy.Background do
				stepAttack(encounter, enemy, background, context)
			end
		end
		if enemy.Frozen then
			continue
		end
		if enemy.PhaseDue and not context.Resting and startPhase(encounter, enemy, context) then
			continue
		end
		local attack = enemy.Attack
		if not attack then
			if context.Resting or context.Now < enemy.NextAttackAt then
				continue
			end
			local option = chooseAttack(enemy, context, enemy.IsBoss or turnsLeft > 0)
			if option then
				startAttack(encounter, enemy, option.Name, option.Plan, context.Now)
				if not enemy.IsBoss and not (enemy.Attack :: ActiveAttack).Config.Basic then
					turnsLeft -= 1
				end
			end
			continue
		end

		stepAttack(encounter, enemy, attack, context)
		-- Ticks shorter than the server's own tick can be due together.
		while attack.TicksLeft > 0 and context.Now >= attack.NextTickAt do
			landAttack(enemy, attack, context)
		end
		if attack.Kind.KillsSelf and attack.Landed then
			blowUp(encounter, enemy)
			continue
		end
		if attack.TicksLeft == 0 and context.Now >= attack.EndsAt then
			enemy.Attack = nil
			enemy.Rooted = false
			enemy.NextAttackAt = context.Now + (enemy.Config.AttackGap or 0) * enemy.CooldownScale
			if attack.Kind.Persistent then
				enemy.Background[attack.StartAt] = attack
			end
		end
	end
	-- After the Steps, so a hazard that follows the enemy is placed where it
	-- is this tick, as the snapshot sends it. Resting, there's nobody to hit.
	if context.Resting then
		return
	end
	for _, enemy in moving do
		if enemy.Alive then
			judgeHazards(enemy, context.Targets, context.Now)
		end
	end
end

-- The fight's dead enemies' DeathAttacks: each starts where its enemy fell
-- (the first tick after the death; told to viewers as EnemyDeathAttack),
-- then steps and hits like any attack until nothing more can come of it.
local function tickRemains(encounter: Encounter, context)
	for _, enemy in encounter.Remains do
		if enemy.DeathDue then
			enemy.DeathDue = false
			local name = enemy.Config.DeathAttack :: string
			local config = (enemy.Config.Attacks :: { [string]: EnemiesConfig.Attack })[name]
			local plan = EnemyAttacks[config.Kind].Plan(enemy, config, context)
			if not plan then
				dropRemains(encounter, enemy)
				continue
			end
			local attack = beginAttack(enemy, name, plan, context.Now, enemy.DeathFuse)
			fireViewers(encounter, RemoteConfig.Combat.EnemyDeathAttack.Name, encounter.Id, enemy.Id, enemy.Type, name, attack.StartAt, attack.LandsAt, plan)
		end
		local attack = enemy.Attack
		if not attack then
			dropRemains(encounter, enemy)
			continue
		end
		stepAttack(encounter, enemy, attack, context)
		while attack.TicksLeft > 0 and context.Now >= attack.NextTickAt do
			landAttack(enemy, attack, context)
		end
		judgeHazards(enemy, context.Targets, context.Now)
		if context.Now > HazardJudge.OpenUntil(enemy, attack) then
			dropRemains(encounter, enemy)
		end
	end
end

local function tickEncounter(encounter: Encounter, dt: number)
	-- Its party is gone (disbanded with nobody inside, or everyone left the
	-- server): nobody is left to come back to it.
	if not PartyService.GetById(encounter.PartyId) then
		endEncounter(encounter, "Removed")
		return
	end
	-- With nobody inside the fight rests: each enemy finishes what it was
	-- doing and walks back to the middle of the area, where it waits, hurt as
	-- it was, until someone walks back in or the run resets. Nothing new
	-- starts, no wave comes and hits are refused (onHits).
	local inside = membersInside(encounter)
	local resting = #inside == 0
	if resting then
		encounter.Paused = true
	elseif encounter.Paused then
		encounter.Paused = false
		-- The server's clear-hit check sweeps from where it last judged; after
		-- a pause that would take in waves that struck while nobody was there.
		for _, enemy in encounter.Enemies do
			for _, attack in enemy.OpenAttacks or {} do
				attack.JudgedAt = nil
			end
		end
	end
	if not resting then
		local scale = scaleFor(#inside)
		if scale ~= encounter.Scale then
			rescale(encounter, scale)
		end
		advance(encounter)
		if encounters[encounter.Id] ~= encounter then
			return
		end
	end

	-- Enemies chase and attack only members standing in the area; someone who
	-- just stepped out still counts as inside, but isn't followed out.
	local targets: { Target } = {}
	local targetPositions = {}
	for _, member in inside do
		local root = livingRoot(member)
		if root and AreaPresence.IsStandingIn(member, encounter.Area.Name) then
			table.insert(targets, { Player = member, Root = root })
			table.insert(targetPositions, root.Position)
		end
	end

	local now = serverNow()
	local moving = {}
	for _, enemy in encounter.Enemies do
		if now >= enemy.SpawnAt then
			table.insert(moving, enemy)
		end
		enemy.SpeedMultiplier = if now < (enemy.BoostUntil or 0) then enemy.BoostScale else nil
		-- Viewers were told when; they thaw it on their own.
		if enemy.Frozen and now >= enemy.FrozenUntil then
			enemy.Frozen = false
		end
	end

	-- What running Persistent attacks leave standing (a volcano), which
	-- enemies walk around.
	local obstacles = {}
	for _, enemy in encounter.Enemies do
		for _, attack in enemy.Background do
			if attack.Kind.Obstacles then
				for _, obstacle in attack.Kind.Obstacles(attack) do
					table.insert(obstacles, obstacle)
				end
			end
		end
	end

	local area = encounter.Area
	local bounds = {
		CFrame = area.CFrame,
		Size = area.Size,
		Margin = EncounterConfig.SPAWN_EDGE_MARGIN / 2,
		Obstacles = obstacles,
	}
	-- Resting, the middle of the area is the one place they head for.
	if resting then
		targetPositions = { area.CFrame.Position * FLAT }
	end
	local before = if resting then table.create(#moving) else nil
	if before then
		for i, enemy in moving do
			before[i] = enemy.Position
		end
	end
	EnemyBrain.Step(moving, targetPositions, dt, bounds)
	local context = { Now = now, Targets = targets, Bounds = bounds, Resting = resting }
	tickAttacks(encounter, moving, context)
	tickRemains(encounter, context)
	-- Once they've all settled at home there's nothing new to send.
	if before then
		local settled = true
		for i, enemy in moving do
			if (enemy.Position - before[i]).Magnitude > EncounterConfig.REST_SETTLED_DISTANCE then
				settled = false
				break
			end
		end
		if settled then
			return
		end
	end
	sendSnapshot(encounter, moving)
end

------------------------------------------------------------------------
-- Hits
------------------------------------------------------------------------

-- An id may repeat (a shotgun's pellets on one enemy); the shot's claims
-- decide how many count.
local function readTargets(record: any): { number }
	local targets = {}
	if typeof(record) ~= "table" or typeof(record.Targets) ~= "table" then
		return targets
	end
	for _, id in record.Targets do
		if #targets >= MAX_RECORDS_PER_BATCH then
			break
		end
		if typeof(id) == "number" then
			table.insert(targets, id)
		end
	end
	return targets
end

-- Holds the enemy still for `duration` (weapon `weaponId`'s Freeze), calling
-- off the attack it's in the middle of, and tells every viewer.
local function freeze(enemy: Enemy, weaponId: string, duration: number, now: number)
	enemy.Frozen = true
	enemy.FrozenUntil = now + duration
	enemy.FrozenBy = weaponId
	enemy.Chill = 0
	enemy.Knockback = Vector3.zero
	if enemy.Attack then
		enemy.Attack.Cancelled = true
	end
	enemy.Attack = nil
	enemy.Rooted = false
	local encounter = enemy.Encounter
	fireViewers(encounter, RemoteConfig.Combat.EnemyFrozen.Name, encounter.Id, enemy.Id, enemy.FrozenUntil, weaponId)
end

-- `damage` from a freezing attack (its config's Freeze: the weapon's, or a
-- special's strike) builds the enemy's chill; enough of it in one unbroken
-- run freezes it, a boss for the Freeze's BossDuration if it has one.
local function chill(enemy: Enemy, weaponId: string, settings, damage: number, now: number)
	if not settings or not enemy.Alive or enemy.Frozen then
		return
	end
	if now - enemy.ChillAt > CombatConfig.FREEZE.CHILL_GAP then
		enemy.Chill = 0
	end
	enemy.Chill += damage
	enemy.ChillAt = now
	if enemy.Chill >= enemy.MaxHealth * settings.Share then
		local duration = if enemy.IsBoss and settings.BossDuration then settings.BossDuration else settings.Duration
		freeze(enemy, weaponId, duration, now)
	end
end

-- Whether `root` stands in the area's box, give or take
-- ATTACKER_AREA_TOLERANCE studs (flat): only players in the fight can hurt
-- it, as only they can be hurt by it.
local function standsIn(root: BasePart, area: AreaPresence.Area): boolean
	local offset = area.CFrame:PointToObjectSpace(root.Position)
	local margin = EncounterConfig.ATTACKER_AREA_TOLERANCE
	return math.abs(offset.X) <= area.Size.X / 2 + margin and math.abs(offset.Z) <= area.Size.Z / 2 + margin
end

local function onHits(player: Player, records: any)
	if typeof(records) ~= "table" then
		return
	end
	local party = PartyService.GetParty(player)
	if not party then
		return
	end
	local root = livingRoot(player)
	local now = serverNow()

	local rejected = {}
	local changes: { [Encounter]: { any } } = {}

	for index, record in records do
		if index > MAX_RECORDS_PER_BATCH then
			break
		end
		local seq = if typeof(record) == "table" and typeof(record.Seq) == "number" then record.Seq else nil
		local targets = readTargets(record)

		local shot = WeaponValidator.Accept(player, record)
		if not shot or not root then
			if seq then
				for _, id in targets do
					table.insert(rejected, { Seq = seq, Id = id })
				end
			end
			continue
		end

		local weaponConfig, step = shot.Config, shot.Step
		local fireMode = FireModes[weaponConfig.FireMode]
		local fullDamage = DamageMath.Compute(weaponConfig, step)
		local reach = fireMode.Reach(weaponConfig, step) + EncounterConfig.RANGE_TOLERANCE

		-- An Explosive shot's hits all come from the one point it burst at.
		local blast = if fireMode.ReadBlast then fireMode.ReadBlast(shot, record, EncounterConfig.RANGE_TOLERANCE) else nil
		-- An Area strike's hits are all inside the one shape it names.
		local shape = if fireMode.ReadShape then fireMode.ReadShape(shot, record, EncounterConfig.RANGE_TOLERANCE) else nil
		if (fireMode.ReadBlast and not blast) or (fireMode.ReadShape and not shape) then
			for _, id in targets do
				table.insert(rejected, { Seq = seq, Id = id })
			end
			continue
		end

		for _, id in targets do
			local enemy = enemies[id]
			-- Studs from the blast to the enemy's edge.
			local fromBlast = if blast and enemy
				then math.max(((enemy.Position - blast) * FLAT).Magnitude - (enemy.Config.Radius or 0), 0)
				else 0
			local valid = enemy ~= nil
				and enemy.Alive
				and enemy.Encounter.PartyId == party.Id
				-- A fight nobody is inside is waiting, not being fought: its enemies
				-- don't chase or attack anyone, so hits from outside would win it
				-- (and open the next area) at no risk.
				and hasMemberInside(enemy.Encounter)
				and standsIn(root :: BasePart, enemy.Encounter.Area)
				and now >= enemy.HittableAt
				and shot:DistanceTo(enemy.Position) - (enemy.Config.Radius or 0) <= reach
				and (not blast or fromBlast <= weaponConfig.BlastRadius + CombatConfig.EXPLOSIVE.BLAST_TOLERANCE)
				and (
					not shape
					or fireMode.Covers(
						weaponConfig,
						shape,
						enemy.Position,
						enemy.Config.Radius or 0,
						EncounterConfig.RANGE_TOLERANCE
					)
				)
				-- Last, so a refused target doesn't use up one of the shot's hits.
				and shot:Claim(id)
			if not valid then
				table.insert(rejected, { Seq = seq, Id = id })
				continue
			end

			-- A blast falls off with distance; a Chain bolt with each jump, by
			-- the order its hits were claimed (HitScale).
			local damage = if blast
				then DamageMath.Scaled(weaponConfig, step, fireMode.Falloff(weaponConfig, fromBlast))
				elseif fireMode.HitScale
				then DamageMath.Scaled(weaponConfig, step, fireMode.HitScale(weaponConfig, shot.ClaimedTotal - 1))
				else fullDamage
			enemy.Health -= damage
			-- Shoved away from the attacker, or from the blast (or pulled toward
			-- it, a special's Pull); a frozen one stays put.
			local knock = Knock.Of(weaponConfig, enemy.Position, blast or (root :: BasePart).Position)
			if knock and not enemy.Frozen then
				enemy.Knockback += knock * (enemy.Config.KnockbackTaken or 1)
			end

			local encounter = enemy.Encounter
			if enemy.Health <= 0 then
				kill(enemy, true)
			else
				chill(enemy, shot.WeaponId, weaponConfig.Freeze, damage, now)
				checkPhase(enemy)
			end
			changes[encounter] = changes[encounter] or {}
			table.insert(changes[encounter], {
				Id = enemy.Id,
				Health = math.max(0, enemy.Health),
				MaxHealth = enemy.MaxHealth,
				By = player.UserId,
				Seq = seq,
				Damage = damage,
			})
		end
	end

	for encounter, list in changes do
		fireViewers(encounter, RemoteConfig.Combat.EnemyHealth.Name, encounter.Id, list)
	end
	if #rejected > 0 then
		remote(RemoteConfig.Combat.HitsRejected.Name):FireClient(player, rejected)
	end
end

------------------------------------------------------------------------
-- Party changes
------------------------------------------------------------------------

-- Moves every enemy of `source` into `target` (same area), keeping each one's
-- health percentage under the target's scale, and retires `source`.
local function merge(source: Encounter, target: Encounter)
	local moved = {}
	for id, enemy in source.Enemies do
		local fraction = enemy.Health / enemy.MaxHealth
		enemy.MaxHealth = enemy.BaseHealth * target.Scale
		enemy.Health = fraction * enemy.MaxHealth
		enemy.Encounter = target
		target.Enemies[id] = enemy
		target.Alive += 1
		table.insert(moved, describeEnemy(enemy))
	end
	table.clear(source.Enemies)
	-- What its dead left going ends with it (it's only seconds).
	for _, enemy in source.Remains do
		dropRemains(source, enemy)
	end
	encounters[source.Id] = nil

	-- Whoever already watches the target gets the newcomers as fresh spawns;
	-- the source's viewers are about to be sent the target in full.
	if #moved > 0 then
		fireViewers(target, RemoteConfig.Combat.EnemiesSpawned.Name, target.Id, moved)
	end
end

-- The attack's own state for a copied enemy, not the original's: every table
-- the attack or its kind keeps (KnockedBack, Spin's trail and hit times...)
-- is copied, so the two never write into one. Config, Kind and Plan are only
-- read.
local function copyAttack(attack: ActiveAttack): ActiveAttack
	local own = table.clone(attack)
	for key, value in attack do
		if typeof(value) == "table" and key ~= "Config" and key ~= "Kind" and key ~= "Plan" then
			own[key] = table.clone(value)
		end
	end
	return own
end

-- A copy of the fight for another party, with its own enemy ids.
local function copy(encounter: Encounter, partyId: number)
	local clone = newEncounter(partyId, encounter.Area)
	clone.WaveIndex = encounter.WaveIndex
	clone.Phase = encounter.Phase
	clone.NextAt = encounter.NextAt
	clone.Scale = encounter.Scale
	for _, enemy in encounter.Enemies do
		nextEnemyId += 1
		local duplicate = table.clone(enemy)
		duplicate.Id = nextEnemyId
		if enemy.Attack then
			duplicate.Attack = copyAttack(enemy.Attack)
		end
		duplicate.Background = {}
		for startAt, attack in enemy.Background do
			duplicate.Background[startAt] = copyAttack(attack)
		end
		-- Late reports stay with the original; the copy judges only its own.
		local open = {}
		for startAt, attack in duplicate.Background do
			if attack.Kind.Hazards then
				open[startAt] = attack
			end
		end
		if duplicate.Attack and duplicate.Attack.Kind.Hazards then
			open[duplicate.Attack.StartAt] = duplicate.Attack
		end
		duplicate.OpenAttacks = if next(open) then open else nil
		duplicate.AttackReadyAt = table.clone(enemy.AttackReadyAt)
		duplicate.Encounter = clone
		clone.Enemies[duplicate.Id] = duplicate
		enemies[duplicate.Id] = duplicate
		clone.Alive += 1
	end
end

-- The party's fights, collected first so callers can add and remove fights
-- while going through them.
local function encountersOf(partyId: number): { Encounter }
	local list = {}
	for _, encounter in encounters do
		if encounter.PartyId == partyId then
			table.insert(list, encounter)
		end
	end
	return list
end

local function onMemberJoined(_player: Player, party, oldParty)
	local retired = {}
	for _, encounter in encountersOf(oldParty.Id) do
		local existing = partyEncounter(party.Id, encounter.Area.Name)
		if existing then
			merge(encounter, existing)
			table.insert(retired, encounter)
		else
			encounter.PartyId = party.Id
		end
	end
	-- The joined runs are one now (AreaRunService): a fight in an area either
	-- side had already cleared has nothing left to win.
	for _, encounter in encountersOf(party.Id) do
		if AreaRunService.IsCleared(party.Id, encounter.Area.Name) then
			endEncounter(encounter, "Removed")
		end
	end

	reconcileMembers(party.Id)
	for _, encounter in retired do
		fireViewers(encounter, RemoteConfig.Combat.EncounterEnded.Name, encounter.Id, "Removed")
		table.clear(encounter.Viewers)
	end
end

local function onMemberLeft(player: Player, oldParty, newParty)
	if newParty then
		for _, encounter in encountersOf(oldParty.Id) do
			-- The leaver's party has already lost them, so this counts everyone
			-- else.
			if AreaPresence.IsInside(player, encounter.Area.Name) and #membersInside(encounter) == 0 then
				encounter.PartyId = newParty.Id
			end
		end
	end

	reconcile(player)
	reconcileMembers(oldParty.Id)
	if newParty then
		startWhereStanding(player)
	end
end

local function onDisbanded(oldParty, members: { Player }, newParties)
	for _, encounter in encountersOf(oldParty.Id) do
		local inside = {}
		for _, member in members do
			if AreaPresence.IsInside(member, encounter.Area.Name) then
				table.insert(inside, member)
			end
		end
		-- Nobody inside: the old party is gone, so the next tick ends it.
		if #inside > 0 then
			encounter.PartyId = newParties[inside[1]].Id
			for i = 2, #inside do
				copy(encounter, newParties[inside[i]].Id)
			end
		end
	end

	for _, member in members do
		reconcile(member)
	end
	for _, member in members do
		startWhereStanding(member)
	end
end

------------------------------------------------------------------------
-- Start
------------------------------------------------------------------------

-- Reports a second per player, for MAX_REPORTS_PER_SECOND.
local reportCounts: { [Player]: { Second: number, Count: number } } = {}

-- A player's own client says one of an attack's hazards hit them
-- (Shared.Combat.Hazards). Only about themselves, so all that's checked is
-- that the fight, enemy, attack and hazard exist and the player is in it.
local function onHazardHit(player: Player, encounterId: any, enemyId: any, startAt: any, index: any)
	if typeof(encounterId) ~= "number" or typeof(enemyId) ~= "number" or typeof(startAt) ~= "number" or typeof(index) ~= "number" then
		return
	end
	local second = math.floor(os.clock())
	local count = reportCounts[player]
	if not count or count.Second ~= second then
		count = { Second = second, Count = 0 }
		reportCounts[player] = count
	end
	count.Count += 1
	if count.Count > CombatConfig.HAZARDS.MAX_REPORTS_PER_SECOND then
		return
	end

	-- A dead one's DeathAttack still hits (Remains).
	local enemy = enemies[enemyId] or remains[enemyId]
	if not enemy or enemy.Encounter.Id ~= encounterId or (not enemy.Alive and remains[enemyId] ~= enemy) then
		return
	end
	local encounter = enemy.Encounter
	if not encounter.Viewers[player] or not AreaPresence.IsInside(player, encounter.Area.Name) or not livingRoot(player) then
		return
	end
	local attack = enemy.OpenAttacks and enemy.OpenAttacks[startAt]
	if not attack or attack.Cancelled then
		return
	end
	HazardJudge.Report(enemy, attack, player, index, serverNow(), applyHazardHit)
end

-- A player says they broke free of an attack holding them (a Grab, by
-- mashing). Only about themselves, like a hazard report: the attack's kind
-- checks they're the one held (Release), and the attack moves on.
local function onBreakFree(player: Player, encounterId: any, enemyId: any, startAt: any)
	if typeof(encounterId) ~= "number" or typeof(enemyId) ~= "number" or typeof(startAt) ~= "number" then
		return
	end
	local enemy = enemies[enemyId]
	local attack = enemy and enemy.Attack
	if not enemy or not attack or enemy.Encounter.Id ~= encounterId or attack.StartAt ~= startAt or not attack.Kind.Release then
		return
	end
	attack.Kind.Release(enemy, attack, player, serverNow())
end

-- Studio only (CombatDevController's H): every boss in the player's party's
-- fights drops to EncounterConfig.DEV_BOSS_HEALTH of its health, so its
-- phases can be tested without fighting through the first half.

local function devHurtBosses(player: Player)
	local party = PartyService.GetParty(player)
	if not RunService:IsStudio() or not party then
		return
	end
	for _, encounter in encountersOf(party.Id) do
		local changes = {}
		for _, enemy in encounter.Enemies do
			if enemy.IsBoss and enemy.Alive then
				enemy.Health = math.min(enemy.Health, enemy.MaxHealth * EncounterConfig.DEV_BOSS_HEALTH)
				checkPhase(enemy)
				table.insert(changes, { Id = enemy.Id, Health = enemy.Health, MaxHealth = enemy.MaxHealth })
			end
		end
		if #changes > 0 then
			fireViewers(encounter, RemoteConfig.Combat.EnemyHealth.Name, encounter.Id, changes)
		end
	end
end

-- A Revenge (RespawnService): every enemy left in `player`'s party's fight
-- in `areaName` dies at once, as if `player` killed it; the next tick moves
-- the fight on as usual (the next wave, the boss, or the clear). False if
-- there's no such fight.
function EncounterService.KillAllIn(player: Player, areaName: string): boolean
	local party = PartyService.GetParty(player)
	local encounter = party and partyEncounter(party.Id, areaName)
	if not encounter then
		return false
	end
	local changes = {}
	for _, enemy in encounter.Enemies do
		if enemy.Alive then
			local health = math.max(enemy.Health, 0)
			kill(enemy)
			table.insert(changes, { Id = enemy.Id, Health = 0, MaxHealth = enemy.MaxHealth, By = player.UserId, Damage = health })
		end
	end
	if #changes > 0 then
		fireViewers(encounter, RemoteConfig.Combat.EnemyHealth.Name, encounter.Id, changes)
	end
	return true
end

-- Whether `player`'s party has a fight in `areaName` with an enemy alive.
function EncounterService.HasEnemiesIn(player: Player, areaName: string): boolean
	local party = PartyService.GetParty(player)
	local encounter = party and partyEncounter(party.Id, areaName)
	return encounter ~= nil and encounter.Alive > 0
end

function EncounterService.Start()
	Net:Connect(RemoteConfig.Combat.Hits.Name, onHits)
	Net:Connect(RemoteConfig.Combat.DevHurtBosses.Name, devHurtBosses)
	Net:Connect(RemoteConfig.Combat.HazardHit.Name, onHazardHit)
	Net:Connect(RemoteConfig.Combat.BreakFree.Name, onBreakFree)
	Players.PlayerRemoving:Connect(function(player)
		reportCounts[player] = nil
	end)

	AreaPresence.Entered:Connect(function(player: Player, areaName: string)
		local party = PartyService.GetParty(player)
		if party then
			startEncounter(party.Id, areaName, true)
		end
	end)

	-- The run is over: every fight it left waiting ends with it.
	AreaRunService.Reset:Connect(function(partyId: number)
		for _, encounter in encountersOf(partyId) do
			endEncounter(encounter, "Reset")
		end
	end)

	PartyService.MemberJoined:Connect(onMemberJoined)
	PartyService.MemberLeft:Connect(onMemberLeft)
	PartyService.Disbanded:Connect(onDisbanded)

	Players.PlayerRemoving:Connect(function(player)
		for _, encounter in encounters do
			encounter.Viewers[player] = nil
		end
	end)

	local step = 1 / EncounterConfig.TICK_RATE
	local accumulated = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulated = math.min(accumulated + dt, step * MAX_TICKS_PER_FRAME)
		while accumulated >= step do
			accumulated -= step
			for _, encounter in encounters do
				tickEncounter(encounter, step)
			end
		end
	end)
end

return EncounterService
