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

	-- Through the wind-up it leans WindupLean degrees back, throws at
	-- LaunchTime seconds (snapping ThrowLean degrees forward and back to
	-- standing over ThrowTime), and the projectile flies on an arc ArcHeight
	-- studs high to land when the Windup ends.
	Lob = {
		LaunchTime = 0.6,
		WindupLean = 14,
		ThrowLean = 18,
		ThrowTime = 0.35,
		ArcHeight = 12,
		ProjectileColor = Color3.fromRGB(120, 220, 60),
		ProjectileSize = 2.2,
		-- Sound names are under SoundService.SFX ("Folder/Name" works).
		ThrowSound = "Slide",
		-- The circle where it lands, as in JumpSmash.
		EdgeGrace = 1,
		TelegraphColor = Color3.fromRGB(110, 230, 50),
		TelegraphTransparency = 0.75,
		TelegraphFillTransparency = 0.5,
		-- On landing, for party members within ImpactRange of it; the shake
		-- fades to nothing at ImpactRange.
		LandSound = "Keyboard/Slime",
		LandShake = 0.3,
		ImpactRange = 45,
		DustColor = Color3.fromRGB(120, 220, 60),
		DustParticles = 30,
	},

	-- Through the wind-up it rears RearLean degrees back; HitDelay seconds
	-- before the first hit it lurches LurchLean degrees forward over
	-- LurchTime and sprays until its last tick (the attack's Ticks and
	-- TickInterval), then straightens up over SettleTime. The first hit is
	-- still at the attack's Windup.
	Cone = {
		RearLean = 15,
		LurchLean = 20,
		LurchTime = 0.12,
		-- Seconds from the spray starting to the first damage, so the
		-- particles are on their way when it lands. Under the attack's Windup.
		HitDelay = 0.3,
		SettleTime = 0.3,
		-- A player counts as hit only this many studs inside the cone's far
		-- edge and this many degrees inside its sides: the server sees players
		-- a moment late.
		EdgeGrace = 1,
		AngleGrace = 4,
		TelegraphColor = Color3.fromRGB(255, 50, 40),
		TelegraphTransparency = 0.75,
		TelegraphFillTransparency = 0.5,
		-- The spray: particles that cross the cone in BreathLifetime seconds.
		BreathColor = Color3.fromRGB(140, 200, 60),
		BreathTexture = "rbxasset://textures/particles/smoke_main.dds",
		BreathSize = 4,
		BreathLifetime = 0.5,
		BreathRate = 120,
		-- For party members within ImpactRange of its mouth; the shake fades
		-- to nothing at ImpactRange.
		BreathSound = "Slide",
		BreathShake = 0.25,
		ImpactRange = 45,
	},
}

-- The red glow an attack can show through its wind-up, building to
-- FillTransparency at the hit, then fading over FadeTime
-- (EnemyAttacks/Common/WindupGlow; Animation, Lunge, Lob and Cone use it).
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
