--[[
	CurrencyService

	Passive income: once per second, every player's PlayerData.BaseAnimals adds its
	AnimalsService.GetAnimalMoneyPerSecond (species rate, size roll and the owner's
	Money2x pass) into PlayerData.Cash. Deliberately a
	single data-driven, server-wide loop rather than piggybacked onto each animal's own
	PathfindingAgent.RunLoop (AnimalsService) - economy bookkeeping shouldn't be
	coupled to whether a given animal's visual NPC instance happens to be spawned, and
	one Cash update per player per second is cheaper than N per-animal writes every
	0.5s.

	Cash itself is a BigNumber (src/shared/Modules/BigNumber.luau), not a plain
	number, so it's replicated to clients via two plain-number Attributes
	(CashMantissa/CashExponent) on the Player instance rather than through
	DataManager.SyncToClient (which silently skips table values) - the same
	Attribute + GetAttributeChangedSignal pattern ReplicatedTween already uses
	for other continuously-changing values. SyncCash also writes the
	formatted string into the leaderstats StringValue for the Roblox player list;
	every cash mutation funnels through it, so no call site updates that itself.

	The player list's second column, "Cash/s", is written by the same Tick from the
	rate it already has in hand - deliberately the *base* rate (GetBaseIncomePerSecond),
	so a five-minute x2 boost doesn't make the whole list jump and then halve again,
	and so the number matches the one rewards and packs are sized from.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local CurrencyConfig = require(ReplicatedStorage.Shared.Configs.CurrencyConfig)

--//Modules
local BigNumber = require(ReplicatedStorage.Shared.Modules.BigNumber)
local ClaimShowcase = require(ReplicatedStorage.Shared.Modules.ClaimShowcase)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

--//Services
local AnimalsService = require(ServerScriptService.Server.NPCs.AnimalsService)
local DataManager = require(ServerScriptService.Server.Data.Manager)
local MoneyBoostService = require(ServerScriptService.Server.Currency.MoneyBoostService)
local MountService = require(ServerScriptService.Server.Mount.MountService)
local FriendBoostService = require(ServerScriptService.Server.Currency.FriendBoostService)
local GoldenHourEvent = require(ServerScriptService.Server.Events.GoldenHourEvent)
local ServerBoostService = require(ServerScriptService.Server.Monetization.ServerBoostService)

local CurrencyService = {}

-- The boosts in GetAnimalMoneyPerSecond that depend on the moment rather than
-- on the player's progress: the timed x2, the friends in the server, a running
-- Golden Hour and a Server Boost.
local function TransientMultiplier(player: Player): number
	return MoneyBoostService.GetMultiplierForPlayer(player)
		* FriendBoostService.GetMultiplierForPlayer(player)
		* GoldenHourEvent.GetMoneyMultiplier()
		* ServerBoostService.GetMultiplier()
end

local function SyncCash(player: Player, cash: BigNumber.BigNumber)
	player:SetAttribute("CashMantissa", cash.mantissa)
	player:SetAttribute("CashExponent", cash.exponent)

	local leaderstats = player:FindFirstChild("leaderstats")
	local cashStat = leaderstats and leaderstats:FindFirstChild("Cash")
	if cashStat then
		cashStat.Value = BigNumber.Format(cash)
	end
end

-- Same job as SyncCash for the "Cash/s" player-list column. Takes the rate rather
-- than computing it, so Tick can pass the figure it already has.
local function SyncIncomePerSecond(player: Player, perSecond: number)
	local leaderstats = player:FindFirstChild("leaderstats")
	local incomeStat = leaderstats and leaderstats:FindFirstChild("Cash/s")
	if incomeStat then
		incomeStat.Value = `{NumberFormat.Format(perSecond)}/s`
	end
end

-- Affordability check + deduction + attribute resync in one call - the
-- reusable spend primitive any service should call instead of hand-rolling
-- Get/Compare/Set/Sync.
function CurrencyService.TrySpend(player: Player, cost: BigNumber.BigNumber): boolean
	local currentCash = BigNumber.FromAny(DataManager.Get(player, "Cash"))
	if not BigNumber.IsGreaterOrEqual(currentCash, cost) then
		return false
	end

	local newCash = BigNumber.Subtract(currentCash, cost)
	DataManager.Set(player, "Cash", newCash)
	SyncCash(player, newCash)
	return true
end

-- Grant-side counterpart to TrySpend - the reusable primitive any service
-- should call to add Cash instead of hand-rolling Get/Add/Set/Sync. Every
-- call is a one-off payout, so it's shown in the claim showcase; passive
-- income goes through Tick instead and isn't.
function CurrencyService.Add(player: Player, amount: number)
	CurrencyService.AddQuietly(player, amount)
	ClaimShowcase.Cash(player, amount)
end

-- Add without the claim showcase card, for a payout that shows itself some
-- other way and comes too often for a card each (a kill's coins).
function CurrencyService.AddQuietly(player: Player, amount: number)
	local currentCash = BigNumber.FromAny(DataManager.Get(player, "Cash"))
	local newCash = BigNumber.Add(currentCash, BigNumber.New(amount))
	DataManager.Set(player, "Cash", newCash)
	SyncCash(player, newCash)
end

-- Overwrites the balance outright. The third of the three primitives (with
-- TrySpend and Add) that own every Cash mutation, so the attribute + leaderstats
-- resync can't be forgotten at a call site.
function CurrencyService.Set(player: Player, cash: BigNumber.BigNumber)
	DataManager.Set(player, "Cash", cash)
	SyncCash(player, cash)
end

local function InitPlayerCash(player: Player)
	DataManager.YieldUntilLoadedOrReleased(player)
	if not player:IsDescendantOf(Players) then
		return
	end

	-- Data/init.lua sets Profiles[player] (which unblocks the yield above) one
	-- line before it builds leaderstats, so the folder isn't guaranteed to exist
	-- yet. SetupLeaderstats is idempotent - calling it here just closes that gap.
	DataManager.SetupLeaderstats(player)
	SyncCash(player, BigNumber.FromAny(DataManager.Get(player, "Cash")))
	-- Populated at join rather than a tick later, so the column never shows a
	-- placeholder 0/s to a player who joined with a full base.
	SyncIncomePerSecond(player, CurrencyService.GetBaseIncomePerSecond(player))
end

-- Cash/s the player's placed base animals pay - what Tick adds every second,
-- boosts and all. 0 before the profile loads.
function CurrencyService.GetIncomePerSecond(player: Player): number
	local baseAnimals = DataManager.Get(player, "BaseAnimals")
	if not baseAnimals then
		return 0
	end

	-- Same function that writes each animal's MoneyPerSecond attribute, so
	-- the client's popups always add up to exactly what's paid here.
	local perSecond = 0
	-- A base animal out on a ride isn't in the base, so it isn't earning.
	local riddenId = MountService.GetRiddenAnimalId(player)
	for animalId, data in baseAnimals do
		if animalId == riddenId then
			continue
		end
		perSecond += AnimalsService.GetAnimalMoneyPerSecond(player, data.AnimalName, data.Size)
	end
	return perSecond
end

-- The same figure with the transient boosts (TransientMultiplier) divided back
-- out - the one progress-scaled rewards and packs are sized from
-- (PlayerProgress, via RewardsService.GetProgress).
--
-- Without this, a five-minute boost, a Golden Hour or a lobby full of friends
-- would silently inflate every daily reward, playtime tier and pack offer, and
-- a player could time their claims around it. Dividing is exact here: each
-- boost is a single scalar factor applied to every animal alike in
-- GetAnimalMoneyPerSecond.
function CurrencyService.GetBaseIncomePerSecond(player: Player): number
	return CurrencyService.GetIncomePerSecond(player) / TransientMultiplier(player)
end

local function Tick()
	for _, player in Players:GetPlayers() do
		local perSecond = CurrencyService.GetIncomePerSecond(player)

		-- Before the skip below, so unequipping every animal actually drops the
		-- column back to 0/s instead of leaving the last rate on screen. Dividing
		-- the figure already in hand is exactly what GetBaseIncomePerSecond does,
		-- and saves a second walk over BaseAnimals per player per second.
		SyncIncomePerSecond(player, perSecond / TransientMultiplier(player))

		if perSecond <= 0 then
			continue
		end

		local currentCash = BigNumber.FromAny(DataManager.Get(player, "Cash"))
		local delta = BigNumber.New(perSecond * CurrencyConfig.CASH_TICK_INTERVAL)
		local newCash = BigNumber.Add(currentCash, delta)

		DataManager.Set(player, "Cash", newCash)
		SyncCash(player, newCash)
	end
end

function CurrencyService.Start(Services)
	for _, player in Players:GetPlayers() do
		task.spawn(InitPlayerCash, player)
	end
	Players.PlayerAdded:Connect(InitPlayerCash)

	task.spawn(function()
		while true do
			task.wait(CurrencyConfig.CASH_TICK_INTERVAL)
			Tick()
		end
	end)
end

return CurrencyService
