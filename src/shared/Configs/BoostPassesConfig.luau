export type BoostPass = {
	PassId: string,
	FrameName: string,
	Multiplier: number,
}

-- Permanent multiplier passes sold in the Shop's Passes section. PassId
-- must match the MonetizationConfig.GamePasses.Boosts key exactly; FrameName is
-- the tile's name, found anywhere under Shop.ScrollingFrame (they live in
-- PassesFrame.Background).
--
-- Shared by ShopController (tile wiring), AnimalsService (Money2x on passive
-- income) and PowerBoostService (Power2x on damage, through the Power2xPass
-- Player attribute) so each multiplier is defined once.
return {
	Money2x = {
		PassId = "Money2x",
		FrameName = "2xMoney",
		Multiplier = 2,
	},
	Power2x = {
		PassId = "Power2x",
		FrameName = "2xPower",
		Multiplier = 2,
	},
} :: { [string]: BoostPass }
