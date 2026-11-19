--[[
	ClaimShowcase

	Server-side entry point for the row of cards ClaimShowcaseController pops up
	over the hotbar whenever a player gets Cash or an animal.

	Most sources need no call of their own, because the grant primitives fire it:
	CurrencyService.Add (Cash) and InventoryService.GrantAnimal (animals: cage
	picks, rewards) and GiftingService (a gift received). Passive income
	(CurrencyService's Tick) goes around all of this on purpose: a card a second
	would bury the real ones.

	Lives in src/shared/Modules for the same reason Notify does: it's the folder
	both bootstraps auto-require. The API is server-only and asserts as much.
	(Ported from Throw Food for Animals; animals carry their size here.)
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

--//Configs
local ClaimShowcaseConfig = require(ReplicatedStorage.Shared.Configs.ClaimShowcaseConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

local ClaimShowcase = {}

local function Fire(player: Player, kind: string, value: number | string, extra: string?)
	assert(RunService:IsServer(), "ClaimShowcase can only be called from the server")
	Net:RemoteEvent(RemoteConfig.Notifications.ClaimShowcase.Name):FireClient(player, kind, value, extra)
end

function ClaimShowcase.Cash(player: Player, amount: number)
	if amount > 0 then
		Fire(player, ClaimShowcaseConfig.Kinds.Cash, amount)
	end
end

-- `size` is the animal's AnimalsConfig.SIZES key, so the card names it the way
-- the backpack does ("Huge Chicken").
function ClaimShowcase.Animal(player: Player, animalName: string, size: string)
	Fire(player, ClaimShowcaseConfig.Kinds.Animal, animalName, size)
end

return ClaimShowcase
