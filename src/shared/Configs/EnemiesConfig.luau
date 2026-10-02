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
--
-- It can also override any of its kind's look values in EnemyAttacksConfig.
export type Attack = {
	Kind: string,
	Damage: number,
	Windup: number,
	-- Seconds from its hit landing until this attack can start again.
	Cooldown: number,
	-- Seconds it stays still after the hit before walking again (default 0).
	Recovery: number?,
	-- When more than one attack could start, one is picked at random by
	-- weight (default 1).
	Weight: number?,
	-- Knocks the player down on a hit (KnockbackService): pushed away at Force,
	-- thrown up at Up, unable to move for Stun seconds.
	Knockback: { Force: number, Up: number, Stun: number }?,
	Range: number?,
	Animation: string?,
	Radius: number?,
	MaxDistance: number?,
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

EnemiesConfig.Items = {
	SmallZombie = {
		Name = "Small Zombie",
		Model = "SmallZombie",
		IdleAnimation = "ZombieIdle",
		WalkAnimation = "ZombieWalk",
		MaxHealth = 75,
		WalkSpeed = 12,
		StopDistance = 2.5,
		Separation = 3,
		Attacks = {
			Lunge = { Kind = "Lunge", Damage = 6, Range = 5, Windup = 0.5, Cooldown = 1.5 },
		},
	},
	Zombie = {
		Name = "Zombie",
		Model = "Zombie",
		IdleAnimation = "ZombieIdle",
		WalkAnimation = "ZombieWalk",
		MaxHealth = 100,
		WalkSpeed = 9,
		StopDistance = 3.5,
		Separation = 3,
		Attacks = {
			Punch = { Kind = "Animation", Animation = "ZombieAttack", Damage = 6, Range = 5, Windup = 0.4, Cooldown = 1.5 },
		},
	},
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
} :: { [string]: Enemy }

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
