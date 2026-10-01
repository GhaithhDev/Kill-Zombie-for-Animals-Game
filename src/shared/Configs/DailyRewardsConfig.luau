--[[
	DailyRewardsConfig

	One reward per day of a 7-day streak. The next day unlocks
	ClaimCooldownSeconds after the last claim; going longer than
	StreakResetSeconds without claiming drops the player back to Day 1, and
	claiming Day 7 wraps the cycle back to Day 1.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local PlayerProgress = require(ReplicatedStorage.Shared.Modules.PlayerProgress)

-- Cash / Pet are fixed. The rest scale with the player (PlayerProgress), so a
-- reward is worth the same effort at every stage and a fresh server's playtime
-- tiers can't be farmed into a skip:
--   CashMinutes - Minutes of their income, never less than Amount (a
--     brand-new player earns nothing yet)
--   AreaPet - rolled from their best area; RareOdds multiplies the weight of
--     its rarest animals (AnimalsConfig.RollAnimal)
-- Resolve turns a scaled reward into the fixed one it pays right now.
--
-- AreaPet is rolled once, up front, by RewardsService.RollReward and handed to
-- the client as a plain Pet reward, so a card shows the exact animal the claim
-- will pay; its size is rolled at the claim. CashMinutes stays scaled and is
-- resolved client-side every time PlayerProgress moves.
-- MoneyBoost is the odd one out: it pays no stat at all, it starts a timed
-- multiplier on passive pet income (MoneyBoostService). Resolve leaves it alone
-- since its worth is a duration, not an amount.
export type DailyReward = {
	Type: "Cash" | "Pet" | "CashMinutes" | "AreaPet" | "MoneyBoost",
	Amount: number?, -- Cash; the minimum for CashMinutes
	Minutes: number?, -- CashMinutes
	DurationMinutes: number?, -- MoneyBoost; how long the multiplier runs
	Multiplier: number?, -- MoneyBoost; label only - MoneyBoostService owns the real factor
	RareOdds: number?, -- AreaPet; nil = normal odds
	Area: string?, -- AreaPet, filled in by Resolve
	Name: string?, -- Pet: key of AnimalsConfig.Pets
	Size: string?, -- Pet; nil rolls one via AnimalsConfig.RollSize
	Image: string?, -- Cash kinds and MoneyBoost; pets use their config Image
}

local DailyRewardsConfig = {}

DailyRewardsConfig.ClaimCooldownSeconds = 24 * 60 * 60
DailyRewardsConfig.StreakResetSeconds = 48 * 60 * 60

-- Opens the frame once per session shortly after joining if a reward is ready
-- (only after the tutorial is done, so it never sits on top of it).
DailyRewardsConfig.AutoOpenOnJoin = true
DailyRewardsConfig.AutoOpenDelaySeconds = 3

DailyRewardsConfig.Rewards = {
	[1] = { Type = "CashMinutes", Minutes = 5, Amount = 3_000, Image = "rbxassetid://108701568917800" },
	[2] = { Type = "MoneyBoost", DurationMinutes = 10, Multiplier = 2, Image = "rbxassetid://72395019481669" },
	[3] = { Type = "AreaPet", RareOdds = 2 },
	[4] = { Type = "CashMinutes", Minutes = 10, Amount = 10_000, Image = "rbxassetid://79110240248425" },
	[5] = { Type = "MoneyBoost", DurationMinutes = 20, Multiplier = 2, Image = "rbxassetid://72395019481669" },
	[6] = { Type = "AreaPet", RareOdds = 3 },
	[7] = { Type = "AreaPet", RareOdds = 10 },
} :: { DailyReward }

DailyRewardsConfig.DayCount = #DailyRewardsConfig.Rewards

-- What a reward pays this player right now: CashMinutes becomes a plain Cash
-- Amount and AreaPet learns its Area. Fixed rewards come back unchanged. Both the card labels and the claim go through
-- this, so they can't disagree beyond a second-old income figure.
function DailyRewardsConfig.Resolve(reward: DailyReward, progress: PlayerProgress.Progress): DailyReward
	if reward.Type == "CashMinutes" then
		return {
			Type = "Cash",
			Amount = math.max(reward.Amount or 0, math.floor(progress.IncomePerSecond * 60 * (reward.Minutes or 0))),
			Image = reward.Image,
		}
	elseif reward.Type == "AreaPet" then
		local resolved = table.clone(reward)
		local hasAnimals = #AnimalsConfig.GetAreaAnimals(progress.BestArea) > 0
		resolved.Area = if hasAnimals then progress.BestArea else PlayerProgress.DEFAULT_AREA
		return resolved
	end
	return reward
end

-- Image and label for a reward, shared by the client cards and the server's
-- claim notification so both describe the reward the same way. Pass scaled
-- rewards through Resolve first; unresolved ones still get a sensible label.
function DailyRewardsConfig.GetDisplay(reward: DailyReward): (string, string)
	if reward.Type == "Cash" then
		return reward.Image or "", `+{NumberFormat.Format(reward.Amount or 0)} Cash`
	elseif reward.Type == "CashMinutes" then
		return reward.Image or "", `{reward.Minutes} min of Cash`
	elseif reward.Type == "MoneyBoost" then
		return reward.Image or "", `x{reward.Multiplier or 2} Money for {reward.DurationMinutes or 0} min`
	elseif reward.Type == "Pet" then
		local pet = reward.Name and AnimalsConfig.Pets[reward.Name]
		local label = if reward.Name then AnimalsConfig.GetDisplayName(reward.Name, reward.Size) else "Pet"
		return (pet and pet.Image) or reward.Image or "", label
	elseif reward.Type == "AreaPet" then
		-- Fallback only: these are decided up front by RewardsService.RollReward
		-- and reach the cards as plain Pet rewards, so this runs only before a
		-- roll has arrived. It names the area's rarest animal rather than the
		-- area itself - an area key ("OceanDepths") is not a label, and a card
		-- must never picture one animal while naming something else.
		local area = reward.Area or PlayerProgress.DEFAULT_AREA
		local petName = AnimalsConfig.GetRarest(area, 1)[1]
		local pet = petName and AnimalsConfig.Pets[petName]
		return (pet and pet.Image) or "", petName or "Pet"
	end
	return "", "?"
end

return DailyRewardsConfig
