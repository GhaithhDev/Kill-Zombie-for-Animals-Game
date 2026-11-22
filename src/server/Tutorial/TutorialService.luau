--!strict
--[[
	TutorialService

	Owns the guided first run. While the profile's TutorialCompleted is false
	(a new player) the player is walked through TutorialConfig.Steps in order;
	the last one sets it. Each step's Kind (a module in Kinds/) says what
	finishes it, whether it's already done, and what happens as it starts.

	Progress is saved per step (the profile's TutorialSteps, [id] = true), so a
	rejoin carries on where the player left. The current step is the first one
	not done; whenever it changes, steps that are already satisfied are skipped
	(so nothing can stall the tutorial) and the new one's Activate runs. Kinds
	also ask for a recheck when something that could satisfy a step changes
	another way (a teammate's clear, an animal sold), so the current step is
	never left waiting on something that already happened.

	The client asks for its progress once it's ready (Tutorial.GetProgress) and
	is told every change (Tutorial.Progress). Nothing it sends finishes a step:
	every step is finished by a server event. A client firing CutsceneFinished
	early only skips its own cutscene.

	Each step is logged to the Onboarding funnel (Creator Hub > Analytics >
	Funnels): reaching the tutorial, the cutscene's end, then every step.

	A step with SpawnAt moves every character the player spawns at home (not
	one a paid revive puts back where it fell) to that part while it's their
	current step, so a new player starts at the first fight
	instead of the hub (through CharacterMover, which streams the spot in).

	Kinds take other services from Start's Services, since most of them require
	this module's caller (CageService reads CageLuck).
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

--//Configs
local CutsceneConfig = require(ReplicatedStorage.Shared.Configs.CutsceneConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local TutorialConfig = require(ReplicatedStorage.Shared.Configs.TutorialConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Signal = require(ReplicatedStorage.Shared.Packages.Signal)

--//Modules
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Services
local DataManager = require(ServerScriptService.Server.Data.Manager)
local FunnelAnalytics = require(ServerScriptService.Server.Analytics.FunnelAnalytics)
local CharacterMover = require(ServerScriptService.Server.World.CharacterMover)

local Kinds = script.Parent.Kinds
local Kind = require(Kinds.Kind)

local PROGRESS_KEY = "TutorialSteps"
local COMPLETED_KEY = "TutorialCompleted"
local CUTSCENE_SEEN_KEY = "CutsceneSeen"
-- Funnel numbers: 1 reaching it, 2 the cutscene, then each step.
local FUNNEL_FIRST_STEP = 3

export type Progress = { Completed: boolean, Done: { [string]: boolean } }

local TutorialService = {}

-- Fires (player) when a player finishes the guided first run (the starter
-- pack's offer starts then).
TutorialService.Completed = Signal.new()

local kinds: { [string]: any } = {}
local context: Kind.Context
-- Players whose client has asked for its progress, with the step whose
-- Activate last ran for them.
local current: { [Player]: string | false } = {}

local function isCompleted(player: Player): boolean
	return DataManager.Get(player, COMPLETED_KEY) == true
end

local function isDone(player: Player, stepId: string): boolean
	return DataManager.Owns(player, PROGRESS_KEY, stepId) == true
end

local function progressOf(player: Player): Progress
	local done = {}
	for _, step in TutorialConfig.Steps do
		done[step.Id] = isDone(player, step.Id)
	end
	return { Completed = isCompleted(player), Done = done }
end

local function send(player: Player)
	Net:RemoteEvent(RemoteConfig.Tutorial.Progress.Name):FireClient(player, progressOf(player))
end

local function logStep(player: Player, step: TutorialConfig.Step)
	local index = table.find(TutorialConfig.Steps, step) :: number
	FunnelAnalytics.LogOnboardingStep(player, FUNNEL_FIRST_STEP + index - 1, step.Id)
end

local function markDone(player: Player, step: TutorialConfig.Step)
	DataManager.SetOwned(player, PROGRESS_KEY, step.Id, true)
	logStep(player, step)
end

local function finish(player: Player)
	DataManager.Set(player, COMPLETED_KEY, true)
	current[player] = false
	Net:RemoteEvent(RemoteConfig.Notifications.Confetti.Name):FireClient(player)
	Notify.Send(player, TutorialConfig.COMPLETE_KIND, TutorialConfig.COMPLETE_TEXT)
	TutorialService.Completed:Fire(player)
end

-- Moves the player on to the first step not done, skipping any that are
-- already satisfied, and runs its Activate when it's new. Only once the client
-- has asked: until then nothing is shown, so nothing should start.
local function advance(player: Player)
	if current[player] == nil or isCompleted(player) then
		return
	end
	for _, step in TutorialConfig.Steps do
		if isDone(player, step.Id) then
			continue
		end
		local kind = kinds[step.Kind]
		if kind.IsDone(player, step, context) then
			markDone(player, step)
			continue
		end
		if current[player] ~= step.Id then
			current[player] = step.Id
			if step.GuaranteedCrits then
				context.Services.CritService.Guarantee(player, step.GuaranteedCrits)
			end
			if kind.Activate then
				kind.Activate(player, step, context)
			end
		end
		return
	end
	finish(player)
end

local function complete(player: Player, stepId: string)
	if player.Parent ~= Players or not DataManager.GetData(player) or isCompleted(player) or isDone(player, stepId) then
		return
	end
	local step = TutorialConfig.Get(stepId)
	if not step then
		return
	end
	markDone(player, step)
	advance(player)
	send(player)
end

-- Something that could satisfy a step changed: skip whatever is now done and
-- tell the client if that moved anything.
local function recheck(player: Player)
	if current[player] == nil or player.Parent ~= Players or not DataManager.GetData(player) or isCompleted(player) then
		return
	end
	local before = current[player]
	advance(player)
	if current[player] ~= before or isCompleted(player) then
		send(player)
	end
end

local function once(player: Player, key: string): boolean
	if DataManager.Owns(player, PROGRESS_KEY, key) then
		return false
	end
	DataManager.SetOwned(player, PROGRESS_KEY, key, true)
	return true
end

local function onGetProgress(player: Player): Progress?
	DataManager.YieldUntilLoadedOrReleased(player)
	if player.Parent ~= Players or not DataManager.GetData(player) then
		return nil
	end
	-- Once a session: asking again just reads the progress back, so a client
	-- spamming the remote can't flood the funnel or rerun activations.
	if current[player] == nil and not isCompleted(player) then
		FunnelAnalytics.LogOnboardingStep(player, 1, TutorialConfig.FUNNEL.STARTED)
		current[player] = false
		advance(player)
	end
	return progressOf(player)
end

local function onCutsceneFinished(player: Player)
	if not DataManager.GetData(player) or isCompleted(player) then
		return
	end
	FunnelAnalytics.LogOnboardingStep(player, 2, TutorialConfig.FUNNEL.CUTSCENE)
	DataManager.Set(player, CUTSCENE_SEEN_KEY, true)
	if CutsceneConfig.FinishesTutorial then
		DataManager.Set(player, COMPLETED_KEY, true)
		send(player)
	end
end

-- The first step the player hasn't done and that isn't already satisfied,
-- straight from their data (it doesn't wait for the client to ask).
local function openStep(player: Player): TutorialConfig.Step?
	for _, step in TutorialConfig.Steps do
		if not isDone(player, step.Id) and not kinds[step.Kind].IsDone(player, step, context) then
			return step
		end
	end
	return nil
end

local warnedSpawns: { [string]: boolean } = {}

-- Where a SpawnAt part puts a character: LIFT over its top, facing the way
-- its front face points (flattened, so a tilted part doesn't tip anyone).
local function spawnCFrame(partName: string): CFrame?
	local functional = Workspace:FindFirstChild("Functional")
	local part = functional and functional:FindFirstChild(partName)
	if not part or not part:IsA("BasePart") then
		if not warnedSpawns[partName] then
			warnedSpawns[partName] = true
			warn(`TutorialService: no part Workspace.Functional.{partName}, so new players spawn in the hub`)
		end
		return nil
	end
	local position = part.Position + Vector3.new(0, part.Size.Y / 2 + TutorialConfig.SPAWN.LIFT, 0)
	local look = part.CFrame.LookVector * Vector3.new(1, 0, 1)
	if look.Magnitude < 1e-3 then
		return CFrame.new(position)
	end
	return CFrame.lookAt(position, position + look)
end

-- Moves a newly spawned character to its current step's SpawnAt part, if any.
local function onCharacterAdded(player: Player, character: Model)
	DataManager.YieldUntilLoadedOrReleased(player)
	if player.Parent ~= Players or player.Character ~= character or not DataManager.GetData(player) or isCompleted(player) then
		return
	end
	local step = openStep(player)
	local destination = step and step.SpawnAt and spawnCFrame(step.SpawnAt)
	if not destination or not character:WaitForChild("HumanoidRootPart", 10) then
		return
	end
	-- Only a character that spawned at home: a paid revive spawns one that
	-- RespawnService moves back where it fell, held away from home
	-- (AreaRunService.HoldAway), and that's where it must stay.
	if not context.Services.AreaRunService.IsHome(player) then
		return
	end
	CharacterMover.Move(player, destination, TutorialConfig.SPAWN.ANCHOR_TIME)
end

-- The luck for the cages a player's next drop rolls: the first Cage step they
-- haven't done, while the tutorial runs. Read as the cages are rolled, which is
-- the same moment the clear before it finishes, so it doesn't wait for that
-- step to become current.
function TutorialService.CageLuck(player: Player): { SkipRarities: { string }?, Size: string? }?
	if not DataManager.GetData(player) or isCompleted(player) then
		return nil
	end
	for _, step in TutorialConfig.Steps do
		if step.Kind == "Cage" and not isDone(player, step.Id) then
			return step.Luck
		end
	end
	return nil
end

function TutorialService.Start(Services)
	context = { Services = Services, Complete = complete, Recheck = recheck, Once = once }
	for _, step in TutorialConfig.Steps do
		local module = Kinds:FindFirstChild(step.Kind)
		assert(module and module:IsA("ModuleScript"), `TutorialService: no kind module for {step.Kind}`)
		local kind = require(module) :: any
		kinds[step.Kind] = kind
		if kind.Validate then
			kind.Validate(step)
		end
		kind.Connect(step, context)
	end

	Net:Handle(RemoteConfig.Tutorial.GetProgress.Name, onGetProgress)
	Net:Connect(RemoteConfig.Tutorial.CutsceneFinished.Name, onCutsceneFinished)
	Players.PlayerRemoving:Connect(function(player: Player)
		current[player] = nil
	end)

	local function watch(player: Player)
		player.CharacterAdded:Connect(function(character)
			onCharacterAdded(player, character)
		end)
		if player.Character then
			task.spawn(onCharacterAdded, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
end

return TutorialService
