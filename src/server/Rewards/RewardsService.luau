--[[
	RewardsService

	Pays out the reward shape DailyRewardsService and PlaytimeRewardsService
	share (DailyRewardsConfig.DailyReward), including the progress-scaled kinds
	(CashMinutes, AreaPet), and owns the numbers those
	kinds - and PacksConfig's Shop packs - are sized from (PlayerProgress).

	GetProgress computes them fresh for every grant. The same numbers are also
	pushed once a second as never-saved PlayerData values (only an actual change
	replicates), so a card or tile label the client draws with
	PlayerProgress.Read matches what the server pays.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local DailyRewardsConfig = require(ReplicatedStorage.Shared.Configs.DailyRewardsConfig)

--//Modules
local PlayerProgress = require(ReplicatedStorage.Shared.Modules.PlayerProgress)

--//Services
local AreaUnlockService = require(ServerScriptService.Server.Combat.AreaUnlockService)
local DataManager = require(ServerScriptService.Server.Data.Manager)
local CurrencyService
local InventoryService
local MoneyBoostService
local PowerBoostService

local PUSH_INTERVAL = 1 -- seconds between PlayerProgress pushes

local RewardsService = {}

-- Fires (player, newArea) when a player's BestArea moves on. Unlocks only ever
-- grow, so every fire is an upgrade -
-- what the daily/playtime services re-roll their unclaimed rewards from.
local bestAreaChanged = Instance.new("BindableEvent")
RewardsService.BestAreaChanged = bestAreaChanged.Event

local lastBestArea: { [Player]: string } = {}

-- The income figure is deliberately the *base* rate, with timed boosts left
-- out: a reward sized off a boosted rate would pay double for as long as the
-- boost ran, and players would learn to save their claims for it.
function RewardsService.GetProgress(player: Player): PlayerProgress.Progress
	return {
		IncomePerSecond = CurrencyService.GetBaseIncomePerSecond(player),
		-- The biome, not the stage: rewards roll its animals and re-roll only
		-- when the player reaches a new one.
		BestArea = AreasConfig.BiomeOf(AreaUnlockService.GetBestArea(player)),
	}
end

-- Whether a configured reward can be paid at all - a typo'd name or a missing
-- amount is a config bug the claim should refuse rather than half-grant.
function RewardsService.IsValid(reward: DailyRewardsConfig.DailyReward): boolean
	if reward.Type == "Cash" then
		return type(reward.Amount) == "number" and reward.Amount > 0
	elseif reward.Type == "CashMinutes" then
		return type(reward.Minutes) == "number" and reward.Minutes > 0 and type(reward.Amount) == "number"
	elseif reward.Type == "MoneyBoost" or reward.Type == "PowerBoost" then
		return type(reward.DurationMinutes) == "number" and reward.DurationMinutes > 0
	elseif reward.Type == "Pet" then
		return reward.Name ~= nil and AnimalsConfig.Pets[reward.Name] ~= nil and (reward.Size == nil or AnimalsConfig.IsSize(reward.Size))
	elseif reward.Type == "AreaPet" then
		return reward.RareOdds == nil or (type(reward.RareOdds) == "number" and reward.RareOdds > 0)
	end
	return false
end

-- The concrete reward an AreaPet pays if it were claimed right now, so the
-- card can show that exact animal instead of a generic area name. Every other
-- kind comes back from Resolve unchanged - CashMinutes deliberately stays
-- scaled, since its card tracks income live.
--
-- The size is deliberately not rolled here: a card only shows a name and an
-- image, so Grant still rolls it fresh at claim time.
function RewardsService.RollReward(
	reward: DailyRewardsConfig.DailyReward,
	progress: PlayerProgress.Progress
): DailyRewardsConfig.DailyReward
	local resolved = DailyRewardsConfig.Resolve(reward, progress)
	if resolved.Type ~= "AreaPet" then
		return resolved
	end
	return { Type = "Pet", Name = AnimalsConfig.RollAnimal(resolved.Area :: string, resolved.RareOdds), Size = resolved.Size }
end

-- Pays the reward as it resolves for this player right now and returns the
-- label of what they actually got (the rolled animal by name and size), for
-- the claim toast.
function RewardsService.Grant(player: Player, reward: DailyRewardsConfig.DailyReward): string
	local resolved = DailyRewardsConfig.Resolve(reward, RewardsService.GetProgress(player))

	if resolved.Type == "Cash" then
		CurrencyService.Add(player, resolved.Amount)
	elseif resolved.Type == "MoneyBoost" then
		MoneyBoostService.Grant(player, resolved.DurationMinutes)
	elseif resolved.Type == "PowerBoost" then
		PowerBoostService.Grant(player, resolved.DurationMinutes)
	elseif resolved.Type == "Pet" or resolved.Type == "AreaPet" then
		local animalName = if resolved.Type == "Pet"
			then resolved.Name :: string
			else AnimalsConfig.RollAnimal(resolved.Area :: string, resolved.RareOdds) :: string
		local size = resolved.Size or AnimalsConfig.RollSize()
		InventoryService.GrantAnimal(player, animalName, size)
		resolved = { Type = "Pet", Name = animalName, Size = size }
	end

	local _, label = DailyRewardsConfig.GetDisplay(resolved)
	return label
end

local function pushProgress(player: Player)
	if not DataManager.GetData(player) then
		return -- profile not loaded yet (or already released)
	end
	local progress = RewardsService.GetProgress(player)

	-- Fired before the values replicate, and BindableEvent handlers run
	-- synchronously, so the re-rolled rewards are already in place by the time
	-- a client reacts to the new BestArea and re-asks for its status. Nothing
	-- fires on the first push: that is the area the rewards were rolled from at
	-- join, not a move.
	local previous = lastBestArea[player]
	lastBestArea[player] = progress.BestArea
	if previous and previous ~= progress.BestArea then
		bestAreaChanged:Fire(player, progress.BestArea)
	end

	for _, key in PlayerProgress.KEYS do
		DataManager.SyncToClient(player, key, (progress :: any)[key])
	end
end

function RewardsService.Start(Services)
	CurrencyService = Services.CurrencyService
	InventoryService = Services.InventoryService
	MoneyBoostService = Services.MoneyBoostService
	PowerBoostService = Services.PowerBoostService

	Players.PlayerRemoving:Connect(function(player)
		lastBestArea[player] = nil
	end)

	task.spawn(function()
		while true do
			task.wait(PUSH_INTERVAL)
			for _, player in Players:GetPlayers() do
				-- One bad player (or a service still starting) mustn't stop the loop for everyone.
				local ok, err = pcall(pushProgress, player)
				if not ok then
					warn(`RewardsService: couldn't push progress for {player.Name}: {err}`)
				end
			end
		end
	end)
end

return RewardsService
