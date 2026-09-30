export type BoostPass = {
	PassId: string,
	FrameName: string,
	Multiplier: number,
}

-- Permanent multiplier passes sold in the Shop's Gamepasses section. PassId
-- must match the MonetizationConfig.GamePasses.Boosts key exactly; FrameName is
-- the tile's child name under Shop.ScrollingFrame.GamepassesFrame.Background.
--
-- Shared by ShopController (tile wiring), CurrencyService (Money2x on passive
-- income) and GrowingEggsService (HatchSpeed2x on egg GrowTime) so the
-- multiplier is defined once.
return {
	Money2x = {
		PassId = "Money2x",
		FrameName = "2xMoney",
		Multiplier = 2,
	},

	HatchSpeed2x = {
		PassId = "HatchSpeed2x",
		FrameName = "2xHatchSpeed",
		Multiplier = 2,
	},
} :: { [string]: BoostPass }
