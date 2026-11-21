--[[
	Rescue (a world boss objective)

	The Cagebreaker's: an animal is caged at every part in the arena's
	CageSpots folder, each picked at random from the boss's Rescue.Animals at
	Rescue.Size, facing the middle of the arena. Each cage's lock is a
	LockpickService lock (Rescue.Lock) only fight participants can pick.
	Picking it frees the animal into the picker's inventory (quietly: their
	client flies it to them and shows the claim card as it lands), sets the
	cage's RescuedBy and Opened attributes (every client plays the door
	flying off, LockedCageController, and the animal homing in,
	WorldBossController) and counts toward the objective. With every cage
	open it's complete, and the boss's shield drops.

	Reads Shared.Assets.BossAttacks.<AssetFolder>.<CageAsset> (see
	WorldBossConfig.Bosses.<boss>.Rescue) and Shared.Assets.Animals.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local WorldBossConfig = require(ReplicatedStorage.Shared.Configs.WorldBossConfig)

--//Packages
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Modules
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Services
local InventoryService = require(ServerScriptService.Server.Inventory.InventoryService)
local LockpickService = require(ServerScriptService.Server.Lockpick.LockpickService)

local AnimalModels = ReplicatedStorage.Shared.Assets.Animals
local AttackAssets = ReplicatedStorage.Shared.Assets.BossAttacks

-- What a fight hands its objective.
export type Fight = {
	Arena: Model,
	Boss: WorldBossConfig.Boss,
	IsParticipant: (Player) -> boolean,
	Participants: () -> { Player },
	-- (player): they freed an animal.
	OnRescued: (Player) -> (),
	-- (done, total): the count changed.
	OnProgress: (number, number) -> (),
	OnComplete: () -> (),
}

local Rescue = {}

-- The animal's model in the cage: its size's scale, shrunk to fit FitSize
-- if it's bigger, standing on the AnimalSpot, anchored and not in the way.
local function placeAnimal(cage: Model, settings, animalName: string)
	local template = AnimalModels:FindFirstChild(animalName) :: Model?
	local spot = cage:FindFirstChild("AnimalSpot", true) :: Attachment?
	if not template or not spot then
		warn(`Rescue: no Assets.Animals.{animalName} or no AnimalSpot in the cage`)
		return
	end
	local animal = template:Clone()
	animal.Name = "Animal"
	animal:ScaleTo(AnimalsConfig.GetModelScale(animalName, settings.Size))
	local size = animal:GetExtentsSize()
	local widest = math.max(size.X, size.Y, size.Z)
	if widest > settings.FitSize then
		animal:ScaleTo(animal:GetScale() * settings.FitSize / widest)
		size = animal:GetExtentsSize()
	end
	for _, part in animal:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
		end
	end
	-- Feet on the spot, facing out of the cage (its -Z front).
	local _, boxSize = animal:GetBoundingBox()
	local floor = spot.WorldCFrame
	animal:PivotTo(floor * CFrame.new(0, boxSize.Y / 2, 0))
	local boxCFrame = animal:GetBoundingBox()
	animal:PivotTo(animal:GetPivot() + (floor.Position + Vector3.new(0, boxSize.Y / 2, 0) - boxCFrame.Position))
	animal:SetAttribute("AnimalName", animalName)
	animal:SetAttribute("Size", settings.Size)
	animal.Parent = cage
end

-- Starts the objective in `fight`'s arena. Returns a function that removes
-- whatever is left of it (the fight ended).
function Rescue.Begin(fight: Fight): () -> ()
	local settings = fight.Boss.Rescue
	local spots = fight.Arena:FindFirstChild("CageSpots")
	local template = AttackAssets:FindFirstChild(settings.AssetFolder)
	template = template and template:FindFirstChild(settings.CageAsset)
	assert(spots and template, `Rescue: the arena needs CageSpots and BossAttacks.{settings.AssetFolder}.{settings.CageAsset} must exist`)

	local list = spots:GetChildren()
	table.sort(list, function(a, b)
		return a.Name < b.Name
	end)
	local center = fight.Arena:FindFirstChild("BossSpawn") :: BasePart
	local cages: { Model } = {}
	local locks: { LockpickService.Lock } = {}
	local total, done = 0, 0
	local stopped = false

	for _, spot in list do
		if not spot:IsA("BasePart") then
			continue
		end
		total += 1
		local animalName = settings.Animals[math.random(#settings.Animals)]
		local floor = spot.Position - Vector3.new(0, spot.Size.Y / 2, 0)
		local toward = Vector3.new(center.Position.X, floor.Y, center.Position.Z)
		local cage = template:Clone() :: Model
		-- The cage's front (-Z, its door) faces the middle.
		cage:PivotTo(CFrame.lookAt(floor, toward))
		cage.Parent = fight.Arena
		placeAnimal(cage, settings, animalName)
		table.insert(cages, cage)

		local prompt = cage:FindFirstChildWhichIsA("ProximityPrompt", true) :: ProximityPrompt
		local body = cage:FindFirstChild("Body") :: BasePart
		local lock = LockpickService.Register(prompt, {
			Kind = settings.Lock,
			Anchor = body,
			CanPick = fight.IsParticipant,
			OnUnlocked = function(player: Player)
				if stopped then
					return
				end
				InventoryService.GrantAnimal(player, animalName, settings.Size, true)
				cage:SetAttribute("RescuedBy", player.UserId)
				cage:SetAttribute("Opened", true)
				local display = AnimalsConfig.GetDisplayName(animalName, settings.Size)
				Notify.Send(player, "success", TextTemplate.Fill(WorldBossConfig.OBJECTIVE.RESCUED_YOU, { animal = display }))
				for _, other in fight.Participants() do
					if other ~= player then
						Notify.Send(other, "info", TextTemplate.Fill(WorldBossConfig.OBJECTIVE.RESCUED_TOAST, {
							name = player.DisplayName,
							animal = display,
						}))
					end
				end
				task.delay(settings.CleanupTime, function()
					cage:Destroy()
				end)
				done += 1
				fight.OnRescued(player)
				fight.OnProgress(done, total)
				if done >= total then
					fight.OnComplete()
				end
			end,
		})
		table.insert(locks, lock)
	end
	fight.OnProgress(done, total)
	if total == 0 then
		warn("Rescue: the arena's CageSpots has no parts; the shield drops at once")
		fight.OnComplete()
	end

	return function()
		stopped = true
		for _, lock in locks do
			LockpickService.Remove(lock)
		end
		for _, cage in cages do
			cage:Destroy()
		end
	end
end

return Rescue
