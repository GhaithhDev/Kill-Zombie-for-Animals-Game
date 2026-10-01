local SellConfig = {}

-- A pet sells for this many seconds of its own passive income (size included).
SellConfig.PET_SECONDS_OF_INCOME = 60

-- Server-side proximity slack, deliberately looser than the client's own 8-stud
-- open range - it exists to reject a remote fired from across the map.
SellConfig.MAX_SELL_DISTANCE = 30

return SellConfig
