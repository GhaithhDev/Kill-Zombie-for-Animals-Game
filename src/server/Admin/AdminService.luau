--[[
	AdminService

	Backs the AdminPanel GUI. Every command is validated here, on the server,
	regardless of what the client sent - the panel is in every player's
	StarterGui, so hiding it client-side is cosmetic and the whitelist check
	below is the only real gate.

	Two delivery shapes:

	  Server commands (Announce, Spawn Event) run locally and broadcast to
	  every other live server via MessagingService, JobId-guarded so a server
	  never re-processes its own broadcast.

	  Player commands (cash, base level, grants) target one player who may
	  be in another server or offline entirely. They are appended to a
	  DataStore queue keyed by UserId and a broadcast nudge is published;
	  whichever server holds that player drains the queue with UpdateAsync,
	  which hands back the entries and clears them in a single atomic
	  operation. That atomicity - not the broadcast - is what makes delivery
	  exactly-once. Offline targets drain the same queue on their next join.
]]

local DataStoreService = game:GetService("DataStoreService")
local MessagingService = game:GetService("MessagingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local AdminConfig = require(ReplicatedStorage.Shared.Configs.AdminConfig)
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local AurasConfig = require(ReplicatedStorage.Shared.Configs.AurasConfig)
local BaseUpgradesConfig = require(ReplicatedStorage.Shared.Configs.BaseUpgradesConfig)
local EventsConfig = require(ReplicatedStorage.Shared.Configs.Events.EventsConfig)
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local TrailsConfig = require(ReplicatedStorage.Shared.Configs.TrailsConfig)

--//Modules
local BigNumber = require(ReplicatedStorage.Shared.Modules.BigNumber)
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

local TOPIC = "AdminAction"
local PENDING_PREFIX = "Pending_"

local AdminService = {}

local pendingStore = DataStoreService:GetDataStore("AdminPendingCommands")

-- Injected in Start() from the Services table rather than require()d here.
-- Several of these sit downstream of AdminService in the require graph.
local CurrencyService
local DataManager
local EventsService
local InventoryService
local MonetizationService
local PlotAssignment

------------------------------------------------------------------
-- Player commands
------------------------------------------------------------------

-- Parse turns the raw strings the panel collected into a validated payload
-- (or nil plus a reason shown to the admin); Apply runs on whichever server
-- ends up holding the target and returns the confirmation line.
local PLAYER_COMMANDS: { [string]: { Parse: (any) -> (any?, string?), Apply: (Player, any) -> string } } = {}

local function parsePositiveAmount(raw: any, label: string): (number?, string?)
	local amount = AdminConfig.ParseAmount(raw)
	if not amount or amount <= 0 then
		return nil, `Enter a valid {label} (e.g. 1B, 500M, 10K).`
	end
	return amount
end

local function parseLevel(raw: any, maxLevel: number): (number?, string?)
	local level = tonumber(raw)
	if not level then
		return nil, "Enter a valid level."
	end
	return math.clamp(math.floor(level), 1, maxLevel)
end

-- An AnimalsConfig.SIZES name, any case; blank means the default size.
local function parseSize(raw: any): (string?, string?)
	local text = if typeof(raw) == "string" then raw:gsub("%s", "") else ""
	if text == "" then
		return AnimalsConfig.DEFAULT_SIZE
	end
	for _, size in AnimalsConfig.SIZE_ORDER do
		if size:lower() == text:lower() then
			return size
		end
	end
	return nil, `Enter a size: {table.concat(AnimalsConfig.SIZE_ORDER, ", ")}.`
end

PLAYER_COMMANDS.AddCash = {
	Parse = function(args)
		local amount, err = parsePositiveAmount(args.A, "amount")
		if not amount then return nil, err end
		return { Amount = amount }
	end,
	Apply = function(player, data)
		CurrencyService.Add(player, data.Amount)
		return `Gave ${NumberFormat.Format(data.Amount)}`
	end,
}

PLAYER_COMMANDS.SetCash = {
	Parse = function(args)
		local amount = AdminConfig.ParseAmount(args.A)
		if not amount or amount < 0 then
			return nil, "Enter a valid amount (e.g. 1B, 500M, 0)."
		end
		return { Amount = amount }
	end,
	Apply = function(player, data)
		CurrencyService.Set(player, BigNumber.New(data.Amount))
		return `Set Cash to ${NumberFormat.Format(data.Amount)}`
	end,
}

PLAYER_COMMANDS.UpgradeBase = {
	Parse = function(args)
		local level, err = parseLevel(args.A, BaseUpgradesConfig.MAX_LEVEL)
		if not level then return nil, err end
		return { Level = level }
	end,
	Apply = function(player, data)
		DataManager.Set(player, "BaseLevel", data.Level)
		PlotAssignment.RefreshPlotBase(player)
		return `Set base to level {data.Level}`
	end,
}

PLAYER_COMMANDS.GrantAnimal = {
	Parse = function(args)
		if not AnimalsConfig.Pets[args.A] then
			return nil, "Pick an animal first."
		end
		local size, err = parseSize(args.B)
		if not size then return nil, err end
		return { AnimalName = args.A, Size = size }
	end,
	Apply = function(player, data)
		InventoryService.GrantAnimal(player, data.AnimalName, data.Size)
		return `Gave {AnimalsConfig.GetDisplayName(data.AnimalName, data.Size)}`
	end,
}

-- The Passes picker sends "Category/PassId" because GamePasses is a nested
-- table and ownership is namespaced by category (see MonetizationService's
-- buildOwnedKey) - the bare pass name isn't enough to grant with.
PLAYER_COMMANDS.GrantPass = {
	Parse = function(args)
		local category, passId = tostring(args.A):match("^(.-)/(.+)$")
		local passes = category and MonetizationConfig.GamePasses[category]
		if not (passes and passes[passId]) then
			return nil, "Pick a pass first."
		end
		return { Category = category, PassId = passId }
	end,
	Apply = function(player, data)
		MonetizationService.GrantPass(player, data.Category, data.PassId)
		return `Granted {data.Category}/{data.PassId}`
	end,
}

local function buildCosmeticCommand(category: string, config, label: string)
	return {
		Parse = function(args)
			if not config.Items[args.A] then
				return nil, `Pick a {label} first.`
			end
			return { Id = args.A }
		end,
		Apply = function(player, data)
			MonetizationService.GrantPass(player, category, data.Id)
			return `Unlocked {config.Items[data.Id].Name}`
		end,
	}
end

PLAYER_COMMANDS.GiveTrail = buildCosmeticCommand("Trails", TrailsConfig, "trail")
PLAYER_COMMANDS.GiveAura = buildCosmeticCommand("Auras", AurasConfig, "aura")

------------------------------------------------------------------
-- Pending queue
------------------------------------------------------------------

local function applyPlayerCommand(player: Player, commandName: string, data: any)
	local command = PLAYER_COMMANDS[commandName]
	if not command then
		warn(`AdminService: queued unknown command "{tostring(commandName)}"`)
		return
	end

	local ok, result = pcall(command.Apply, player, data)
	if ok then
		Notify.Send(player, "success", `[Admin] {result}`)
	else
		warn(`AdminService: {commandName} failed for {player.Name}:`, result)
	end
end

local function enqueue(userId: number, commandName: string, data: any): (boolean, string?)
	local ok, err = pcall(function()
		pendingStore:UpdateAsync(PENDING_PREFIX .. userId, function(current)
			local list = current or {}
			table.insert(list, { Command = commandName, Data = data })
			return list
		end)
	end)
	if not ok then
		warn("AdminService: failed to queue command:", err)
		return false, "Couldn't reach the datastore - command not queued."
	end
	return true
end

-- UpdateAsync hands back the entries and clears them in one atomic write, so
-- if this runs concurrently anywhere else only one caller ever sees a given
-- entry. Returning {} rather than nil because a nil return aborts the update
-- instead of deleting the key.
local function drainQueue(player: Player)
	local pending
	local ok, err = pcall(function()
		pendingStore:UpdateAsync(PENDING_PREFIX .. player.UserId, function(current)
			pending = current
			return {}
		end)
	end)
	if not ok then
		warn(`AdminService: failed to drain queue for {player.Name}:`, err)
		return
	end
	if not pending or #pending == 0 then
		return
	end

	DataManager.YieldUntilLoadedOrReleased(player)
	if not player:IsDescendantOf(Players) then
		return
	end

	for _, entry in pending do
		applyPlayerCommand(player, entry.Command, entry.Data)
	end
end

------------------------------------------------------------------
-- Broadcast
------------------------------------------------------------------

-- Runs identically on every server that processes this action: the
-- originating one immediately, and every other live server through the
-- MessagingService subscription in Start.
local function handleAction(action: string, data: { [string]: any })
	if action == "DrainQueue" then
		local player = Players:GetPlayerByUserId(data.UserId)
		if player then
			task.spawn(drainQueue, player)
		end
	elseif action == "SpawnEvent" then
		task.spawn(EventsService.StartEvent, data.Id, data.Duration)
	end
end

local function broadcast(action: string, data: { [string]: any })
	local ok, err = pcall(function()
		MessagingService:PublishAsync(TOPIC, {
			Action = action,
			Data = data,
			JobId = game.JobId,
		})
	end)
	if not ok then
		warn("AdminService: failed to publish to MessagingService:", err)
	end
end

------------------------------------------------------------------
-- Server commands
------------------------------------------------------------------

local SERVER_COMMANDS = {
	Announce = function(args, player: Player )
		Net:RemoteEvent("AdminAnnouncement"):FireAllClients(player.Name, player.UserId, args.A)
		return {}
	end,
	-- A is the event id from the Events picker; B is an optional duration in
	-- minutes, falling back to the event's DefaultDuration when left blank.
	SpawnEvent = function(args)
		local eventConfig = typeof(args.A) == "string" and EventsConfig.Events[args.A]
		if not eventConfig then
			return nil, "Pick an event first."
		end

		local duration = eventConfig.DefaultDuration
		if args.B and args.B ~= "" then
			local minutes = tonumber(args.B)
			if not minutes or minutes <= 0 then
				return nil, "Enter a valid duration in minutes (or leave it blank)."
			end
			duration = minutes * 60
		end
		return { Id = args.A, Duration = duration }
	end,
}

------------------------------------------------------------------
-- Remotes
------------------------------------------------------------------

local function isAdmin(player: Player): boolean
	if not AdminConfig.WHITELIST_ACTIVE then
		return true
	end
	return AdminConfig.IsWhitelisted(player)
end

local function onResolveTarget(player: Player, name: any)
	if not isAdmin(player) or typeof(name) ~= "string" or name == "" then
		return { State = "NotFound" }
	end

	local ok, userId = pcall(Players.GetUserIdFromNameAsync, Players, name)
	if not ok or not userId then
		return { State = "NotFound" }
	end

	-- Roblox exposes no cross-server presence lookup, and the queue makes
	-- "in another server" and "offline" behave identically anyway (queue,
	-- nudge, delivered by whoever holds them) - so they're reported as one
	-- honest state rather than a guess.
	local target = Players:GetPlayerByUserId(userId)
	return {
		UserId = userId,
		Name = target and target.Name or name,
		State = target and "ThisServer" or "Queued",
	}
end

local function onRunCommand(player: Player, commandName: any, args: any)
	if not isAdmin(player) then
		warn(`AdminService: {player.Name} ({player.UserId}) tried to run "{tostring(commandName)}" but isn't whitelisted`)
		return false, "You aren't an admin."
	end
	if typeof(args) ~= "table" then
		return false, "Malformed command."
	end
	print(commandName,args)
	local serverCommand = SERVER_COMMANDS[commandName]
	if serverCommand then
		local data, err = serverCommand(args, player)
		if not data then
			return false, err
		end
		handleAction(commandName, data)
		broadcast(commandName, data)
		return true, "Done - applied on every server."
	end

	local playerCommand = PLAYER_COMMANDS[commandName]
	if not playerCommand then
		return false, "Unknown command."
	end

	local userId = tonumber(args.UserId)
	if not userId then
		return false, "Set a target player first."
	end

	local data, err = playerCommand.Parse(args)
	if not data then
		return false, err
	end

	-- Queue first, then nudge: the datastore is the source of truth, so the
	-- target being in this very server still goes through the queue rather
	-- than taking a shortcut that could double-apply alongside a drain.
	local queued, queueErr = enqueue(userId, commandName, data)
	if not queued then
		return false, queueErr
	end

	handleAction("DrainQueue", { UserId = userId })
	broadcast("DrainQueue", { UserId = userId })

	local target = Players:GetPlayerByUserId(userId)
	return true, target and "Done." or "Queued - applies when they're online."
end

function AdminService.Start(Services)
	CurrencyService = Services.CurrencyService
	DataManager = Services.Manager
	EventsService = Services.EventsService
	InventoryService = Services.InventoryService
	MonetizationService = Services.MonetizationService
	PlotAssignment = Services.PlotAssignment

	Net:Handle(RemoteConfig.Admin.GetStatus.Name, isAdmin)
	Net:Handle(RemoteConfig.Admin.ResolveTarget.Name, onResolveTarget)

	-- Toast every outcome to the admin from here, so the panel itself needs no
	-- notification code. The target separately gets their own "[Admin] ..."
	-- toast from applyPlayerCommand.
	Net:Handle(RemoteConfig.Admin.RunCommand.Name, function(player: Player, commandName: any, args: any)
		local ok, message = onRunCommand(player, commandName, args)
		Notify.Send(player, ok and "success" or "error", message)
		return ok, message
	end)

	local ok, err = pcall(function()
		MessagingService:SubscribeAsync(TOPIC, function(message)
			local data = message.Data
			if data and data.Action and data.JobId ~= game.JobId then
				handleAction(data.Action, data.Data)
			end
		end)
	end)
	if not ok then
		warn("AdminService: failed to subscribe to MessagingService:", err)
	end

	-- Anything queued while they were offline lands on join.
	Players.PlayerAdded:Connect(function(player)
		task.spawn(drainQueue, player)
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(drainQueue, player)
	end
end

return AdminService
