--[[
	WorldBossController

	The local side of the world boss fight, apart from its HUD
	(WorldBossHudController). The boss and its minions are enemies of an
	event fight, drawn and fought through EncounterContext like any area
	boss, so this only adds what's the world boss's own:

	  - the intro cutscene as the Intro phase starts (WorldBoss/IntroCutscene),
	    for participants
	  - the shield bubble and the cages' drain beams into the boss while it's
	    shielded, and the shield shattering when the objective is done
	    (WorldBoss/BossShield)
	  - each freed animal homing into its rescuer (WorldBoss/RescueFlights)
	  - the moment of victory (a shake and a hit-stop; the boss's death pop
	    is EncounterContext's)

	Reads ReplicatedStorage.WorldBossState (Phase, PhaseEndsAt, BossKey,
	Shielded, BossEnemyId), the InWorldBoss Player attribute and
	Workspace.WorldBossArena.
]]

--//Services
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

--//Configs
local WorldBossConfig = require(ReplicatedStorage.Shared.Configs.WorldBossConfig)

--//Modules
local JuiceDirector = require(ReplicatedStorage.Shared.Combat.Juice.JuiceDirector)

--//Controllers
local BossShield = require(script.Parent.WorldBoss.BossShield)
local EncounterController = require(script.Parent.EncounterController)
local IntroCutscene = require(script.Parent.WorldBoss.IntroCutscene)
local RescueFlights = require(script.Parent.WorldBoss.RescueFlights)

local localPlayer = Players.LocalPlayer

local JUICE = WorldBossConfig.JUICE
local IN_WORLD_BOSS_ATTRIBUTE = "InWorldBoss"
local CAGE_TAG = "LockedCage"

local WorldBossController = {}

local state: Instance
local wasShielded = false

local function isInFight(): boolean
	return localPlayer:GetAttribute(IN_WORLD_BOSS_ATTRIBUTE) == true
end

local function currentBoss(): WorldBossConfig.Boss?
	local key = state:GetAttribute("BossKey")
	return key and WorldBossConfig.Bosses[key]
end

-- The boss's model as this client draws it, if it's up.
local function bossModel(): Model?
	local enemyId = state:GetAttribute("BossEnemyId")
	local enemy = enemyId and EncounterController.GetContext().Enemies[enemyId]
	return enemy and enemy.Alive and enemy.Model or nil
end

local function onPhaseChanged()
	local phase = state:GetAttribute("Phase")
	local boss = currentBoss()
	if phase == "Intro" and boss and isInFight() then
		local startedAt = (state:GetAttribute("PhaseEndsAt") or 0) - boss.Intro.Time
		IntroCutscene.Play(boss, startedAt)
	elseif phase ~= "Intro" then
		IntroCutscene.Stop()
	end
	if phase == "Defeated" and isInFight() and boss then
		JuiceDirector.Shake(JUICE.DEATH_SHAKE)
		JuiceDirector.HitStop(JUICE.DEATH_HIT_STOP)
		JuiceDirector.PlaySound(boss.DeathSound)
	elseif phase == "Idle" then
		BossShield.Clear()
		wasShielded = false
	end
end

local function step()
	local shielded = state:GetAttribute("Shielded") == true
	local model = bossModel()
	if wasShielded and not shielded and isInFight() then
		BossShield.Break(model)
	end
	wasShielded = shielded
	BossShield.Update(model, shielded)
end

local function watchCage(cage: Instance)
	local arena = Workspace:FindFirstChild("WorldBossArena")
	if cage:IsA("Model") and arena and cage:IsDescendantOf(arena) then
		RescueFlights.Watch(cage)
		BossShield.AddCage(cage)
	end
end

function WorldBossController.Start()
	state = ReplicatedStorage:WaitForChild("WorldBossState")
	state:GetAttributeChangedSignal("Phase"):Connect(onPhaseChanged)
	localPlayer:GetAttributeChangedSignal(IN_WORLD_BOSS_ATTRIBUTE):Connect(function()
		if not isInFight() then
			IntroCutscene.Stop()
		end
	end)
	CollectionService:GetInstanceAddedSignal(CAGE_TAG):Connect(watchCage)
	for _, cage in CollectionService:GetTagged(CAGE_TAG) do
		watchCage(cage)
	end
	RunService.Heartbeat:Connect(step)
	onPhaseChanged()
end

return WorldBossController
