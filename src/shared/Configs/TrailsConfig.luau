local TrailsConfig = {}

export type Item = {
	Name: string,
	CashCost: number,
}

-- Keyed by name - must match the MonetizationConfig.GamePasses.Trails key
-- exactly (ownership is tracked via MonetizationService.OwnsPass(player,
-- "Trails", id), stored under a "Trails_<id>" key) AND the
-- ReplicatedStorage.Shared.Assets.Trails folder name exactly (equip visuals
-- are looked up by this same id).
--
-- CashCost is spent through CurrencyService.TrySpend, and the card's price
-- label is written from it.
TrailsConfig.Items = {
	Green = { Name = "Green Trail", CashCost = 8_000 },
	Blue = { Name = "Blue Trail", CashCost = 1_000_000 },
	Purple = { Name = "Purple Trail", CashCost = 40_000_000 },
	Red = { Name = "Red Trail", CashCost = 1_000_000_000 },
	Yellow = { Name = "Yellow Trail", CashCost = 10_000_000_000 },
} :: { [string]: Item }

return TrailsConfig
