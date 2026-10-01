local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerProgress = require(ReplicatedStorage.Shared.Modules.PlayerProgress)

export type PackEntry = {
	-- Minutes of the buyer's pet income (PlayerProgress), so the pack keeps its
	-- value at every stage instead of going worthless after the mid-game.
	Minutes: number,
	-- Never paid less than this - a brand-new player's income is tiny.
	Minimum: number,
}

-- One-shot Cash packs sold in the Shop's Money section. The list is
-- positionally matched to MonetizationConfig.DevProducts.MoneyPack
-- (Money[1] <-> DevProducts.MoneyPack[1], etc.).
--
-- GetAmount is the single source of truth for both halves of a pack:
-- PacksService grants it server-side, ShopController writes it into the tile
-- label and PainPointOffersService sizes its offer with it, so the price tag
-- and the payout can't drift apart.
local PacksConfig = {
	Money = {
		{ Minutes = 5, Minimum = 50_000 },
		{ Minutes = 10, Minimum = 100_000 },
		{ Minutes = 25, Minimum = 250_000 },
		{ Minutes = 50, Minimum = 500_000 },
		{ Minutes = 100, Minimum = 1_000_000 },
	} :: { PackEntry },
}

-- What pack `index` of `section` ("Money") pays a player with this progress
-- right now, or nil for an unknown pack.
function PacksConfig.GetAmount(section: string, index: number, progress: PlayerProgress.Progress): number?
	local entries = (PacksConfig :: any)[section]
	local entry = entries and entries[index]
	if not entry then
		return nil
	end
	return math.max(entry.Minimum, math.floor(progress.IncomePerSecond * 60 * entry.Minutes))
end

return PacksConfig
