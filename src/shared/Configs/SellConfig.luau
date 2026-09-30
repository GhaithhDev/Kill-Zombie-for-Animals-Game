local SellConfig = {}

-- A pet sells for this many seconds of its own passive income.
SellConfig.PET_SECONDS_OF_INCOME = 60

-- An egg sells for this fraction of what the pet inside it would - selling an
-- egg skips the grow wait, so it shouldn't pay the same.
SellConfig.EGG_FRACTION_OF_PET = 0.5

-- Server-side proximity slack, deliberately looser than the client's own 8-stud
-- open range - it exists to reject a remote fired from across the map.
SellConfig.MAX_SELL_DISTANCE = 30

return SellConfig
