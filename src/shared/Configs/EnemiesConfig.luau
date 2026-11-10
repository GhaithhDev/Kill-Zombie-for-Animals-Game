local AnimationsConfig = require(script.Parent.Animations.AnimationsConfig)

local EnemiesConfig = {}

-- One of an enemy's attacks on players (EncounterService). Kind names its
-- module under Shared.Combat.EnemyAttacks, which decides what it goes for,
-- what it hits and how it looks. When it starts, the enemy stops; the hit
-- lands Windup seconds later.
--
-- Fields only some kinds read:
--   Range        Animation, Lunge: goes for a player standing within this many
--                studs of its edge, and the hit lands only if they're still
--                that close, so stepping away or knocking it back dodges it.
--   Animation    Animation: the AnimationsConfig key it plays. Its Windup is
--                the seconds from the animation starting to its impact.
--   Radius       JumpSmash: leaps at a player up to MaxDistance studs away and
--   MaxDistance  hits everyone within Radius of where it lands.
--                Lob: throws at a player between MinDistance (default 0) and
--   MinDistance  MaxDistance studs away and hits everyone within Radius of
--                where it lands.
--   Range        Cone: hits everyone within Range of its edge and Angle
--   Angle        degrees wide around the direction of the nearest player.
--
-- It can also override any of its kind's look values in EnemyAttacksConfig.
export type Attack = {
	Kind: string,
	-- Per hit; with Ticks, per tick.
	Damage: number,
	-- Seconds from the attack starting to its (first) hit.
	Windup: number,
	-- Hits this many times (default 1), TickInterval seconds apart, from
	-- Windup on: an attack that hurts over time, like a breath. Each tick hits
	-- whoever its kind finds then, so walking in late still hurts. Knockback
	-- only lands on a player's first tick.
	Ticks: number?,
	TickInterval: number?,
	-- Seconds from its hit landing until this attack can start again.
	Cooldown: number,
	-- Seconds it stays still after the hit before walking again (default 0).
	Recovery: number?,
	-- When more than one attack could start, one is picked at random by
	-- weight (default 1). 0 turns the attack off, e.g. to test the others.
	Weight: number?,
	-- Knocks the player down on a hit (KnockbackService): pushed away at Force,
	-- thrown up at Up, unable to move for Stun seconds.
	Knockback: { Force: number, Up: number, Stun: number }?,
	Range: number?,
	Animation: string?,
	Radius: number?,
	MaxDistance: number?,
	MinDistance: number?,
	Angle: number?,
	-- Overrides of its kind's look values (EnemyAttacksConfig.Kinds).
	[string]: any,
}

export type Enemy = {
	-- Shown on the HUD for bosses.
	Name: string,
	-- Model name under ReplicatedStorage.Shared.Assets.Enemies. The model needs
	-- an anchored PrimaryPart with the rest of the body welded or (for a rig)
	-- jointed to it, and an Animator under an AnimationController to animate.
	Model: string,
	-- AnimationsConfig keys, played while it stands still and while it walks.
	IdleAnimation: string?,
	WalkAnimation: string?,
	-- Health with one party member in the area; more members raise it (see
	-- EncounterConfig.PARTY_HEALTH_PER_EXTRA_MEMBER).
	MaxHealth: number,
	WalkSpeed: number,
	-- Stops walking once this close to the player it's chasing.
	StopDistance: number,
	-- Pushes away from other enemies closer than this, so a group spreads out.
	Separation: number,
	-- Studs from its centre to its edge. Auto-targeting and the server's range
	-- check measure to the edge, so big enemies can be hit from further away.
	Radius: number?,
	-- Multiplies the knockback it takes from hits (0 = can't be pushed).
	KnockbackTaken: number?,
	-- By name. Without any it never hurts anyone.
	Attacks: { [string]: Attack }?,
}

-- Every regular zombie walks and punches the same way, and every small one
-- lunges. Only health climbs from area to area: x2.5 each, a placeholder for
-- the balance pass.
local function areaZombie(name: string, model: string, maxHealth: number): Enemy
	return {
		Name = name,
		Model = model,
		IdleAnimation = "ZombieIdle",
		WalkAnimation = "ZombieWalk",
		MaxHealth = maxHealth,
		WalkSpeed = 9,
		StopDistance = 3.5,
		Separation = 3,
		Attacks = {
			Punch = { Kind = "Animation", Animation = "ZombieAttack", Damage = 6, Range = 5, Windup = 0.4, Cooldown = 1.5 },
		},
	}
end

local function smallAreaZombie(name: string, model: string, maxHealth: number): Enemy
	return {
		Name = name,
		Model = model,
		IdleAnimation = "ZombieIdle",
		WalkAnimation = "ZombieWalk",
		MaxHealth = maxHealth,
		WalkSpeed = 12,
		StopDistance = 2.5,
		Separation = 3,
		Attacks = {
			Lunge = { Kind = "Lunge", Damage = 6, Range = 5, Windup = 0.5, Cooldown = 1.5 },
		},
	}
end

EnemiesConfig.Items = {
	-- The original zombies (no wave uses them now; the cutscene uses the Zombie model).
	SmallZombie = smallAreaZombie("Small Zombie", "SmallZombie", 75),
	Zombie = areaZombie("Zombie", "Zombie", 100),
	ZombieBoss = {
		Name = "Zombie Brute",
		Model = "ZombieBoss",
		IdleAnimation = "ZombieIdle",
		WalkAnimation = "ZombieWalk",
		MaxHealth = 900,
		WalkSpeed = 7,
		StopDistance = 3,
		Separation = 6,
		-- Half the model's 14-stud width.
		Radius = 7,
		KnockbackTaken = 0.15,
		Attacks = {
			Lunge = {
				Kind = "Lunge",
				Damage = 20,
				Range = 5,
				Windup = 0.9,
				Cooldown = 2,
				Knockback = { Force = 60, Up = 20, Stun = 0.5 },
			},
			Smash = {
				Kind = "JumpSmash",
				Damage = 30,
				Radius = 12,
				MaxDistance = 30,
				Windup = 1.4,
				Cooldown = 8,
				Recovery = 0.8,
				Knockback = { Force = 80, Up = 30, Stun = 0.8 },
			},
		},
	},

	-- Wet Lands' boss (GDD boss 2): spits at players who keep away, breathes
	-- on those who come close, and belly flops on everyone in between.
	BogBloater = {
		Name = "Bog Bloater",
		Model = "BogBloater",
		IdleAnimation = "ZombieIdle",
		WalkAnimation = "ZombieWalk",
		MaxHealth = 2500,
		WalkSpeed = 6,
		StopDistance = 3,
		Separation = 7,
		-- About half the model's width.
		Radius = 8,
		KnockbackTaken = 0.1,
		Attacks = {
			AcidSpit = {
				Kind = "Lob",
				Damage = 18,
				Radius = 7,
				MinDistance = 10,
				MaxDistance = 60,
				Windup = 1.3,
				Cooldown = 3.5,
				Recovery = 0.3,
				Weight = 2,
			},
			BileBreath = {
				Kind = "Cone",
				-- Per tick: 25 for standing in it the whole breath.
				Damage = 5,
				Ticks = 5,
				TickInterval = 0.15,
				Range = 16,
				Angle = 70,
				Windup = 0.9,
				-- A little past its last tick, so it straightens up before it walks.
				Recovery = 0.8,
				Cooldown = 5,
				Weight = 0,
			},
			BellyFlop = {
				Kind = "JumpSmash",
				Damage = 35,
				Radius = 15,
				MaxDistance = 35,
				Windup = 1.8,
				Cooldown = 9,
				Recovery = 1,
				Knockback = { Force = 80, Up = 30, Stun = 0.8 },
				-- Slower and heavier than the Zombie Brute's.
				CrouchTime = 0.6,
				CrouchDepth = 1.2,
				JumpHeight = 18,
				LandShake = 1,
				TelegraphColor = Color3.fromRGB(110, 230, 50),
				DustColor = Color3.fromRGB(90, 140, 60),
				Weight = 0,
			},
		},
	},

	-- Area zombies, in area order. Their models are 0.85 scale (bodies about 5
	-- studs, the Zombie's height); the small ones 0.8 of that, like the Small Zombie.
	FieldZombie = areaZombie("Field Zombie", "FieldZombie", 100), -- Green Fields
	SmallFieldZombie = smallAreaZombie("Small Field Zombie", "SmallFieldZombie", 75),
	MarshZombie = areaZombie("Marsh Zombie", "MarshZombie", 250), -- Wet Lands
	SmallMarshZombie = smallAreaZombie("Small Marsh Zombie", "SmallMarshZombie", 190),
	Mummy = areaZombie("Mummy", "Mummy", 600), -- Sand Lands
	FeralVineZombie = areaZombie("Feral Vine Zombie", "FeralVineZombie", 1_500), -- Wild Woods
	FrozenWalker = areaZombie("Frozen Walker", "FrozenWalker", 4_000), -- Frozen Lands
	MagmaGhoul = areaZombie("Magma Ghoul", "MagmaGhoul", 10_000), -- Lava Lands
	DrownedSailor = areaZombie("Drowned Sailor", "DrownedSailor", 25_000), -- Ocean Depths
	Skeleton = areaZombie("Skeleton", "Skeleton", 60_000), -- Ancient Lands
	CosmicZombie = areaZombie("Cosmic Zombie", "CosmicZombie", 150_000), -- Cosmic Lands
	BlossomZombie = areaZombie("Blossom Zombie", "BlossomZombie", 375_000), -- Cherry Blossom
	MushroomZombie = areaZombie("Mushroom Zombie", "MushroomZombie", 950_000), -- Enchanted Mushroom Forest
	StormZombie = areaZombie("Storm Zombie", "StormZombie", 2_400_000), -- Stormpeak Highlands
} :: { [string]: Enemy }

-- Seconds from an attack's first hit to its last (0 for a single hit).
function EnemiesConfig.HitWindow(attack: Attack): number
	return ((attack.Ticks or 1) - 1) * (attack.TickInterval or 0)
end

-- A misspelt animation would leave an enemy frozen in place without a word,
-- so it stops the game from loading instead. Attacks are checked by their
-- kinds (Shared.Combat.EnemyAttacks).
for id, enemy in EnemiesConfig.Items do
	for _, field in { "IdleAnimation", "WalkAnimation" } do
		local name = enemy[field]
		if name ~= nil and AnimationsConfig[name] == nil then
			error(`EnemiesConfig.{id}.{field}: "{name}" isn't an AnimationsConfig entry`)
		end
	end
end

return EnemiesConfig
