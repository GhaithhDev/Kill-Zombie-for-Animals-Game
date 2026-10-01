--[[
	EnemyAttacksConfig

	How each kind of enemy attack (Shared.Combat.EnemyAttacks) looks. The
	numbers that decide a fight (Damage, Range, Windup, Cooldown, Radius...)
	are on each enemy's attack in EnemiesConfig; these are the defaults for
	the rest, and an enemy's attack overrides any of them by setting the same
	field. Read them through EnemyAttacksConfig.Get.
]]

local EnemyAttacksConfig = {}

EnemyAttacksConfig.Kinds = {
	-- Plays its Animation; nothing else to tune.
	Animation = {},

	-- Through the wind-up it pulls WindupPullback studs back and tips
	-- WindupLean degrees back; as the hit lands it lunges LungeDistance studs
	-- forward, tipping LungeLean degrees, and is back in place LungeTime later.
	Lunge = {
		WindupPullback = 0.8,
		WindupLean = 12,
		LungeDistance = 2.2,
		LungeLean = 25,
		LungeTime = 0.25,
	},

	-- It crouches CrouchDepth studs for CrouchTime (part of its Windup), leaps
	-- JumpHeight studs high and lands when the Windup ends, squashing down
	-- again for LandTime.
	JumpSmash = {
		CrouchTime = 0.35,
		CrouchDepth = 0.8,
		JumpHeight = 14,
		LandTime = 0.3,
		-- A player counts as hit only this many studs inside the circle's edge:
		-- the server sees players a moment late, so one who visibly made it out
		-- shouldn't be hit.
		EdgeGrace = 1,
		-- The circle on the ground where it will land. The inner disc grows to
		-- fill it as the landing gets close.
		TelegraphColor = Color3.fromRGB(255, 50, 40),
		TelegraphTransparency = 0.75,
		TelegraphFillTransparency = 0.5,
		-- On landing, for party members within ImpactRange of it; the shake
		-- fades to nothing at ImpactRange. Sound is under SoundService.SFX.
		LandSound = "GroundSmash",
		LandShake = 0.8,
		ImpactRange = 45,
		DustColor = Color3.fromRGB(150, 130, 110),
		DustParticles = 40,
	},
}

-- The red glow an attack can show through its wind-up, building to
-- FillTransparency at the hit, then fading over FadeTime
-- (EnemyAttacks/Common/WindupGlow; Animation and Lunge use it).
EnemyAttacksConfig.WindupGlow = {
	Color = Color3.fromRGB(255, 40, 40),
	FillTransparency = 0.35,
	FadeTime = 0.25,
}

-- An attack's own value for `field`, or its kind's default.
function EnemyAttacksConfig.Get(attack, field: string): any
	local value = attack[field]
	if value ~= nil then
		return value
	end
	local defaults = EnemyAttacksConfig.Kinds[attack.Kind]
	return defaults and defaults[field]
end

return EnemyAttacksConfig
