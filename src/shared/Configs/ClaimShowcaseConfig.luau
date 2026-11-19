-- The row of cards that pops up over the hotbar for every Cash payout or
-- animal the player gets (ClaimShowcase, ClaimShowcaseController).
local ClaimShowcaseConfig = {}

-- What a showcase card can be. Each one names its card template under
-- Shared.Assets.ClaimShowcase.
ClaimShowcaseConfig.Kinds = {
	Cash = "Cash",
	Animal = "Animal",
}

-- Seconds a card stays up between popping in and popping out.
ClaimShowcaseConfig.DISPLAY_TIME = 3

-- More cards than this at once and the oldest pops out early to make room.
ClaimShowcaseConfig.MAX_VISIBLE = 6

-- Cards grow in from nothing to their template size, and shrink back out.
ClaimShowcaseConfig.POP_IN_TWEEN = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
ClaimShowcaseConfig.POP_OUT_TWEEN = TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.In)

return ClaimShowcaseConfig
