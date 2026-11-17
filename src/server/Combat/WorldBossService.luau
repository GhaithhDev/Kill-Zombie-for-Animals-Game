--[[
	WorldBossService

	The server-wide boss fight. Everything here is server-owned: the schedule,
	the boss, its health, its AI and attacks, and every player hit on it.

	Phases (mirrored to clients through ReplicatedStorage.WorldBossState):
	  Idle      waiting for the next fight
	  Warning   countdown shown to everyone; joining opens
	  Intro     the boss rises out of the ground and can't be hurt yet
	  Fighting  until the boss dies (Defeated) or FIGHT_TIME runs out (Escaped)
	  Defeated / Escaped   END_TIME for the moment to land, then everyone still
	            in the arena is sent back to where they joined from

	The arena is sealed: the Join button is the only way in, and the Leave
	button or dying are the only ways out. Joining teleports the player out of
	any area fight, which ends it if no party member is left inside.

	A participant's swing arrives as one record per hit, a gun's shot as one
	per frame its pellets struck (with their Count). WeaponValidator decides
	whether the swing or shot could have happened and how many hits it may
	claim, then this checks the player attacked from within the weapon's reach
	(its fire mode's Reach) of the boss's edge, plus RANGE_TOLERANCE, and
	applies the damage. Damage per player is tracked for the leaderboard and
	for rewards later.

	Boss attacks are telegraphed: a marker part appears in the arena's
	Telegraphs folder with its timing as attributes (clients animate it), and
	when the wind-up ends the attack hits every participant inside its shape.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

--//Configs
local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local WorldBossConfig = require(ReplicatedStorage.Shared.Configs.WorldBossConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Modules
local DamageMath = require(ReplicatedStorage.Shared.Combat.DamageMath)
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Services
local AnimationService = require(ServerScriptService.Server.Animation.AnimationService)
local KnockbackService = require(ServerScriptService.Server.Combat.KnockbackService)
local WeaponValidator = require(ServerScriptService.Server.Combat.WeaponValidator)

local BossModels = ReplicatedStorage.Shared.Assets.Bosses
local Arena = Workspace.Functional:WaitForChild("WorldBossArena")
local Telegraphs = Arena:WaitForChild("Telegraphs")

local IN_WORLD_BOSS_ATTRIBUTE = "InWorldBoss"
local DAMAGE_ATTRIBUTE = "WorldBossDamage"
local FLAT = Vector3.new(1, 0, 1)

local FireModes = {}
for _, module in ReplicatedStorage.Shared.Combat.FireModes:GetChildren() do
	FireModes[module.Name] = require(module)
end

local BossConfig = WorldBossConfig.Boss

type Participant = {
	ReturnCFrame: CFrame,
	Connections: { RBXScriptConnection },
}

type ActiveAttack = {
	Config: WorldBossConfig.Attack,
	Name: string,
	-- Where the boss stood and faced when the wind-up started.
	Origin: CFrame,
	LandsAt: number,
	Telegraph: BasePart,
}

type Boss = {
	Model: Model,
	Root: BasePart,
	AlignPosition: AlignPosition,
	AlignOrientation: AlignOrientation,
	Health: number,
	Radius: number,
	StandY: number,
	Target: Player?,
	Attack: ActiveAttack?,
	LastAttack: string?,
	NextAttackAt: number,
	-- Whether BossConfig.WalkAnimation is currently playing.
	Walking: boolean,
}

local WorldBossService = {}

local state: Folder
local bossValue: ObjectValue

local phase = "Idle"
local phaseEndsAt = 0
local boss: Boss? = nil
local participants: { [Player]: Participant } = {}
local damageBy: { [Player]: number } = {}
local tickAccumulator = 0
local leaderboardAccumulator = 0

------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function floorY(): number
	local floor = Arena.Floor :: BasePart
	return floor.Position.Y + floor.Size.Y / 2
end

local function getLivingRoot(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return nil
	end
	return character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function flatDistance(a: Vector3, b: Vector3): number
	return ((a - b) * FLAT).Magnitude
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

------------------------------------------------------------------------
-- Participants
------------------------------------------------------------------------

local function teleport(player: Player, cframe: CFrame)
	local character = player.Character
	if not character or not getLivingRoot(player) then
		return
	end
	-- The destination may not be streamed in for this player yet.
	pcall(player.RequestStreamAroundAsync, player, cframe.Position)
	if player.Character == character then
		character:PivotTo(cframe)
	end
end

local function removeParticipant(player: Player, sendBack: boolean)
	local participant = participants[player]
	if not participant then
		return
	end
	participants[player] = nil
	for _, connection in participant.Connections do
		connection:Disconnect()
	end
	player:SetAttribute(IN_WORLD_BOSS_ATTRIBUTE, nil)

	if boss and boss.Target == player then
		boss.Target = nil
	end
	if sendBack then
		task.spawn(teleport, player, participant.ReturnCFrame)
	end
end

local function onJoin(player: Player)
	if phase ~= "Warning" and phase ~= "Intro" and phase ~= "Fighting" then
		Notify.Send(player, "error", "There's no boss to fight right now!")
		return
	end
	if participants[player] then
		return
	end
	local root = getLivingRoot(player)
	if not root then
		return
	end
	local character = player.Character :: Model
	local humanoid = character:FindFirstChildOfClass("Humanoid") :: Humanoid

	local participant: Participant = { ReturnCFrame = root.CFrame, Connections = {} }
	participants[player] = participant
	damageBy[player] = damageBy[player] or 0
	player:SetAttribute(IN_WORLD_BOSS_ATTRIBUTE, true)
	player:SetAttribute(DAMAGE_ATTRIBUTE, damageBy[player])

	-- Dying (or respawning some other way) is one of the two ways out.
	table.insert(participant.Connections, humanoid.Died:Connect(function()
		removeParticipant(player, false)
	end))
	table.insert(participant.Connections, player.CharacterRemoving:Connect(function()
		removeParticipant(player, false)
	end))

	local spawnArea = Arena.PlayerSpawn :: BasePart
	local offset = Vector3.new(
		(math.random() - 0.5) * spawnArea.Size.X,
		3,
		(math.random() - 0.5) * spawnArea.Size.Z
	)
	local destination = spawnArea.Position + offset
	local bossSpawn = (Arena.BossSpawn :: BasePart).Position
	teleport(player, CFrame.lookAt(destination, Vector3.new(bossSpawn.X, destination.Y, bossSpawn.Z)))
end

local function onLeave(player: Player)
	removeParticipant(player, true)
end

------------------------------------------------------------------------
-- The boss
------------------------------------------------------------------------

local function spawnBoss()
	local template = BossModels:FindFirstChild(BossConfig.Model) :: Model?
	if not template then
		warn(`WorldBossService: no model {BossConfig.Model} under Assets.Bosses`)
		return
	end

	local model = template:Clone()
	local root = model.PrimaryPart :: BasePart
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = false
			part.CanCollide = false
			part.CanTouch = false
			part.CanQuery = true
		end
	end

	local extents = model:GetExtentsSize()
	local humanoid = model:FindFirstChildWhichIsA("Humanoid")
	local hipHeight = humanoid and humanoid.HipHeight or root.Size.Y / 2
	local standY = floorY() + hipHeight
	local spawnPosition = (Arena.BossSpawn :: BasePart).Position
	local facing = CFrame.lookAt(
		Vector3.new(spawnPosition.X, standY, spawnPosition.Z),
		Vector3.new((Arena.PlayerSpawn :: BasePart).Position.X, standY, (Arena.PlayerSpawn :: BasePart).Position.Z)
	)
	-- Starts fully underground and rises during the intro.
	model:PivotTo(facing - Vector3.new(0, root.Size.Y, 0))

	local attachment = Instance.new("Attachment")
	attachment.Parent = root

	local alignPosition = Instance.new("AlignPosition")
	alignPosition.Mode = Enum.PositionAlignmentMode.OneAttachment
	alignPosition.Attachment0 = attachment
	alignPosition.MaxForce = math.huge
	alignPosition.Responsiveness = 60
	alignPosition.MaxVelocity = root.Size.Y / WorldBossConfig.INTRO_TIME
	alignPosition.Position = facing.Position
	alignPosition.Parent = root

	local alignOrientation = Instance.new("AlignOrientation")
	alignOrientation.Mode = Enum.OrientationAlignmentMode.OneAttachment
	alignOrientation.Attachment0 = attachment
	alignOrientation.MaxTorque = math.huge
	alignOrientation.Responsiveness = 25
	alignOrientation.CFrame = facing.Rotation
	alignOrientation.Parent = root

	-- Players and the server both measure melee range to the boss's edge.
	local radius = math.max(extents.X, extents.Z) / 2
	model:SetAttribute("Health", BossConfig.MaxHealth)
	model:SetAttribute("MaxHealth", BossConfig.MaxHealth)
	model:SetAttribute("Radius", radius)
	model.Parent = Arena
	-- Server-owned physics replicates smoothly; setting CFrames every tick
	-- wouldn't be interpolated on clients.
	root:SetNetworkOwner(nil)

	boss = {
		Model = model,
		Root = root,
		AlignPosition = alignPosition,
		AlignOrientation = alignOrientation,
		Health = BossConfig.MaxHealth,
		Radius = radius,
		StandY = standY,
		Target = nil,
		Attack = nil,
		LastAttack = nil,
		NextAttackAt = 0,
		Walking = false,
	}
	bossValue.Value = model
	state:SetAttribute("BossName", BossConfig.Name)
end

-- Starts or stops the walk animation, only when that actually changes, so
-- the per-tick movement decision doesn't send a remote every tick.
local function setWalking(currentBoss: Boss, walking: boolean)
	local animation = BossConfig.WalkAnimation
	if not animation or currentBoss.Walking == walking then
		return
	end
	currentBoss.Walking = walking
	if walking then
		AnimationService.Play(currentBoss.Model, animation, true, Enum.AnimationPriority.Movement)
	else
		AnimationService.Stop(currentBoss.Model, animation)
	end
end

local function holdStill(currentBoss: Boss)
	local position = currentBoss.Root.Position
	currentBoss.AlignPosition.Position = Vector3.new(position.X, currentBoss.StandY, position.Z)
	setWalking(currentBoss, false)
end

local function nearestParticipant(position: Vector3): Player?
	local best, bestDistance = nil, math.huge
	for player in participants do
		local root = getLivingRoot(player)
		if root then
			local distance = flatDistance(root.Position, position)
			if distance < bestDistance then
				best, bestDistance = player, distance
			end
		end
	end
	return best
end

local function createTelegraph(name: string, attackConfig: WorldBossConfig.Attack, origin: CFrame, radius: number, landsAt: number): BasePart
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Material = Enum.Material.Neon
	part.Color = WorldBossConfig.TELEGRAPH_COLOR
	part.Transparency = 0.7
	part.CastShadow = false

	local ground = origin - Vector3.new(0, origin.Position.Y - floorY() - 0.1, 0)
	if attackConfig.Kind == "Slam" then
		local diameter = (attackConfig.Radius :: number) * 2
		part.Shape = Enum.PartType.Cylinder
		part.Size = Vector3.new(0.2, diameter, diameter)
		part.CFrame = CFrame.new(ground.Position) * CFrame.Angles(0, 0, math.pi / 2)
	else
		-- From the boss's centre to Length past its edge.
		local reach = radius + (attackConfig.Length :: number)
		part.Size = Vector3.new(attackConfig.Width :: number, 0.2, reach)
		part.CFrame = ground * CFrame.new(0, 0, -reach / 2)
	end

	-- The key in BossConfig.Attacks, so clients can find its sound and shake.
	part:SetAttribute("Attack", name)
	part:SetAttribute("WindupStart", now())
	part:SetAttribute("LandsAt", landsAt)
	part.Parent = Telegraphs
	return part
end

local function startAttack(currentBoss: Boss, name: string)
	local attackConfig = BossConfig.Attacks[name]
	local root = currentBoss.Root
	local look = root.CFrame.LookVector * FLAT
	local origin = CFrame.lookAt(root.Position, root.Position + (if look.Magnitude > 0.01 then look else Vector3.new(0, 0, -1)))
	local landsAt = now() + attackConfig.Windup

	holdStill(currentBoss)
	currentBoss.Attack = {
		Config = attackConfig,
		Name = name,
		Origin = origin,
		LandsAt = landsAt,
		Telegraph = createTelegraph(name, attackConfig, origin, currentBoss.Radius, landsAt),
	}
	currentBoss.LastAttack = name
end

-- The telegraph part itself is the damage area, so what players see and what
-- hits them can't drift apart: the point on the floor under the player has to
-- be on it, more than TELEGRAPH_EDGE_GRACE in from its edge.
local function isOnTelegraph(telegraph: BasePart, position: Vector3): boolean
	local grace = WorldBossConfig.TELEGRAPH_EDGE_GRACE
	local relative = telegraph.CFrame:PointToObjectSpace(Vector3.new(position.X, telegraph.Position.Y, position.Z))
	if telegraph.Shape == Enum.PartType.Cylinder then
		-- A flat cylinder's circle lies in its local Y/Z plane.
		return Vector2.new(relative.Y, relative.Z).Magnitude <= telegraph.Size.Y / 2 - grace
	end
	return math.abs(relative.X) <= telegraph.Size.X / 2 - grace
		and math.abs(relative.Z) <= telegraph.Size.Z / 2 - grace
end

local function landAttack(attack: ActiveAttack)
	local attackConfig = attack.Config
	local victims = {}
	for player in participants do
		local root = getLivingRoot(player)
		if root and isOnTelegraph(attack.Telegraph, root.Position) then
			table.insert(victims, player)
		end
	end
	attack.Telegraph:Destroy()

	for _, player in victims do
		local character = player.Character :: Model
		local humanoid = character:FindFirstChildOfClass("Humanoid") :: Humanoid
		humanoid:TakeDamage(attackConfig.Damage)
		KnockbackService.Throw(
			character,
			attack.Origin.Position,
			attackConfig.KnockbackForce,
			attackConfig.KnockbackUp,
			attackConfig.StunDuration
		)
	end
end

local function chooseAttack(currentBoss: Boss, targetGap: number): string?
	local attacks = BossConfig.Attacks
	local inSlam = 0
	for player in participants do
		local root = getLivingRoot(player)
		if root and flatDistance(root.Position, currentBoss.Root.Position) <= attacks.Slam.Radius then
			inSlam += 1
		end
	end

	if inSlam >= 2 or (inSlam == 1 and currentBoss.LastAttack ~= "Slam" and math.random() < BossConfig.SlamChance) then
		return "Slam"
	end
	if targetGap <= attacks.Swipe.Length then
		return "Swipe"
	end
	return nil
end

local function tickBoss(currentBoss: Boss)
	local clock = now()
	local attack = currentBoss.Attack
	if attack then
		if clock >= attack.LandsAt then
			landAttack(attack)
			currentBoss.Attack = nil
			currentBoss.NextAttackAt = clock + BossConfig.AttackInterval
		end
		return
	end

	-- Keeps its target until they die or leave, then takes the nearest.
	local target = currentBoss.Target
	if not target or not participants[target] or not getLivingRoot(target) then
		target = nearestParticipant(currentBoss.Root.Position)
		currentBoss.Target = target
	end
	local targetRoot = target and getLivingRoot(target)
	if not targetRoot then
		holdStill(currentBoss)
		return
	end

	local position = currentBoss.Root.Position
	local toTarget = (targetRoot.Position - position) * FLAT
	local gap = toTarget.Magnitude - currentBoss.Radius
	if toTarget.Magnitude > 0.01 then
		currentBoss.AlignOrientation.CFrame = CFrame.lookAt(Vector3.zero, toTarget.Unit)
	end

	if gap > BossConfig.StopDistance then
		-- Aim for the spot StopDistance short of the target; MaxVelocity keeps
		-- it at walking pace.
		local stopAt = targetRoot.Position - toTarget.Unit * (currentBoss.Radius + BossConfig.StopDistance)
		currentBoss.AlignPosition.Position = Vector3.new(stopAt.X, currentBoss.StandY, stopAt.Z)
		setWalking(currentBoss, true)
	else
		holdStill(currentBoss)
	end

	if clock >= currentBoss.NextAttackAt then
		local name = chooseAttack(currentBoss, gap)
		if name then
			startAttack(currentBoss, name)
		end
	end
end

------------------------------------------------------------------------
-- Leaderboard and the end of a fight
------------------------------------------------------------------------

local function sendLeaderboard()
	local entries = {}
	for player, damage in damageBy do
		if player.Parent then
			table.insert(entries, { Name = player.DisplayName, Damage = damage })
		end
	end
	table.sort(entries, function(a, b)
		return a.Damage > b.Damage
	end)
	local top = {}
	for i = 1, math.min(#entries, WorldBossConfig.LEADERBOARD_SIZE) do
		top[i] = entries[i]
	end

	local remote = Net:RemoteEvent(RemoteConfig.WorldBoss.Leaderboard.Name)
	for player in participants do
		remote:FireClient(player, top)
	end
end

local function endFight(result: "Defeated" | "Escaped")
	local currentBoss = boss
	if currentBoss then
		if currentBoss.Attack then
			currentBoss.Attack.Telegraph:Destroy()
			currentBoss.Attack = nil
		end
		setWalking(currentBoss, false)
		if result == "Escaped" then
			-- Sinks back into the ground it came from.
			currentBoss.AlignPosition.MaxVelocity = currentBoss.Root.Size.Y / WorldBossConfig.END_TIME
			local position = currentBoss.Root.Position
			currentBoss.AlignPosition.Position = position - Vector3.new(0, currentBoss.Root.Size.Y, 0)
		else
			holdStill(currentBoss)
		end
	end
	sendLeaderboard()
	setPhase(result, WorldBossConfig.END_TIME)
end

------------------------------------------------------------------------
-- Player hits
------------------------------------------------------------------------

local function onAttack(player: Player, record: any)
	local currentBoss = boss
	if phase ~= "Fighting" or not currentBoss or not participants[player] then
		return
	end
	local shot = WeaponValidator.Accept(player, record)
	if not shot then
		return
	end
	local weaponConfig, step = shot.Config, shot.Step
	local fireMode = FireModes[weaponConfig.FireMode]
	local gap = shot:DistanceTo(currentBoss.Root.Position) - currentBoss.Radius
	local reach = fireMode.Reach(weaponConfig, step)
	if gap > reach + WorldBossConfig.RANGE_TOLERANCE then
		return
	end

	-- An Explosive shot hurts the boss from the one point it burst at, by how
	-- far that is from the boss's edge.
	local scale = nil
	if fireMode.ReadBlast then
		local blast = fireMode.ReadBlast(shot, record, WorldBossConfig.RANGE_TOLERANCE)
		if not blast then
			return
		end
		local fromBlast = math.max(flatDistance(currentBoss.Root.Position, blast) - currentBoss.Radius, 0)
		if fromBlast > weaponConfig.BlastRadius + CombatConfig.EXPLOSIVE.BLAST_TOLERANCE then
			return
		end
		scale = fireMode.Falloff(weaponConfig, fromBlast)
	end
	-- An Area strike (a special) must have the boss inside the shape it names.
	if fireMode.ReadShape then
		local shape = fireMode.ReadShape(shot, record, WorldBossConfig.RANGE_TOLERANCE)
		local inside = shape
			and fireMode.Covers(weaponConfig, shape, currentBoss.Root.Position, currentBoss.Radius, WorldBossConfig.RANGE_TOLERANCE)
		if not inside then
			return
		end
	end

	-- A gun's pellets that struck in the same frame come as one record.
	local count = if typeof(record.Count) == "number" then math.clamp(math.floor(record.Count), 1, shot.Total) else 1
	local granted = 0
	for _ = 1, count do
		if shot:Claim("Boss") then
			granted += 1
		end
	end
	if granted == 0 then
		return
	end
	-- A Chain bolt does less with each jump, by the order its hits were
	-- claimed (HitScale).
	if not scale and fireMode.HitScale then
		scale = fireMode.HitScale(weaponConfig, shot.ClaimedTotal - granted)
	end

	local damage = (if scale then DamageMath.Scaled(weaponConfig, step, scale) else DamageMath.Compute(weaponConfig, step))
		* granted
	currentBoss.Health -= damage
	currentBoss.Model:SetAttribute("Health", math.max(currentBoss.Health, 0))
	damageBy[player] = (damageBy[player] or 0) + damage
	player:SetAttribute(DAMAGE_ATTRIBUTE, damageBy[player])
	Net:RemoteEvent(RemoteConfig.WorldBoss.HitConfirmed.Name):FireClient(player, record.Seq, damage)

	if currentBoss.Health <= 0 then
		endFight("Defeated")
	end
end

------------------------------------------------------------------------
-- Phases
------------------------------------------------------------------------

local function startWarning()
	table.clear(damageBy)
	setPhase("Warning", WorldBossConfig.WARNING_TIME)
end

local function startIntro()
	spawnBoss()
	setPhase("Intro", WorldBossConfig.INTRO_TIME)
end

local function startFight()
	local currentBoss = boss
	if not currentBoss then
		endFight("Escaped")
		return
	end
	currentBoss.AlignPosition.MaxVelocity = BossConfig.WalkSpeed
	currentBoss.NextAttackAt = now() + BossConfig.AttackInterval
	setPhase("Fighting", WorldBossConfig.FIGHT_TIME)
end

local function finishFight()
	for player in participants do
		removeParticipant(player, true)
	end
	if boss then
		boss.Model:Destroy()
		boss = nil
	end
	bossValue.Value = nil
	Telegraphs:ClearAllChildren()
	setPhase("Idle", nextInterval())
end

local function onHeartbeat(dt: number)
	local clock = now()
	if phase == "Idle" then
		if clock >= phaseEndsAt then
			startWarning()
		end
	elseif phase == "Warning" then
		if clock >= phaseEndsAt then
			startIntro()
		end
	elseif phase == "Intro" then
		if clock >= phaseEndsAt then
			startFight()
		end
	elseif phase == "Fighting" then
		if clock >= phaseEndsAt then
			endFight("Escaped")
			return
		end
		tickAccumulator += dt
		if tickAccumulator >= 1 / WorldBossConfig.TICK_RATE and boss then
			tickAccumulator = 0
			tickBoss(boss)
		end
	elseif clock >= phaseEndsAt then
		finishFight()
	end

	if phase == "Intro" or phase == "Fighting" then
		leaderboardAccumulator += dt
		if leaderboardAccumulator >= WorldBossConfig.LEADERBOARD_INTERVAL then
			leaderboardAccumulator = 0
			sendLeaderboard()
		end
	end
end

local function onSpawnNow(player: Player)
	if not RunService:IsStudio() then
		return
	end
	if phase == "Idle" then
		table.clear(damageBy)
		startIntro()
	elseif phase == "Warning" then
		startIntro()
	else
		Notify.Send(player, "error", "A boss fight is already running")
	end
end

function WorldBossService.Start()
	state = Instance.new("Folder")
	state.Name = "WorldBossState"
	bossValue = Instance.new("ObjectValue")
	bossValue.Name = "Boss"
	bossValue.Parent = state
	state:SetAttribute("BossName", BossConfig.Name)
	state:SetAttribute("MaxHealth", BossConfig.MaxHealth)
	state.Parent = ReplicatedStorage

	setPhase("Idle", nextInterval())

	Net:Connect(RemoteConfig.WorldBoss.Join.Name, onJoin)
	Net:Connect(RemoteConfig.WorldBoss.Leave.Name, onLeave)
	Net:Connect(RemoteConfig.WorldBoss.Attack.Name, onAttack)
	Net:Connect(RemoteConfig.WorldBoss.SpawnNow.Name, onSpawnNow)

	RunService.Heartbeat:Connect(onHeartbeat)
	Players.PlayerRemoving:Connect(function(player)
		removeParticipant(player, false)
		damageBy[player] = nil
	end)
end

return WorldBossService
