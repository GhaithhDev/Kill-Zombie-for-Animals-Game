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
--   TriggerRange Spin: starts when a player is within TriggerRange studs of
--   Radius       its centre, chases them at FollowSpeed while it spins, and
--   FollowSpeed  hits everyone within Radius of it, each player at most once
--   RehitDelay   every RehitDelay seconds.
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
	TriggerRange: number?,
	FollowSpeed: number?,
	RehitDelay: number?,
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
	-- Playback speed of its WalkAnimation (default 1), so its legs keep up
	-- with its WalkSpeed instead of gliding.
	WalkAnimationSpeed: number?,
	-- Size of its model against the template in Assets.Enemies (default 1).
	-- Applied as each client builds it; reach and spacing (StopDistance,
	-- Separation, attack Range) are studs and don't follow it.
	Scale: number?,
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

-- Walk speeds, in studs a second. Players walk at 25
-- (StarterPlayer.CharacterWalkSpeed): area zombies are faster, so nobody
-- outruns them, and bosses a little slower, so their attacks can be run from.
-- Change these with the player's speed.
local ZOMBIE_WALK_SPEED = 28
local SMALL_ZOMBIE_WALK_SPEED = 30
local BOSS_WALK_SPEED = 22
-- The Zombie's walk cycle at normal speed suits about 9 studs a second; these
-- speed it up for the walk speeds above (a walk cycle can't play much
-- faster without looking frantic, so they fall short of the full ratio).
local ZOMBIE_WALK_ANIMATION_SPEED = 2
local SMALL_ZOMBIE_WALK_ANIMATION_SPEED = 2.2
local BOSS_WALK_ANIMATION_SPEED = 1.8
-- Area zombies are drawn this many times their template's size. Their stop
-- distance, spacing and punch reach below are scaled with it by hand.
local AREA_ZOMBIE_SCALE = 1.5

-- Every regular zombie walks and punches the same way, and every small one
-- lunges. Only health climbs from area to area: x2.5 each, a placeholder for
-- the balance pass.
local function areaZombie(name: string, model: string, maxHealth: number): Enemy
	return {
		Name = name,
		Model = model,
		IdleAnimation = "ZombieIdle",
		WalkAnimation = "ZombieWalk",
		WalkAnimationSpeed = ZOMBIE_WALK_ANIMATION_SPEED,
		MaxHealth = maxHealth,
		WalkSpeed = ZOMBIE_WALK_SPEED,
		Scale = AREA_ZOMBIE_SCALE,
		StopDistance = 3.5 * AREA_ZOMBIE_SCALE,
		Separation = 3 * AREA_ZOMBIE_SCALE,
		Attacks = {
			Punch = {
				Kind = "Animation",
				Animation = "ZombieAttack",
				Damage = 6,
				Range = 5 * AREA_ZOMBIE_SCALE,
				Windup = 0.4,
				Cooldown = 1.5,
			},
		},
	}
end

local function smallAreaZombie(name: string, model: string, maxHealth: number): Enemy
	return {
		Name = name,
		Model = model,
		IdleAnimation = "ZombieIdle",
		WalkAnimation = "ZombieWalk",
		WalkAnimationSpeed = SMALL_ZOMBIE_WALK_ANIMATION_SPEED,
		MaxHealth = maxHealth,
		WalkSpeed = SMALL_ZOMBIE_WALK_SPEED,
		Scale = AREA_ZOMBIE_SCALE,
		StopDistance = 2.5 * AREA_ZOMBIE_SCALE,
		Separation = 3 * AREA_ZOMBIE_SCALE,
		Attacks = {
			Lunge = {
				Kind = "Lunge",
				Damage = 6,
				Range = 5 * AREA_ZOMBIE_SCALE,
				Windup = 0.5,
				Cooldown = 1.5,
				-- The lunge's studs (EnemyAttacksConfig.Kinds.Lunge), grown with
				-- the body so it reads the same.
				WindupPullback = 0.8 * AREA_ZOMBIE_SCALE,
				LungeDistance = 2.2 * AREA_ZOMBIE_SCALE,
			},
		},
	}
end

EnemiesConfig.Items = {
	-- The original zombies (no wave uses them now; the cutscene uses the Zombie model).
	SmallZombie = smallAreaZombie("Small Zombie", "SmallZombie", 75),
	Zombie = areaZombie("Zombie", "Zombie", 100),
	-- Green Fields' boss before the Undead Scarecrow; no wave uses it now.
	ZombieBoss = {
		Name = "Zombie Brute",
		Model = "ZombieBoss",
		IdleAnimation = "ZombieIdle",
		WalkAnimation = "ZombieWalk",
		WalkAnimationSpeed = BOSS_WALK_ANIMATION_SPEED,
		MaxHealth = 900,
		WalkSpeed = BOSS_WALK_SPEED,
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

	-- Green Fields' boss (GDD boss 1). Three attacks, one for each range:
	-- Straw Spin up close (it spins with its arms out and chases; run out of
	-- the circle), Pitchfork Fence further out (a line of fences bursts up
	-- toward a player; step off the strip) and Straw Burst at any range (it
	-- spins and flings straw that bursts where it lands; keep moving).
	UndeadScarecrow = {
		Name = "Undead Scarecrow",
		Model = "UndeadScarecrow",
		IdleAnimation = "ZombieIdle",
		WalkAnimation = "ZombieWalk",
		WalkAnimationSpeed = BOSS_WALK_ANIMATION_SPEED,
		MaxHealth = 900,
		WalkSpeed = BOSS_WALK_SPEED,
		StopDistance = 3,
		Separation = 6,
		-- About half the width of its body and crossbar; its arms reach further.
		Radius = 5,
		KnockbackTaken = 0.15,
		Attacks = {
			StrawSpin = {
				Kind = "Spin",
				-- Per hit. A player can be hit again RehitDelay seconds after
				-- their last hit, so standing in the whole spin costs 3 hits.
				Damage = 15,
				RehitDelay = 1,
				-- 8 ticks 0.35s apart: about 2.5s of spinning.
				Ticks = 8,
				TickInterval = 0.35,
				-- Studs a second it chases while it spins: its walk speed, a
				-- little under a player's, so running out of the circle works.
				FollowSpeed = BOSS_WALK_SPEED,
				-- Studs from its centre; its hands reach about 12.
				Radius = 16,
				-- Starts when a player is this close to its centre. Keep it above
				-- the enemy's own Radius + StopDistance (5 + 3, not the attack's
				-- Radius above), or it stops walking before it can spin.
				TriggerRange = 10,
				-- The pause before it spins.
				Windup = 1.1,
				-- Its ticks (2.45s) plus the spin slowing down (SettleTime).
				Recovery = 3.1,
				Cooldown = 3.5,
				Knockback = { Force = 60, Up = 25, Stun = 0.6 },
				-- Picked twice as often as each of the others when it can start.
				Weight = 2,
			},
			PitchforkFence = {
				Kind = "FenceLine",
				-- Its pitchfork and fences: Shared.Assets.BossAttacks.UndeadScarecrow.
				AssetFolder = "UndeadScarecrow",
				-- Once per player per attack, from the fence that bursts under them.
				Damage = 20,
				-- Goes for a player between these many studs of its centre.
				MinDistance = 12,
				MaxDistance = 48,
				-- Studs from its centre to where the pitchfork's tines strike, where
				-- the line starts (matches EnemyAttacksConfig's ForkOffset).
				StabReach = 8.6,
				-- Studs between fences along the line (a fence is about 7 long, so
				-- they overlap a little) and the line's width.
				SegmentSpacing = 6.5,
				HitWidth = 5,
				-- Raising and slamming the pitchfork; the first fence bursts up as it
				-- strikes.
				Windup = 1.2,
				-- One fence per tick, TickInterval seconds apart: enough for
				-- MaxDistance (48 / 6.5, rounded up). A nearer target needs fewer.
				Ticks = 8,
				TickInterval = 0.12,
				-- Its ticks (0.84s) plus putting the pitchfork away (SettleTime).
				Recovery = 1.4,
				Cooldown = 6,
				Knockback = { Force = 30, Up = 45, Stun = 0.6 },
			},
			StrawBurst = {
				Kind = "StrawBurst",
				-- Its straw: Shared.Assets.BossAttacks.UndeadScarecrow.
				AssetFolder = "UndeadScarecrow",
				-- Per clump, to everyone within Radius studs of where it lands.
				Damage = 12,
				Radius = 6,
				-- Starts with a player within this many studs of its centre.
				MaxDistance = 60,
				-- Seconds until the first clump lands; it starts throwing FlightTime
				-- (EnemyAttacksConfig) before that.
				Windup = 1.6,
				-- One clump per tick, TickInterval seconds apart.
				Ticks = 7,
				TickInterval = 0.25,
				-- Every AimEvery-th clump goes at a player (taking turns), within
				-- AimJitter studs of where they are as it's thrown; the rest land
				-- between ScatterMin and ScatterMax studs around it.
				AimEvery = 2,
				AimJitter = 3,
				ScatterMin = 10,
				ScatterMax = 35,
				-- Its ticks (1.5s) plus the spin slowing down (SettleTime).
				Recovery = 2.2,
				Cooldown = 7,
				Knockback = { Force = 30, Up = 20, Stun = 0.3 },
			},
		},
	},

	-- Wet Lands' boss: an undead swamp gator. Three attacks, one for each range:
	-- Gator Lunge in the middle (a strip shoots at a player and it charges down
	-- it; step off the line), Mud Bomb far out (mud at each player, leaving
	-- puddles that slow; don't stand in the mud) and Swamp Quake up close (a
	-- ring shockwave rolls out from a slam; jump it). Its animations are built
	-- by tools/SwampjawAnimations.luau (AnimationsConfig "Swampjaw...").
	Swampjaw = {
		Name = "Swampjaw",
		Model = "Swampjaw",
		IdleAnimation = "SwampjawIdle",
		WalkAnimation = "SwampjawWalk",
		-- Its walk cycle covers about 8.7 studs a second at normal speed.
		WalkAnimationSpeed = 2.5,
		MaxHealth = 2500,
		WalkSpeed = BOSS_WALK_SPEED,
		StopDistance = 3,
		Separation = 8,
		-- About half its width.
		Radius = 8,
		KnockbackTaken = 0.1,
		Attacks = {
			GatorLunge = {
				Kind = "Charge",
				-- Its crouch (through Windup), its charge (looped through the dash)
				-- and its snap at the end.
				WindupAnimation = "SwampjawLungeWindup",
				ChargeAnimation = "SwampjawLungeCharge",
				SnapAnimation = "SwampjawLungeSnap",
				-- Once per player it runs through.
				Damage = 25,
				-- Goes for a player between these many studs of its centre, and
				-- charges Overshoot studs past them.
				MinDistance = 14,
				MaxDistance = 45,
				Overshoot = 8,
				-- Studs across the strip that's dangerous (its body is about 16 wide).
				HitWidth = 9,
				-- The crouch before it charges, then the charge itself.
				Windup = 1,
				DashTime = 0.45,
				-- Only time the attack (its hit is a hazard through DashTime).
				Ticks = 8,
				TickInterval = 0.1,
				-- DashTime plus straightening up (SettleTime).
				Recovery = 1,
				Cooldown = 5,
				Knockback = { Force = 70, Up = 30, Stun = 0.7 },
			},
			MudBomb = {
				Kind = "MudBomb",
				-- Scoop, heave and throw; the mud leaves its hands at LaunchTime.
				ThrowAnimation = "SwampjawMudThrow",
				-- Its mud ball and puddle: Shared.Assets.BossAttacks.Swampjaw.
				AssetFolder = "Swampjaw",
				-- Per splash, to everyone within Radius studs of where it lands.
				Damage = 18,
				Radius = 6,
				-- Throws at up to MaxTargets players between these many studs of its
				-- centre, within AimJitter studs of where each stood as it started.
				MinDistance = 18,
				MaxDistance = 70,
				MaxTargets = 4,
				AimJitter = 2,
				-- Heaving the mud up and the flight; it lands at Windup.
				Windup = 1.5,
				-- Each splash leaves a puddle PuddleRadius studs across from its middle
				-- for PuddleTime seconds; standing in it walks at SlowMultiplier speed.
				PuddleRadius = 6,
				PuddleTime = 6,
				SlowMultiplier = 0.5,
				Recovery = 0.6,
				Cooldown = 6,
			},
			SwampQuake = {
				Kind = "Quake",
				-- Rearing up and the slam; the fists land at Windup.
				SlamAnimation = "SwampjawQuake",
				-- Its debris: Shared.Assets.BossAttacks.Swampjaw.
				AssetFolder = "Swampjaw",
				-- Once per player the ring passes while they're on the ground.
				Damage = 22,
				-- Starts with a player within this many studs of its centre (above
				-- its Radius + StopDistance, 11, or it would stop walking short).
				TriggerRange = 22,
				-- The ring rolls out from StartRadius to MaxRadius at RingSpeed studs
				-- a second, RingWidth studs deep.
				StartRadius = 6,
				MaxRadius = 45,
				RingSpeed = 28,
				RingWidth = 4,
				-- Rearing up and the slam.
				Windup = 1.2,
				-- Only time the attack: it stands still about its roll
				-- ((45 - 6) / 28 = 1.4s) after the slam. Jumping it is judged by
				-- CombatConfig.HAZARDS.
				Ticks = 15,
				TickInterval = 0.1,
				Recovery = 1,
				Cooldown = 6,
				Knockback = { Force = 40, Up = 50, Stun = 0.6 },
			},
		},
	},
	-- Wet Lands' boss before the Swampjaw (GDD boss 2); no wave uses it now.
	-- Spits at players who keep away, breathes on those who come close, and
	-- belly flops on everyone in between.
	BogBloater = {
		Name = "Bog Bloater",
		Model = "BogBloater",
		IdleAnimation = "ZombieIdle",
		WalkAnimation = "ZombieWalk",
		WalkAnimationSpeed = BOSS_WALK_ANIMATION_SPEED,
		MaxHealth = 2500,
		WalkSpeed = BOSS_WALK_SPEED,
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
