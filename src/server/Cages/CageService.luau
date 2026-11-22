--[[
	CageService

	The reward for clearing an area. Every party member inside at the clear
	(EncounterService.Cleared) gets their own CagesConfig.CAGE_COUNT cages,
	each holding an animal rolled from the area's animals
	(AnimalsConfig.RollAnimal) at a rolled size. They open one and get its
	animal; the others are gone.

	The cages exist only on that player's client (CagesController: the drop
	cutscene, the bars bursting, the animal flying to them). They land in the
	middle of the area, which is sent along, since the client may not have the
	area's box (streaming). The server rolls them and keeps them in the profile
	(PendingCages). The pick is saved at once, and the animal is granted
	CagesConfig.GetOpenTime(animal) later (rarer animals build up longer), as
	the client's animation brings it to the player.

	Cages are never lost: a new clear, the run ending (the whole party back in
	the safe zone, AreaRunService.Reset) with them still unopened, or joining
	with cages still saved (they left before the animal arrived), grants the
	picked one, or a random one if they never picked, with a toast. When the
	run ends, the client is told to take its cages down (Cages.Removed).
]]

--//Services
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local CagesConfig = require(ReplicatedStorage.Shared.Configs.CagesConfig)
local PartyConfig = require(ReplicatedStorage.Shared.Configs.PartyConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Signal = require(ReplicatedStorage.Shared.Packages.Signal)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Modules
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Services
local AreaPresence = require(ServerScriptService.Server.Combat.AreaPresence)
local DataManager = require(ServerScriptService.Server.Data.Manager)
-- Taken from Start's Services, like AreaUnlockService does.
local AnimalsService
local InventoryService
local PartyService
local TutorialService

local PENDING_KEY = "PendingCages"

type Cage = { Animal: string, Size: string }
-- Picked: the index of the cage they opened, once they have.
type Pending = { Id: string, Area: string, Cages: { Cage }, Picked: number? }

local CageService = {}

-- (player): a cage's animal reached the player, the picked one after its
-- reveal or one opened for them.
CageService.Opened = Signal.new()

local fill = TextTemplate.Fill

local function getPending(player: Player): Pending?
	local pending = DataManager.Get(player, PENDING_KEY)
	return if pending and pending.Id then pending else nil
end

-- Grants the cage they picked once its animation has had time to finish.
local function finishPick(player: Player, id: string)
	local pending = getPending(player)
	if not pending or pending.Id ~= id or not pending.Picked then
		return -- already granted (a new clear came first), or they left
	end
	DataManager.Set(player, PENDING_KEY, {})
	local cage = pending.Cages[pending.Picked]
	-- Quiet: the cage reveal has just flown this animal into the player and
	-- popped its claim card on landing (CagesController).
	if InventoryService.GrantAnimal(player, cage.Animal, cage.Size, true) then
		CageService.Opened:Fire(player)
	end
end

-- Grants the player's waiting cages when they didn't get to finish opening
-- them: the one they picked, or one at random if they never picked.
local function openForThem(player: Player)
	local pending = getPending(player)
	if not pending then
		return
	end
	DataManager.Set(player, PENDING_KEY, {})
	local cage = pending.Cages[pending.Picked or math.random(#pending.Cages)]
	if cage and InventoryService.GrantAnimal(player, cage.Animal, cage.Size) then
		Notify.Send(player, CagesConfig.AUTO_OPENED_KIND, fill(CagesConfig.AUTO_OPENED_TEXT, {
			animal = AnimalsConfig.GetDisplayName(cage.Animal, cage.Size),
		}))
		CageService.Opened:Fire(player)
	end
end

local function drop(player: Player, areaName: string, membersInside: number)
	if player.Parent ~= Players or not DataManager.GetData(player) then
		return
	end
	openForThem(player)

	-- Stages roll from their biome's animals; the last stage's cages are luckier.
	local stage = AreasConfig.Items[areaName]
	local biome = AreasConfig.BiomeOf(areaName)
	-- Every party member who fought it with them adds party luck.
	local partyLuck = PartyConfig.LuckMultiplier(membersInside)
	local rareOdds = (stage and stage.CageRareOdds or 1) * partyLuck
	-- A new player's first cages are luckier (TutorialConfig's Cage step).
	local luck = TutorialService.CageLuck(player)
	local cages = {}
	for i = 1, CagesConfig.CAGE_COUNT do
		local animal = AnimalsConfig.RollAnimal(biome, rareOdds, luck and luck.SkipRarities)
		if not animal then
			warn(`CageService: area "{areaName}" has no animals in AnimalsConfig, so it drops no cages`)
			return
		end
		cages[i] = { Animal = animal, Size = luck and luck.Size or AnimalsConfig.RollSize() }
	end

	local pending: Pending = { Id = HttpService:GenerateGUID(false), Area = areaName, Cages = cages }
	DataManager.Set(player, PENDING_KEY, pending)

	-- What the client shows on each cage's label, worked out here so it
	-- includes the player's own boosts.
	local shown = {}
	for i, cage in cages do
		shown[i] = {
			Animal = cage.Animal,
			Size = cage.Size,
			MoneyPerSecond = AnimalsService.GetAnimalMoneyPerSecond(player, cage.Animal, cage.Size),
		}
	end

	-- The middle of the area's floor. Wherever the player stands or looks,
	-- that's inside the area and clear of its walls.
	local area = AreaPresence.GetArea(areaName)
	local spot = area and area.CFrame.Position - Vector3.new(0, area.Size.Y / 2, 0)
	Net:RemoteEvent(RemoteConfig.Cages.Dropped.Name):FireClient(player, pending.Id, shown, spot)
	if partyLuck > 1 then
		Notify.Send(player, PartyConfig.DROP_LUCK_KIND, fill(PartyConfig.DROP_LUCK_TEXT, { percent = PartyConfig.LuckPercent(membersInside) }))
	end
end

-- The run is over: whatever a member left unopened is opened for them, and
-- their client takes those cages down. A cage they already picked finishes on
-- its own (finishPick), so its reveal isn't cut short.
local function onRunReset(partyId: number)
	for _, member in PartyService.GetMembers(partyId) do
		local pending = getPending(member)
		if pending and not pending.Picked then
			openForThem(member)
			Net:RemoteEvent(RemoteConfig.Cages.Removed.Name):FireClient(member, pending.Id)
		end
	end
end

local function onPick(player: Player, id: any, index: any)
	if typeof(id) ~= "string" or typeof(index) ~= "number" then
		return
	end
	local pending = getPending(player)
	local cage = pending and pending.Id == id and not pending.Picked and pending.Cages[index]
	if not cage then
		return
	end
	pending.Picked = index
	task.delay(CagesConfig.GetOpenTime(cage.Animal), finishPick, player, id)
end

function CageService.Start(Services)
	AnimalsService = Services.AnimalsService
	InventoryService = Services.InventoryService
	PartyService = Services.PartyService
	TutorialService = Services.TutorialService

	Services.AreaRunService.Reset:Connect(onRunReset)

	Services.EncounterService.Cleared:Connect(function(areaName: string, players: { Player })
		for _, player in players do
			task.spawn(drop, player, areaName, #players)
		end
	end)

	Net:Connect(RemoteConfig.Cages.Pick.Name, onPick)

	-- Cages saved from a session that ended before the pick.
	local function onPlayerAdded(player: Player)
		DataManager.YieldUntilLoadedOrReleased(player)
		if player:IsDescendantOf(Players) then
			openForThem(player)
		end
	end
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
end

return CageService
