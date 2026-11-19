--[[
	AdminPlayerCommands

	The panel's Player and Give rows: commands aimed at one player who may be
	in this server, another one, or offline. AdminService queues each in a
	DataStore and whichever server holds the player applies it, so these run
	exactly once, even on a later join.

	Each command has two halves:
	  Parse  on the admin's server: the raw panel strings (A = first box or
	         picked id, B = second box) into a validated payload, or nil plus a
	         reason shown to the admin.
	  Apply  on the target's server: does it, and returns the line the target
	         is toasted with.

	(The split into modules comes from Throw Food for Animals; the commands
	are this game's.)
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local AdminConfig = require(ReplicatedStorage.Shared.Configs.AdminConfig)
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local AurasConfig = require(ReplicatedStorage.Shared.Configs.AurasConfig)
local BaseUpgradesConfig = require(ReplicatedStorage.Shared.Configs.BaseUpgradesConfig)
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local TrailsConfig = require(ReplicatedStorage.Shared.Configs.TrailsConfig)

--//Modules
local BigNumber = require(ReplicatedStorage.Shared.Modules.BigNumber)

--//Packages
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

-- Injected in Start() from Services: several of these sit downstream of the
-- admin modules in the require graph.
local AnimalsService
local CurrencyService
local DataManager
local InventoryService
local MonetizationService
local PlotAssignment

export type Command = {
	Parse: (args: { [string]: any }) -> (any?, string?),
	Apply: (player: Player, data: any) -> string,
}

local AdminPlayerCommands = {}

local Commands: { [string]: Command } = {}
AdminPlayerCommands.Commands = Commands

------------------------------------------------------------------
-- Parsing helpers
------------------------------------------------------------------

local function parsePositiveAmount(raw: any, label: string): (number?, string?)
	local amount = AdminConfig.ParseAmount(raw)
	if not amount or amount <= 0 then
		return nil, `Enter a valid {label} (e.g. 1B, 500M, 10K).`
	end
	return amount
end

local function parseLevel(raw: any, maxLevel: number): (number?, string?)
	local level = AdminConfig.ParseNumber(raw)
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

-- Rows with nothing to parse (Clear Inventory, Reset Data).
local function noArgs(_args): (any?, string?)
	return {}
end

------------------------------------------------------------------
-- Economy
------------------------------------------------------------------

Commands.AddCash = {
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

Commands.SetCash = {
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

Commands.UpgradeBase = {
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

------------------------------------------------------------------
-- Grants
------------------------------------------------------------------

-- A = the picked animal, B = its size (blank for Normal).
Commands.GrantAnimal = {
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
Commands.GrantPass = {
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

local function buildCosmeticCommand(category: string, config, label: string): Command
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

Commands.GiveTrail = buildCosmeticCommand("Trails", TrailsConfig, "trail")
Commands.GiveAura = buildCosmeticCommand("Auras", AurasConfig, "aura")

------------------------------------------------------------------
-- Debug
------------------------------------------------------------------

-- Every animal goes: the placed ones come off the base first (back into the
-- inventory), then every inventory entry and its Tool is removed.
Commands.ClearInventory = {
	Parse = noArgs,
	Apply = function(player)
		AnimalsService.UnequipAllBaseAnimals(player)
		local ids = {}
		for animalId in DataManager.Get(player, "InventoryAnimals") or {} do
			table.insert(ids, animalId)
		end
		for _, animalId in ids do
			InventoryService.RemoveAnimal(player, animalId)
		end
		return `Removed {#ids} pets`
	end,
}

-- A fresh save, then a kick: every service holds state built from the old
-- data, and only a fresh join rebuilds all of it. Robux purchases are kept
-- (AdminConfig.RESET_KEEP_KEYS). Deferred a frame so the toast from this
-- command goes out first.
Commands.ResetData = {
	Parse = noArgs,
	Apply = function(player)
		DataManager.Reset(player, AdminConfig.RESET_KEEP_KEYS)
		task.defer(function()
			player:Kick(AdminConfig.RESET_KICK_MESSAGE)
		end)
		return "Your data was reset"
	end,
}

function AdminPlayerCommands.Start(Services: { [string]: any })
	AnimalsService = Services.AnimalsService
	CurrencyService = Services.CurrencyService
	DataManager = Services.Manager
	InventoryService = Services.InventoryService
	MonetizationService = Services.MonetizationService
	PlotAssignment = Services.PlotAssignment
end

return AdminPlayerCommands
