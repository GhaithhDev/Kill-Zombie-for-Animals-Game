local AurasConfig = {}

export type Item = {
	Name: string,
	CashCost: number,
}

-- Keyed by name - must match the MonetizationConfig.GamePasses.Auras key
-- exactly (ownership is tracked via MonetizationService.OwnsPass(player,
-- "Auras", id), stored under an "Auras_<id>" key) AND the
-- ReplicatedStorage.Shared.Assets.Auras part name exactly (equip visuals are
-- looked up by this same id).
--
-- CashCost is spent through CurrencyService.TrySpend, and the card's price
-- label is written from it.
AurasConfig.Items = {
	Purple = { Name = "Purple Aura", CashCost = 30_000 },
	Red = { Name = "Red Aura", CashCost = 4_000_000 },
	Yellow = { Name = "Yellow Aura", CashCost = 150_000_000 },
	Green = { Name = "Green Aura", CashCost = 3_000_000_000 },
	Blue = { Name = "Blue Aura", CashCost = 30_000_000_000 },
} :: { [string]: Item }

return AurasConfig
