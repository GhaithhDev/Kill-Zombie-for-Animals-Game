--[[
	DamageNumberConfig

	How the damage numbers over a hit enemy look and where they sit
	(JuiceDirector.DamageNumber, Juice/NumberPlacement). Crit numbers keep
	their own look in CritConfig.NUMBER but are placed by PLACEMENT too.
]]

local DamageNumberConfig = {}

-- Seconds a number keeps adding further hits on the same enemy before it fades.
DamageNumberConfig.MERGE_WINDOW = 0.6
-- Seconds it takes to float up and fade.
DamageNumberConfig.FADE_TIME = 0.45
-- Studs it floats up while fading.
DamageNumberConfig.FADE_RISE = 2
-- Text colour of an ordinary hit, and of the hit that killed.
DamageNumberConfig.NORMAL_COLOR = Color3.fromRGB(255, 255, 255)
DamageNumberConfig.KILL_COLOR = Color3.fromRGB(255, 205, 60)
-- UIScale it pops from on each hit (it settles to 1), and on a kill.
DamageNumberConfig.POP_SCALE = 1.5
DamageNumberConfig.KILL_POP_SCALE = 1.9
-- Seconds of the pop (Back Out).
DamageNumberConfig.POP_TIME = 0.18
-- The label's size on screen in pixels, its outline thickness, and the
-- distance in studs past which it isn't drawn.
DamageNumberConfig.SIZE = UDim2.fromOffset(140, 50)
DamageNumberConfig.STROKE_THICKNESS = 2.5
DamageNumberConfig.MAX_DISTANCE = 150

-- Numbers sit round the enemy's outline as the camera sees it, not on top of
-- it, so a big boss doesn't hide them behind its own body. Each new number on
-- the same enemy steps further round, so a run of hits spreads out.
DamageNumberConfig.PLACEMENT = {
	-- Studs between the enemy's bounding box and the number.
	MARGIN = 1.5,
	-- Degrees round the enemy the numbers may sit in: 0 is the camera's right,
	-- 90 straight above, 180 the left. -25..205 keeps them off the ground.
	MIN_ANGLE = -25,
	MAX_ANGLE = 205,
	-- Degrees each new number steps on from the last one on the same enemy.
	STEP_ANGLE = 137.5,
	-- Degrees of random wobble on each number's angle, so the pattern isn't fixed.
	JITTER_ANGLE = 12,
	-- Share of the box's half height the ring reaches up and down (1 = its top
	-- and bottom edges); below 1 squashes the ring so the numbers hug the sides.
	VERTICAL_SHARE = 0.85,
	-- Studs above the hit point a number sits when there's no model to place it round.
	FALLBACK_LIFT = 1.5,
}

return DamageNumberConfig
