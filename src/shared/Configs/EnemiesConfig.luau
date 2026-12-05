local AnimationsConfig = require(script.Parent.Animations.AnimationsConfig)
local EnemyAttacksConfig = require(script.Parent.EnemyAttacksConfig)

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
	-- weight (default 1). 0 turns the attack off, e.g. to test the others;
	-- a phase's attack (Phases) has 0, as only its phase starts it.
	Weight: number?,
	-- Can't be hurt from the attack's start until it ends (Recovery
	-- included): a phase's cutscene, when it can't fight back either.
	Invulnerable: boolean?,
	-- Only picked once this many of the enemy's Phases have started
	-- (FromPhase = 1: from its phase 2 on), or only before (UntilPhase): a
	-- harder version of an attack replacing the first.
	FromPhase: number?,
	UntilPhase: number?,
	-- A regular enemy's everyday attack (the punch): it never waits for one
	-- of the fight's special-attack turns (EncounterConfig.
	-- SPECIAL_ATTACK_LIMIT). A boss ignores the limit either way.
	Basic: boolean?,
	-- Knocks the player down on a hit (KnockbackService): pushed away at Force,
	-- thrown up at Up, unable to move for Stun seconds. With Pull (hazard
	-- kinds only), pulled toward the hazard's KnockFrom at Force instead,
	-- stopping StopShort studs before it, then held Stun seconds (Up unused).
	Knockback: { Force: number, Up: number, Stun: number, Pull: boolean?, StopShort: number? }?,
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
	-- Seconds it walks and chases between one attack ending and the next
	-- starting (default 0: straight into the next one that's ready). A phase's
	-- CooldownScale shortens it too, so a boss with a gap visibly speeds up.
	AttackGap: number?,
	-- In order: when its health first drops below each one's HealthBelow
	-- share, it calls off what it's doing and starts that one's Attack.
	Phases: { Phase }?,
	-- One of its Attacks (Weight 0, a kind made for it: DeathBurst) that goes
	-- off where it dies: a blast, a puddle. It plays out after the enemy is
	-- gone, so killing it up close has a price. Not on a Revenge's wipe.
	DeathAttack: string?,
}

export type Phase = {
	-- A share of its max health (0 to 1), each lower than the one before.
	HealthBelow: number,
	-- One of its Attacks, with Weight 0 so only the phase starts it.
	Attack: string,
	-- From then on, every attack's Cooldown and the enemy's AttackGap are
	-- multiplied by this (below 1: it attacks more often). Default: unchanged.
	CooldownScale: number?,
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

-- The special attacks regular zombies mix in (each biome's zombie takes a
-- few, in EnemiesConfig.Items). Numbers are first guesses for the balance
-- pass; damage is flat, like the punch. Their look is in
-- EnemyAttacksConfig.Kinds.
local Specials = {}

-- Crouches, leaps at a player 12 to 35 studs away and lands on them; a red
-- circle shows where (JumpSmash).
function Specials.Pounce(): Attack
	return {
		Kind = "JumpSmash",
		Damage = 10,
		Radius = 6,
		MinDistance = 12,
		MaxDistance = 35,
		-- A longer crouch than the boss's: the charge-up before the jump.
		CrouchTime = 0.55,
		CrouchDepth = 1,
		JumpHeight = 12,
		Windup = 1.2,
		Recovery = 0.4,
		Cooldown = 7,
		-- Timed to CrouchTime, Windup and LandTime (tools/ZombieAnimations).
		JumpAnimation = "ZombiePounce",
		Knockback = { Force = 40, Up = 30, Stun = 0.5 },
	}
end

-- A red line shoots toward a player 8 to 30 studs away and it lunges down
-- it, throwing whoever it passes sideways (Charge, one dash).
function Specials.LineLunge(): Attack
	return {
		Kind = "Charge",
		Damage = 12,
		MinDistance = 8,
		MaxDistance = 30,
		Overshoot = 6,
		HitWidth = 5,
		Windup = 0.8,
		DashTime = 0.35,
		-- Only time the attack (its hit is a hazard through the dash).
		Ticks = 4,
		TickInterval = 0.1,
		-- DashTime plus straightening up (SettleTime).
		Recovery = 0.85,
		Cooldown = 6,
		Knockback = { Force = 50, Up = 25, Stun = 0.5 },
		CrouchDepth = 0.6 * AREA_ZOMBIE_SCALE,
		-- Timed to Windup, the dash and SettleTime (tools/ZombieAnimations).
		WindupAnimation = "ZombieLungeWindup",
		ChargeAnimation = "ZombieLungeCharge",
		SnapAnimation = "ZombieLungeSnap",
	}
end

-- Grabs the nearest player within reach and holds them, squeezing, until
-- they mash free (Grab).
function Specials.Grab(): Attack
	return {
		Kind = "Grab",
		Damage = 5,
		-- Studs past its edge it reaches, and how wide.
		Range = 9,
		HitWidth = 4,
		Windup = 0.7,
		-- Held at most HoldTime after Windup, squeezed for HoldDamage every
		-- HoldInterval; Presses presses break free.
		HoldTime = 3.5,
		HoldDamage = 4,
		HoldInterval = 0.6,
		Presses = 8,
		StumbleTime = 0.8,
		MissRecovery = 0.8,
		-- HoldTime plus StumbleTime.
		Recovery = 4.3,
		Cooldown = 10,
		-- Pulled into its arms, StopShort studs from its middle.
		Knockback = { Force = 60, Up = 0, Stun = 0, Pull = true, StopShort = 4 },
		-- Timed to Windup, LungeTime and StumbleTime (tools/ZombieAnimations).
		ReachAnimation = "ZombieGrabReach",
		HoldAnimation = "ZombieGrabHold",
		ReleaseAnimation = "ZombieGrabRelease",
	}
end

-- Howls: it and the zombies round it run faster for a while (Howl).
function Specials.Howl(): Attack
	return {
		Kind = "Howl",
		Damage = 0,
		TriggerRange = 40,
		Radius = 30,
		MinAllies = 2,
		SpeedMultiplier = 1.35,
		BoostTime = 6,
		Windup = 0.9,
		Recovery = 0.5,
		Cooldown = 14,
		-- Timed to Windup and SettleTime (tools/ZombieAnimations).
		HowlAnimation = "ZombieHowl",
	}
end

-- Dives underground, tunnels under a player 12 to 45 studs away and bursts
-- up (Burrow).
function Specials.Burrow(): Attack
	return {
		Kind = "Burrow",
		Damage = 14,
		MinDistance = 12,
		MaxDistance = 45,
		Radius = 6,
		Windup = 2.4,
		SinkTime = 0.45,
		LockTime = 0.7,
		TunnelSpeed = 30,
		EmergeTime = 0.6,
		Recovery = 0.6,
		Invulnerable = true,
		Cooldown = 10,
		Knockback = { Force = 35, Up = 55, Stun = 0.6 },
		-- Timed to SinkTime and EmergeTime (tools/ZombieAnimations).
		DiveAnimation = "ZombieBurrowDive",
		EmergeAnimation = "ZombieBurrowEmerge",
	}
end

-- What a biome's zombie leaves where it dies (its DeathAttack, a
-- DeathBurst): `fields` add to the defaults here. Bursts get a short fuse
-- (Windup) with a circle; puddles go down at once.
local function deathBurst(fields): Attack
	local attack = { Kind = "DeathBurst", Weight = 0, Damage = 0, Cooldown = 0, Radius = 0, Windup = 0.1 }
	for field, value in fields do
		attack[field] = value
	end
	return attack :: any
end

local DeathBursts = {
	-- Wet Lands: a mud puddle that slows, gurgling (EnemyAttacksConfig.PUDDLE_BUBBLES).
	Mud = deathBurst({ AssetFolder = "Swampjaw", PuddleRadius = 5, PuddleTime = 5, SlowMultiplier = 0.5, PuddleBubbles = true }),
	-- Frozen Lands: an icy pop, leaving ice that slows.
	Ice = deathBurst({
		Radius = 5,
		Damage = 6,
		Windup = 0.6,
		Fireball = false,
		DustColor = Color3.fromRGB(190, 235, 255),
		LandSound = "GroundSmash",
		AssetFolder = "Swampjaw",
		PuddleColor = Color3.fromRGB(170, 225, 255),
		PuddleRadius = 5,
		PuddleTime = 4,
		SlowMultiplier = 0.5,
	}),
	-- Lava Lands: a pool of lava that burns.
	Lava = deathBurst({
		AssetFolder = "Swampjaw",
		PuddleColor = Color3.fromRGB(255, 110, 30),
		PuddleRadius = 5,
		PuddleTime = 4,
		SlowMultiplier = 1,
		PuddleDamage = 5,
		PuddleRehit = 0.5,
	}),
	-- Cosmic Lands: a void pop.
	Void = deathBurst({
		Radius = 6,
		Damage = 8,
		Windup = 0.6,
		BurstColor = Color3.fromRGB(150, 90, 255),
		DustColor = Color3.fromRGB(170, 120, 255),
		Knockback = { Force = 40, Up = 30, Stun = 0.4 },
	}),
	-- Enchanted Mushroom Forest: a spore cloud that hurts.
	Spores = deathBurst({
		AssetFolder = "Moldmaw",
		PuddleAsset = "SporeCloud",
		PuddleRadius = 5,
		PuddleTime = 4,
		SlowMultiplier = 1,
		PuddleDamage = 4,
		PuddleRehit = 0.6,
	}),
	-- Stormpeak Highlands: a static burst.
	Static = deathBurst({
		Radius = 6,
		Damage = 8,
		Windup = 0.5,
		BurstColor = Color3.fromRGB(120, 200, 255),
		DustColor = Color3.fromRGB(150, 220, 255),
		Knockback = { Force = 40, Up = 30, Stun = 0.4 },
	}),
}

-- What a zombie adds to its everyday attack: special attacks (Specials) and
-- a DeathAttack (DeathBursts).
type Extra = { Attacks: { [string]: Attack }?, Death: Attack? }

local function addExtra(zombie: Enemy, extra: Extra?): Enemy
	if not extra then
		return zombie
	end
	local attacks = zombie.Attacks :: { [string]: Attack }
	for name, attack in extra.Attacks or {} do
		attacks[name] = attack
	end
	if extra.Death then
		attacks.Death = extra.Death
		zombie.DeathAttack = "Death"
	end
	return zombie
end

-- Every regular zombie walks and punches the same way, and every small one
-- lunges (both Basic: they never wait for a special-attack turn). Health
-- climbs from area to area: x2.5 each, a placeholder for the balance pass.
local function areaZombie(name: string, model: string, maxHealth: number, extra: Extra?): Enemy
	return addExtra({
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
				Basic = true,
			},
		},
	}, extra)
end

local function smallAreaZombie(name: string, model: string, maxHealth: number, extra: Extra?): Enemy
	return addExtra({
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
				Basic = true,
				-- The lunge's studs (EnemyAttacksConfig.Kinds.Lunge), grown with
				-- the body so it reads the same.
				WindupPullback = 0.8 * AREA_ZOMBIE_SCALE,
				LungeDistance = 2.2 * AREA_ZOMBIE_SCALE,
			},
		},
	}, extra)
end

-- Each biome's exploder: its zombie's model with a glowing belly
-- (Assets.Enemies.<model>, built in Studio), a little slower and weaker.
-- Near a player it plants itself and swells up (Detonate); at the end, or
-- when it's killed, it bursts (its DeathAttack), so it's best shot from afar.
-- Its health is this share of its biome's zombie's.
local EXPLODER_HEALTH_SHARE = 0.6
local function exploder(name: string, model: string, zombieHealth: number, color: Color3): Enemy
	return {
		Name = name,
		Model = model,
		IdleAnimation = "ZombieIdle",
		WalkAnimation = "ZombieWalk",
		WalkAnimationSpeed = ZOMBIE_WALK_ANIMATION_SPEED,
		MaxHealth = zombieHealth * EXPLODER_HEALTH_SHARE,
		WalkSpeed = ZOMBIE_WALK_SPEED - 2,
		Scale = AREA_ZOMBIE_SCALE,
		StopDistance = 3 * AREA_ZOMBIE_SCALE,
		Separation = 3 * AREA_ZOMBIE_SCALE,
		Attacks = {
			-- Its only attack, so it never waits for a turn (Basic).
			Detonate = {
				Kind = "Detonate",
				Damage = 0,
				TriggerRange = 6,
				Windup = 1.2,
				-- Timed to Windup (tools/ZombieAnimations).
				SwellAnimation = "ZombieDetonate",
				Cooldown = 1,
				Basic = true,
			},
			-- Windup is the fuse when it's shot; blowing itself up skips it.
			Explode = {
				Kind = "DeathBurst",
				Weight = 0,
				Damage = 22,
				Radius = 9,
				Windup = 0.45,
				Cooldown = 0,
				BurstColor = color,
				DustColor = color,
				Knockback = { Force = 55, Up = 40, Stun = 0.6 },
			},
		},
		DeathAttack = "Explode",
	}
end

-- The last four bosses (Cosmic Lands to Stormpeak Highlands) share their
-- build, size and pace: rigs with the Thornstalker's joints, so its idle and
-- walk play on them until they have their own. `fields` adds the rest.
local function lateBoss(fields): Enemy
	local boss = {
		IdleAnimation = "ThornstalkerIdle",
		WalkAnimation = "ThornstalkerWalk",
		WalkAnimationSpeed = 2.5,
		WalkSpeed = BOSS_WALK_SPEED,
		StopDistance = 3,
		Separation = 8,
		KnockbackTaken = 0.1,
		-- Seconds it chases between attacks: it has many, and they're hard.
		AttackGap = 1.2,
	}
	for field, value in fields do
		boss[field] = value
	end
	return boss :: any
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
				-- Degrees the snout is held at over those animations (Common/Jaw.Hold),
				-- so they can't flap it; negative is lower than its rest angle.
				AnimatedJawOpen = -12,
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
				Radius = 10,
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
				PuddleRadius = 10,
				PuddleTime = 6,
				SlowMultiplier = 0.5,
				-- The puddles gurgle (EnemyAttacksConfig.PUDDLE_BUBBLES).
				PuddleBubbles = true,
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
	-- Sand Lands' boss (GDD boss 3). Lashes a bandage at players at mid range
	-- and reels them in, erupts sand spikes in a pattern round itself up
	-- close, and drops sarcophagi on everyone at any range.
	PharaohMummy = {
		Name = "Pharaoh Mummy",
		Model = "PharaohMummy",
		IdleAnimation = "PharaohIdle",
		WalkAnimation = "PharaohWalk",
		WalkAnimationSpeed = 2.5,
		MaxHealth = 6000,
		WalkSpeed = BOSS_WALK_SPEED,
		StopDistance = 3,
		Separation = 8,
		-- About half its width.
		Radius = 8,
		KnockbackTaken = 0.1,
		Attacks = {
			BandageLash = {
				Kind = "Lash",
				-- Pulls back and throws (the bandage leaves at Windup); yanks a
				-- caught player in.
				ThrowAnimation = "PharaohLashThrow",
				ReelAnimation = "PharaohLashReel",
				-- Its bandage and tip: Shared.Assets.BossAttacks.PharaohMummy.
				AssetFolder = "PharaohMummy",
				-- To the one player it catches.
				Damage = 20,
				-- Goes for a player between these many studs of its centre; the
				-- bandage reaches Overshoot studs past them, HitWidth studs across.
				MinDistance = 12,
				MaxDistance = 45,
				Overshoot = 4,
				HitWidth = 4,
				-- The bandage leaves this many studs right of and ahead of its
				-- centre (its right hand), on every side the same.
				HandSide = 5,
				HandForward = 1,
				-- The pull-back, then the bandage flying out to full reach.
				Windup = 0.8,
				ExtendTime = 0.18,
				-- Only time the attack; Recovery covers the reel-in either way, plus
				-- the clients' drawing delay.
				Ticks = 2,
				TickInterval = 0.1,
				Recovery = 1.6,
				Cooldown = 5,
				-- A caught player is pulled in at Force studs a second, landing
				-- StopShort studs from its centre, held Stun seconds after.
				Knockback = { Pull = true, Force = 80, StopShort = 11, Up = 0, Stun = 0.4 },
			},
			SandEruption = {
				Kind = "Eruption",
				-- Fists up, then driven into the ground at Windup.
				SlamAnimation = "PharaohEruptionSlam",
				-- Its spikes: Shared.Assets.BossAttacks.PharaohMummy.
				AssetFolder = "PharaohMummy",
				-- Once a wave, to a player in an erupting slice.
				Damage = 25,
				-- Starts with a player within this many studs of its centre (above
				-- its Radius + StopDistance, 11, or it would stop walking short).
				TriggerRange = 20,
				-- Slices pie slices out to Radius studs, dealt out over Ticks waves
				-- TickInterval apart (every other slice with 8 and 2).
				Radius = 20,
				Slices = 8,
				SpikesPerSlice = 3,
				Ticks = 2,
				TickInterval = 0.9,
				-- Fists up and the slam (the first wave's warning fits in it).
				Windup = 1.1,
				-- Its waves, the held slam, straightening up and the drawing delay.
				Recovery = 1.9,
				Cooldown = 6,
				Knockback = { Force = 25, Up = 55, Stun = 0.7 },
			},
			SarcophagusRain = {
				Kind = "DropRain",
				-- Arms raised as it calls them down.
				SummonAnimation = "PharaohRainSummon",
				-- The sarcophagus: Shared.Assets.BossAttacks.PharaohMummy.
				AssetFolder = "PharaohMummy",
				-- Once a wave, to everyone within Radius studs of where one lands.
				Damage = 22,
				Radius = 3.5,
				-- One on each of up to MaxTargets players within MaxDistance studs,
				-- within AimJitter studs of where each is as its circle shows.
				MaxDistance = 200,
				MaxTargets = 4,
				AimJitter = 1.5,
				-- Raising its arms and the first fall; it lands at Windup, the
				-- rest Ticks waves TickInterval apart.
				Windup = 2,
				Ticks = 3,
				TickInterval = 0.8,
				-- Its waves, lowering its arms and the drawing delay.
				Recovery = 2.3,
				Cooldown = 9,
				Weight = 0.6,
				Knockback = { Force = 30, Up = 25, Stun = 0.4 },
			},
		},
	},
	-- Wild Woods' boss (GDD boss 4). Bursts roots along lanes round itself up
	-- close (stand in a gap), charges down a lane three times at mid range
	-- (leave the lane), and bowls a log down a lane from further out (sidestep
	-- or jump it). Its animations are built by tools/ThornstalkerAnimations.luau.
	Thornstalker = {
		Name = "Thornstalker",
		Model = "Thornstalker",
		IdleAnimation = "ThornstalkerIdle",
		WalkAnimation = "ThornstalkerWalk",
		WalkAnimationSpeed = 2.5,
		MaxHealth = 15000,
		WalkSpeed = BOSS_WALK_SPEED,
		StopDistance = 3,
		Separation = 8,
		-- About half its width.
		Radius = 8,
		KnockbackTaken = 0.1,
		Attacks = {
			BrambleSpokes = {
				Kind = "Spokes",
				-- Rears up and stomps as each wave erupts.
				StompAnimation = "ThornstalkerStomp",
				-- Its roots: Shared.Assets.BossAttacks.Thornstalker.
				AssetFolder = "Thornstalker",
				-- Once a wave, to a player on a lane as the roots race past.
				Damage = 25,
				-- Starts with a player within this many studs of its centre (above
				-- its Radius + StopDistance, 11, or it would stop walking short).
				TriggerRange = 22,
				-- Spokes lanes from InnerRadius to Length studs out, HitWidth studs
				-- across (gaps between them are about 4 studs wide where players
				-- stand, at its edge); the roots race out at RunSpeed studs a second.
				Spokes = 6,
				InnerRadius = 5,
				Length = 34,
				HitWidth = 4,
				RunSpeed = 70,
				-- Two waves TickInterval apart, the second turned half a gap
				-- (WaveTurn degrees, by default 180 / Spokes).
				Ticks = 2,
				TickInterval = 1,
				-- Rearing up and the stomp (the first wave's warning fits in it).
				Windup = 1.2,
				-- The second wave, its run or the held stomp, straightening up and
				-- the drawing delay.
				Recovery = 2.2,
				Cooldown = 6,
				Knockback = { Force = 30, Up = 50, Stun = 0.6 },
			},
			AntlerRampage = {
				Kind = "Charge",
				-- Lowers its antlers and paws (through Windup), charges (looped
				-- through each dash), skids and lowers them again between dashes,
				-- and skids to a stop at the end.
				WindupAnimation = "ThornstalkerRampageWindup",
				ChargeAnimation = "ThornstalkerRampageCharge",
				TurnAnimation = "ThornstalkerRampageTurn",
				SnapAnimation = "ThornstalkerRampageStop",
				-- Once per charge, to each player it runs through.
				Damage = 22,
				-- The first charge goes for a player between these many studs of
				-- its centre; the next ones for whoever is nearest. Each runs
				-- Overshoot studs past them.
				MinDistance = 14,
				MaxDistance = 50,
				Overshoot = 10,
				-- Studs across the strip that's dangerous (its body is about 16 wide).
				HitWidth = 10,
				-- Three charges of DashTime, turning for TurnTime between them while
				-- the next strip fills.
				Windup = 1,
				Dashes = 3,
				DashTime = 0.5,
				TurnTime = 0.8,
				-- Only time the attack (its hits are hazards through each dash).
				Ticks = 32,
				TickInterval = 0.1,
				-- 3 dashes, 2 turns and straightening up (SettleTime).
				Recovery = 3.6,
				Cooldown = 7,
				-- No jaw to open, and its own dust and skid sound.
				JawOpen = 0,
				DustColor = Color3.fromRGB(110, 80, 50),
				WindupSound = "ZombieGrowl",
				SkidSound = "Boss Stomp",
				SnapSound = "GroundSmash",
				Knockback = { Force = 70, Up = 35, Stun = 0.6 },
			},
			RollingLog = {
				Kind = "RollingLog",
				-- Rips the log up, holds it overhead and bowls it (landing at Windup).
				LiftAnimation = "ThornstalkerLogThrow",
				-- The log and its bark chunks: Shared.Assets.BossAttacks.Thornstalker.
				AssetFolder = "Thornstalker",
				-- To a player the log rolls over while they're on the ground.
				Damage = 28,
				-- Goes for a player between these many studs of its centre. The log
				-- lands StartForward studs ahead and rolls at RollSpeed studs a
				-- second to the edge of the area, at most MaxRoll studs.
				MinDistance = 16,
				MaxDistance = 70,
				StartForward = 10,
				RollSpeed = 40,
				MaxRoll = 90,
				-- The log's length across the lane and its depth along it (the
				-- model is 12.4 long and about 5.5 thick).
				HitWidth = 12,
				HitDepth = 4.5,
				-- Ripping it up, holding it and bowling it.
				Windup = 1.6,
				-- The longest roll (90 / 40 = 2.25s) and the drawing delay.
				Recovery = 2.5,
				Cooldown = 7,
				Knockback = { Force = 55, Up = 40, Stun = 0.6 },
			},
		},
	},
	-- Frozen Lands' boss (GDD boss 5). Stomps out a frost ring up close (jump
	-- it), fans three lanes of ice crystals at a player at mid range (step out
	-- of the fan or into a gap), and bowls an ice boulder down a lane from
	-- further out (sidestep or jump it). Its animations are built by
	-- tools/YetiAnimations.luau; its ice by Art/KillZombies/kz_yeti_ice.py.
	UndeadYeti = {
		Name = "Undead Yeti",
		Model = "UndeadYeti",
		IdleAnimation = "UndeadYetiIdle",
		WalkAnimation = "UndeadYetiWalk",
		WalkAnimationSpeed = 2.5,
		MaxHealth = 37_500,
		WalkSpeed = BOSS_WALK_SPEED,
		StopDistance = 3,
		Separation = 8,
		-- About half its width.
		Radius = 8,
		KnockbackTaken = 0.1,
		Attacks = {
			FrostStomp = {
				Kind = "Quake",
				-- Rears up on one leg and stomps; the foot lands at Windup.
				SlamAnimation = "UndeadYetiFrostStomp",
				-- Its ice chunks: Shared.Assets.BossAttacks.UndeadYeti.
				AssetFolder = "UndeadYeti",
				-- Once per player the ring passes while they're on the ground.
				Damage = 26,
				-- Starts with a player within this many studs of its centre (above
				-- its Radius + StopDistance, 11, or it would stop walking short).
				TriggerRange = 22,
				-- The ring rolls out from StartRadius to MaxRadius at RingSpeed studs
				-- a second, RingWidth studs deep.
				StartRadius = 6,
				MaxRadius = 48,
				RingSpeed = 30,
				RingWidth = 4,
				-- Rearing up and the stomp.
				Windup = 1.2,
				-- Only time the attack: it stands still about its roll
				-- ((48 - 6) / 30 = 1.4s) after the stomp.
				Ticks = 15,
				TickInterval = 0.1,
				Recovery = 1,
				Cooldown = 6,
				Knockback = { Force = 40, Up = 50, Stun = 0.6 },
				-- Its look (EnemyAttacksConfig.Kinds.Quake): a ring of ice instead
				-- of mud, ice chunks and snow, no jaw, and its own shoulders for
				-- the code pose.
				ArmRig = EnemyAttacksConfig.ArmRigs.UpperArms,
				JawOpen = 0,
				RingColor = Color3.fromRGB(160, 220, 250),
				RingMaterial = Enum.Material.Ice,
				DebrisAssets = { "IceChunkA", "IceChunkB", "IceShard" },
				DustColor = Color3.fromRGB(235, 245, 255),
				LandSound = "Boss Stomp",
			},
			CrystalLanes = {
				Kind = "Spokes",
				-- Hammers both fists into the ground as the crystals burst out.
				StompAnimation = "UndeadYetiCrystalSlam",
				-- Its crystals: Shared.Assets.BossAttacks.UndeadYeti.
				AssetFolder = "UndeadYeti",
				-- To a player on a lane as the crystals race past.
				Damage = 26,
				-- Goes for the nearest player between these many studs of its
				-- centre: three lanes fan out at them, SpreadAngle degrees apart
				-- (the middle one on them), each Overshoot studs past where they
				-- stood but at most Length studs from its centre (and never past
				-- the area's edge). The gaps between lanes are about 1 stud wide
				-- at MinDistance and 8 at 30, so close in, leaving the fan is the
				-- dodge; further out, a gap works too.
				Spokes = 3,
				SpreadAngle = 30,
				MinDistance = 16,
				MaxDistance = 50,
				Overshoot = 10,
				-- Lanes start InnerRadius studs out and are HitWidth studs across
				-- (the crystals' width at RootScale); the crystals race out at
				-- RunSpeed studs a second.
				InnerRadius = 5,
				Length = 60,
				HitWidth = 7.5,
				RunSpeed = 55,
				-- Fists up and the slam (the lanes' warning fits in it).
				Windup = 1.2,
				-- Its longest run ((60 - 5) / 55 = 1s), straightening up and the
				-- drawing delay.
				Recovery = 1.8,
				Cooldown = 5,
				Knockback = { Force = 30, Up = 50, Stun = 0.6 },
				-- Its look (EnemyAttacksConfig.Kinds.Spokes): ice crystals instead
				-- of roots, a crystal cluster at each lane's end, snow and frost.
				RootAsset = "IceCrystalSegment",
				-- The segment (8.5 long, 6.2 tall, 4 across) and the cluster (8.4
				-- by 8.6 by 6.8) at these scales: segments about 11 long, 12.5 tall
				-- and 7.7 across.
				RootScale = Vector3.new(1.3, 2, 1.9),
				TipAsset = "IceCrystalCluster",
				TipScale = 1.4,
				RootSink = 0.9,
				RootHold = 0.9,
				DustColor = Color3.fromRGB(235, 245, 255),
				LeafColor = Color3.fromRGB(160, 220, 250),
				-- A short crack per row of crystals (about 5 rows in a second, so a
				-- long sound would pile up).
				RootSound = "PharaohMummy/LashCrack",
				LandSound = "GroundSmash",
			},
			IceBoulder = {
				Kind = "RollingLog",
				-- Rips the boulder up, holds it overhead and bowls it (landing at
				-- Windup).
				LiftAnimation = "UndeadYetiBoulderThrow",
				-- The boulder and its chunks: Shared.Assets.BossAttacks.UndeadYeti.
				AssetFolder = "UndeadYeti",
				-- To a player the boulder rolls over while they're on the ground.
				Damage = 30,
				-- Goes for a player between these many studs of its centre. The
				-- boulder lands StartForward studs ahead and rolls at RollSpeed
				-- studs a second to the edge of the area, at most MaxRoll studs.
				MinDistance = 22,
				MaxDistance = 75,
				StartForward = 13,
				RollSpeed = 42,
				MaxRoll = 90,
				-- The boulder's width across the lane and its depth along it (the
				-- model at LogScale is about 11 by 10.4).
				HitWidth = 10.5,
				HitDepth = 9,
				-- Ripping it up, holding it and bowling it.
				Windup = 1.6,
				-- The longest roll (90 / 42 = 2.15s) and the drawing delay.
				Recovery = 2.4,
				Cooldown = 7,
				Knockback = { Force = 55, Up = 40, Stun = 0.6 },
				-- Its look (EnemyAttacksConfig.Kinds.RollingLog): the ice boulder,
				-- ice chunks and snow instead of bark and leaves.
				LogAsset = "IceBoulder",
				LogScale = 1.3,
				-- Ripped up clear of its body, and held higher overhead, since it's
				-- bigger than the Thornstalker's log.
				RipForward = 9,
				HoldOffset = Vector3.new(0, 14, -1),
				ChunkAssets = { "IceChunkA", "IceChunkB", "IceShard" },
				ChunkScale = 0.8,
				DustColor = Color3.fromRGB(235, 245, 255),
				LeafColor = Color3.fromRGB(160, 220, 250),
				SmashSound = "EggCracking",
			},
		},
	},
	-- Lava Lands' boss (GDD boss 6). Slams out a ring of lava up close (jump
	-- it), fans three lanes of explosions at a player at mid range, fires a
	-- wide blast from its core down a lane from further out (step out of the
	-- strip), and at any range cracks a burning fissure toward every player
	-- (sidestep it, then keep off it while it burns). Below half health
	-- (Phases) it raises a volcano in the middle of the area that rains lava
	-- on random spots for the rest of the fight. Its animations are built by
	-- tools/ColossusAnimations.luau; the volcano and lava by
	-- Art/KillZombies/kz_colossus_volcano.py.
	MoltenColossus = {
		Name = "Molten Colossus",
		Model = "MoltenColossus",
		IdleAnimation = "ColossusIdle",
		WalkAnimation = "ColossusWalk",
		WalkAnimationSpeed = 2.5,
		MaxHealth = 94_000,
		WalkSpeed = BOSS_WALK_SPEED,
		StopDistance = 3,
		Separation = 8,
		-- About half its width (the fists reach further).
		Radius = 8,
		KnockbackTaken = 0.1,
		Phases = {
			{ HealthBelow = 0.5, Attack = "VolcanoRise" },
		},
		Attacks = {
			MagmaQuake = {
				Kind = "Quake",
				-- Both fists overhead and slammed down at Windup.
				SlamAnimation = "ColossusQuakeSlam",
				-- Its rocks: Shared.Assets.BossAttacks.MoltenColossus.
				AssetFolder = "MoltenColossus",
				-- Once per player the ring passes while they're on the ground.
				Damage = 28,
				-- Starts with a player within this many studs of its centre (above
				-- its Radius + StopDistance, 11, or it would stop walking short).
				TriggerRange = 22,
				-- The ring rolls out from StartRadius to MaxRadius at RingSpeed studs
				-- a second, RingWidth studs deep.
				StartRadius = 6,
				MaxRadius = 48,
				RingSpeed = 30,
				RingWidth = 4,
				Windup = 1.2,
				-- Only time the attack: it stands about its roll ((48 - 6) / 30 =
				-- 1.4s) after the slam.
				Ticks = 15,
				TickInterval = 0.1,
				Recovery = 1,
				Cooldown = 6,
				Knockback = { Force = 40, Up = 50, Stun = 0.6 },
				-- Its look (EnemyAttacksConfig.Kinds.Quake): a ring of molten lava,
				-- rock chunks, dark dust, its own shoulders for the code pose.
				ArmRig = EnemyAttacksConfig.ArmRigs.UpperArms,
				JawOpen = 0,
				RingColor = Color3.fromRGB(255, 110, 20),
				RingMaterial = Enum.Material.Neon,
				DebrisAssets = { "EruptionRock" },
				DebrisScale = 0.3,
				DustColor = Color3.fromRGB(70, 55, 50),
				LandSound = "Boss Stomp",
			},
			ExplosiveLanes = {
				Kind = "Spokes",
				-- Punches the ground as the explosions set off.
				StompAnimation = "ColossusLanesSlam",
				AssetFolder = "MoltenColossus",
				-- To a player on a lane as the explosions reach them.
				Damage = 26,
				-- Three lanes fan out at the nearest player between these many
				-- studs of its centre, SpreadAngle degrees apart, each reaching
				-- Overshoot studs past them (at most Length, never past the edge).
				Spokes = 3,
				SpreadAngle = 25,
				MinDistance = 12,
				MaxDistance = 45,
				Overshoot = 8,
				-- From InnerRadius out, HitWidth studs across; the explosions go off
				-- one after another (SegmentSpacing apart) at RunSpeed studs a
				-- second, slow enough to watch them come.
				InnerRadius = 6,
				Length = 55,
				HitWidth = 7,
				RunSpeed = 40,
				SegmentStyle = "Explode",
				SegmentSpacing = 7,
				ExplodeRadius = 4.5,
				-- Each explosion is a lava blast (Common/LavaEffects) with a small,
				-- quick fireball at its core.
				LavaBlast = true,
				ExplodeCoreShare = 0.38,
				ExplodeCoreTimeShare = 0.55,
				Windup = 1.2,
				-- Its longest run ((55 - 6) / 40 = 1.2s), settling and the drawing
				-- delay.
				Recovery = 2,
				Cooldown = 5,
				Knockback = { Force = 40, Up = 40, Stun = 0.5 },
				RootSound = "Explosion",
				RootPitchStep = 0.04,
				RootShake = 0.25,
				LandSound = "GroundSmash",
				DustColor = Color3.fromRGB(70, 55, 50),
			},
			CoreBlast = {
				Kind = "Blast",
				-- Braces and charges its core, thrusting forward as it fires.
				BlastAnimation = "ColossusCoreBlast",
				-- Once, to everyone the blast tears through.
				Damage = 32,
				-- Fires at the nearest player between these many studs of its
				-- centre: a lane HitWidth wide from InnerRadius out to Overshoot
				-- studs past them (at most Length, never past the edge), torn down
				-- at BlastSpeed studs a second.
				MinDistance = 25,
				MaxDistance = 80,
				Overshoot = 15,
				InnerRadius = 6,
				Length = 90,
				HitWidth = 12,
				BlastSpeed = 120,
				-- The charge; it fires at Windup.
				Windup = 1.3,
				-- The longest blast ((90 - 6) / 120 = 0.7s), BlastHold and FadeTime
				-- (EnemyAttacksConfig), and the drawing delay.
				Recovery = 1.5,
				Cooldown = 6,
				Knockback = { Force = 60, Up = 30, Stun = 0.6 },
				-- The golden chest laser (Shared.Assets.Effects.GoldenChestLaser,
				-- drawn by Common/LaserModel) out of the core box, with a small flash
				-- there and gold sparks, ending BeamFloat studs up so it runs out
				-- nearly level.
				BeamStyle = "Laser",
				BeamTemplate = "GoldenChestLaser",
				MuzzleFlashRadius = 2,
				BeamColor = Color3.fromRGB(255, 190, 40),
				BeamFloat = 3,
			},
			MagmaFissure = {
				Kind = "Spokes",
				-- Drives a fist into the ground and the cracks race out.
				StompAnimation = "ColossusFissureStrike",
				-- To a player the crack runs over.
				Damage = 20,
				-- One crack at each player between these many studs of its centre
				-- (up to MaxTargets), Overshoot studs past them, at most Length.
				Layout = "Targets",
				MinDistance = 8,
				MaxDistance = 70,
				MaxTargets = 4,
				Overshoot = 10,
				InnerRadius = 5,
				Length = 80,
				HitWidth = 9,
				RunSpeed = 55,
				-- Each crack keeps burning BurnTime seconds after it's run out,
				-- hurting BurnDamage every BurnRehit seconds to anyone on it.
				BurnTime = 3,
				BurnDamage = 6,
				BurnRehit = 0.5,
				Windup = 1,
				-- Its longest run ((80 - 5) / 55 = 1.4s), settling and the drawing
				-- delay; the burning outlasts it on its own.
				Recovery = 2.1,
				Cooldown = 6,
				Knockback = { Force = 30, Up = 35, Stun = 0.4 },
				-- Its look (EnemyAttacksConfig.Kinds.Spokes): the lane burns open as
				-- a crack of lava (Common/LavaEffects) in SegmentSpacing-stud
				-- stretches, standing while it burns and ending flush with it.
				SegmentStyle = "Rift",
				SegmentSpacing = 10.5,
				RootHold = 3,
				TelegraphTime = 0.8,
				TipAsset = false,
				DustColor = Color3.fromRGB(70, 55, 50),
				LeafColor = Color3.fromRGB(255, 110, 20),
				RootSound = "PharaohMummy/LashCrack",
				LandSound = "GroundSmash",
			},
			-- Phase 2 (Phases): only started below half health.
			VolcanoRise = {
				Kind = "Volcano",
				Weight = 0,
				Invulnerable = true,
				-- Slams the ground at Windup and watches the volcano rise.
				SummonAnimation = "ColossusVolcanoSummon",
				-- The volcano, lava blob and splash, and the rocks off it.
				AssetFolder = "MoltenColossus",
				-- Per blob, to everyone within Radius studs of where it lands.
				Damage = 22,
				Radius = 5,
				-- The volcano's size on the ground (no blob lands within this plus
				-- Radius of its middle; enemies walk around it).
				VolcanoRadius = 10,
				-- A blob every DropInterval seconds, landing FlightTime after it
				-- leaves the crater; its circle shows WarnTime before it lands.
				-- Every AimEvery-th lands within AimJitter studs of a player.
				DropInterval = 0.6,
				FlightTime = 1.4,
				WarnTime = 1,
				AimEvery = 3,
				AimJitter = 2,
				-- The slam, then the rise (RiseTime) and the camera easing back
				-- (CameraEaseTime) with the drawing delay.
				Windup = 0.9,
				Recovery = 2.8,
				Cooldown = 1,
				Knockback = { Force = 35, Up = 30, Stun = 0.4 },
			},
		},
	},
	-- Ocean Depths' boss (GDD boss 7, the Rotfin slot). Hurls an anchor on a
	-- chain to drag a player in at mid range, calls pirate ships across the
	-- area in three lanes and a tidal wave down it (get to its gap), and up
	-- close opens a whirlpool that drags players in before a ring of water
	-- rolls out (jump it). Below half health it looks up and rages: from then
	-- on it attacks more often (CooldownScale).
	SunkenCaptain = {
		Name = "Sunken Captain",
		Model = "SunkenCaptain",
		IdleAnimation = "CaptainIdle",
		WalkAnimation = "CaptainWalk",
		WalkAnimationSpeed = 2.5,
		MaxHealth = 235_000,
		WalkSpeed = BOSS_WALK_SPEED,
		StopDistance = 3,
		Separation = 8,
		-- About half its width.
		Radius = 8,
		KnockbackTaken = 0.1,
		-- Seconds it chases between attacks; about a third of that once it rages.
		AttackGap = 2,
		Phases = {
			-- From then on its AttackGap and cooldowns are CooldownScale as long.
			{ HealthBelow = 0.5, Attack = "Enrage", CooldownScale = 0.35 },
		},
		Attacks = {
			AnchorHook = {
				Kind = "Lash",
				-- Swings the anchor back and hurls it (it leaves at Windup); hauls
				-- a caught player in.
				ThrowAnimation = "CaptainAnchorThrow",
				ReelAnimation = "CaptainAnchorReel",
				-- The chain and anchor: Shared.Assets.BossAttacks.SunkenCaptain.
				AssetFolder = "SunkenCaptain",
				StripAsset = "AnchorChain",
				TipAsset = "Anchor",
				TipScale = 0.5,
				-- To the one player it catches.
				Damage = 30,
				-- Goes for a player between these many studs of its centre; the
				-- chain reaches Overshoot studs past them, HitWidth studs across.
				-- (MaxDistance + Overshoot + WrapLength + CoilSpare fit the 60-stud
				-- chain.)
				MinDistance = 14,
				MaxDistance = 45,
				Overshoot = 4,
				HitWidth = 5,
				-- The chain leaves from its right hand.
				HandSide = 5,
				HandForward = 1,
				-- Swinging the anchor back, then the throw out to full reach.
				Windup = 0.9,
				ExtendTime = 0.22,
				Ticks = 2,
				TickInterval = 0.1,
				Recovery = 1.7,
				Cooldown = 5,
				-- A caught player is dragged in at Force studs a second to
				-- StopShort studs from its centre, held Stun seconds after.
				Knockback = { Pull = true, Force = 85, StopShort = 11, Up = 0, Stun = 0.5 },
				-- Its look (EnemyAttacksConfig.Kinds.Lash): iron, not cloth.
				CrackSound = "Whoosh",
				CatchSound = "PlayerHit/BlockHitLarge",
				WindupSound = "Whoosh",
			},
			PirateShips = {
				Kind = "Sweep",
				-- Raises a hand and the ships come, pointing as the first sets off.
				SummonAnimation = "CaptainShipsSummon",
				AssetFolder = "SunkenCaptain",
				-- Once per ship, to a player it runs into.
				Damage = 28,
				-- Three ships crossing the area's width side by side, LaneWidth
				-- studs wide, LaneGap apart, the band centred on the nearest
				-- player; each sets off LaneDelay seconds after the one before,
				-- from a random side, at Speed studs a second, HitDepth deep.
				Layout = "Lanes",
				Lanes = 3,
				LaneWidth = 14,
				LaneGap = 2,
				LaneDelay = 0.45,
				Speed = 60,
				HitDepth = 26,
				-- Raising the hand; the first ship sets off at Windup (its lane
				-- lit TelegraphTime before).
				Windup = 1.5,
				-- The last ship setting off, lowering the hand and the drawing
				-- delay; the ships finish crossing on their own.
				Recovery = 1.2,
				Cooldown = 7,
				Weight = 0.8,
				-- A short hop along its way: a long throw would carry players out of
				-- the area (and stepping out resets the fight).
				Knockback = { Force = 20, Up = 50, Stun = 0.6 },
			},
			TidalWave = {
				Kind = "Sweep",
				-- Lifts the sea with both arms and pushes it out at Windup.
				SummonAnimation = "CaptainWaveSummon",
				AssetFolder = "SunkenCaptain",
				-- Once, to a player it washes over.
				Damage = 32,
				-- One wave as wide as the area sweeping its length from a random
				-- end at Speed studs a second, HitDepth deep, with a GapWidth gap
				-- (lit green) somewhere across it.
				Layout = "Wall",
				GapWidth = 18,
				Speed = 45,
				HitDepth = 9,
				Windup = 1.8,
				Recovery = 1,
				Cooldown = 10,
				Weight = 0.6,
				-- A short hop along its way, like the ships'.
				Knockback = { Force = 20, Up = 55, Stun = 0.7 },
				-- Its look (EnemyAttacksConfig.Kinds.Sweep): the wave asset,
				-- rising higher and rolling less than a ship.
				MoverAsset = "TidalWave",
				TelegraphTime = 1.6,
				RiseTime = 0.7,
				BobHeight = 0.3,
				RollDegrees = 0,
				SprayParticles = 10,
			},
			Whirlpool = {
				Kind = "Quake",
				-- Stirs the water round, then slams it at Windup.
				SlamAnimation = "CaptainWhirlpoolSlam",
				-- Its swirl and spray: Shared.Assets.BossAttacks.SunkenCaptain.
				AssetFolder = "SunkenCaptain",
				-- Once per player the ring passes while they're on the ground.
				Damage = 26,
				-- Starts with a player within this many studs of its centre.
				TriggerRange = 24,
				-- From PullFrom seconds in until the slam, players within PullRadius
				-- studs are dragged toward it at PullSpeed studs a second (walk
				-- speed is 25, so they can still walk out, slowly).
				PullRadius = 34,
				PullSpeed = 12,
				PullFrom = 0.2,
				-- Then a ring of water rolls out from StartRadius to MaxRadius at
				-- RingSpeed studs a second, RingWidth deep: jump it.
				StartRadius = 6,
				MaxRadius = 44,
				RingSpeed = 28,
				RingWidth = 4,
				-- The pull, then the slam.
				Windup = 2,
				-- Only time the attack: it stands about its roll ((44 - 6) / 28 =
				-- 1.4s) after the slam.
				Ticks = 15,
				TickInterval = 0.1,
				Recovery = 1,
				Cooldown = 7,
				Knockback = { Force = 40, Up = 50, Stun = 0.6 },
				-- Its look (EnemyAttacksConfig.Kinds.Quake): a ring of foaming
				-- water and spray, its own shoulders for the code pose.
				ArmRig = EnemyAttacksConfig.ArmRigs.UpperArms,
				JawOpen = 0,
				RingColor = Color3.fromRGB(120, 200, 235),
				RingMaterial = Enum.Material.Glass,
				DebrisAssets = { "SplashShard_1", "SplashShard_2", "SplashShard_3" },
				DebrisScale = 0.6,
				DustColor = Color3.fromRGB(200, 235, 255),
				-- A splash of the sea track (three minutes long), cut short.
				LandSound = { Path = "Proximity/Wave", Duration = 2, FadeOut = 0.8 },
			},
			-- Phase 2 (Phases): only started below half health.
			Enrage = {
				Kind = "Enrage",
				-- Looks up at the sky, then roars at Windup.
				RageAnimation = "CaptainEnrage",
				-- Its haze: Shared.Assets.BossAttacks.SunkenCaptain.EnrageAura.
				AssetFolder = "SunkenCaptain",
				Weight = 0,
				Invulnerable = true,
				-- It hurts nobody: the rage is in what follows.
				Damage = 0,
				Windup = 1.4,
				-- The roar and the camera easing back, with the drawing delay.
				Recovery = 1.6,
				Cooldown = 1,
			},
		},
	},
	-- Ancient Lands' boss (GDD boss 8). Roars players away up close (a push
	-- and a stun, no damage), raises a row of pillars toward a player at mid
	-- range that stand as walls, brings ruins down on players and scattered
	-- spots (rubble piles block the way), and bursts bones along six lanes
	-- round itself. Below half health a ring of pillars rises round the area,
	-- and one topples inward every few seconds for the rest of the fight.
	FossilWarden = {
		Name = "Fossil Warden",
		Model = "FossilWarden",
		IdleAnimation = "WardenIdle",
		WalkAnimation = "WardenWalk",
		WalkAnimationSpeed = 2.5,
		MaxHealth = 587_500,
		WalkSpeed = BOSS_WALK_SPEED,
		StopDistance = 3,
		Separation = 8,
		-- About half its width.
		Radius = 9,
		KnockbackTaken = 0.1,
		Phases = {
			{ HealthBelow = 0.5, Attack = "CrumblingTemple" },
		},
		Attacks = {
			AncientRoar = {
				Kind = "Roar",
				-- Rears back and roars at Windup.
				RoarAnimation = "WardenRoar",
				-- No damage: it throws players away and stuns them.
				Damage = 0,
				-- With a player within TriggerRange studs of its centre (above
				-- its Radius + StopDistance, 12), everyone within Radius is thrown.
				TriggerRange = 20,
				Radius = 22,
				Windup = 1,
				Recovery = 1.2,
				Cooldown = 7,
				Knockback = { Force = 70, Up = 35, Stun = 1 },
			},
			PillarRow = {
				Kind = "FenceLine",
				-- Drives its fist into the ground at Windup, held while the row rises.
				StabAnimation = "WardenPillarStrike",
				-- The pillars: Shared.Assets.BossAttacks.FossilWarden.
				AssetFolder = "FossilWarden",
				-- Once per player per attack, from the pillar that bursts under them.
				Damage = 28,
				-- Goes for a player between these many studs of its centre.
				MinDistance = 14,
				MaxDistance = 55,
				-- Studs from its centre to where its fist strikes, where the row
				-- starts; studs between pillars and the row's width.
				StabReach = 10,
				SegmentSpacing = 8.5,
				HitWidth = 8,
				-- Raising and slamming its fist; the first pillar bursts up as it
				-- strikes.
				Windup = 1.2,
				-- One pillar per tick: enough for MaxDistance (55 / 8.5, rounded up).
				Ticks = 7,
				TickInterval = 0.12,
				-- Its ticks (0.84s) plus straightening up (SettleTime).
				Recovery = 1.6,
				Cooldown = 7,
				Knockback = { Force = 30, Up = 55, Stun = 0.5 },
				-- Its look (EnemyAttacksConfig.Kinds.FenceLine): no pitchfork, its
				-- own shoulders, pillars standing HoldTime seconds as solid walls.
				ForkAsset = false,
				ArmRig = EnemyAttacksConfig.ArmRigs.UpperArms,
				FenceAsset = "RisingPillar",
				FenceCollides = true,
				FenceYawJitter = 8,
				FenceSink = 0.5,
				HoldTime = 5,
				FenceSound = "GroundSmash",
				DustColor = Color3.fromRGB(190, 175, 140),
			},
			RuinCollapse = {
				Kind = "DropRain",
				-- Arms raised as it brings the ruins down, dragged down for each wave.
				SummonAnimation = "WardenRuinSummon",
				AssetFolder = "FossilWarden",
				-- Once a wave, to everyone within Radius studs of where one lands.
				Damage = 26,
				Radius = 5,
				-- One on each of up to MaxTargets players within MaxDistance studs,
				-- within AimJitter studs of them, and ScatterCount more anywhere in
				-- the area.
				MaxDistance = 200,
				MaxTargets = 4,
				ScatterCount = 4,
				AimJitter = 2,
				Windup = 2,
				Ticks = 2,
				TickInterval = 1,
				Recovery = 2.3,
				Cooldown = 9,
				Weight = 0.7,
				Knockback = { Force = 30, Up = 25, Stun = 0.4 },
				-- Its look (EnemyAttacksConfig.Kinds.DropRain): a chunk of ruin
				-- that shatters, leaving a rubble pile standing StandTime seconds.
				DropAsset = "FallingRuinChunk",
				LandAsset = "RubblePile",
				LandScale = 0.75,
				StandTime = 5,
				FallSound = "FallWhistle",
				LandSound = "GroundSmash",
				CrumbleColor = Color3.fromRGB(190, 175, 140),
				DustColor = Color3.fromRGB(190, 175, 140),
			},
			BoneSpokes = {
				Kind = "Spokes",
				-- Stomps as each wave of bones bursts out.
				StompAnimation = "WardenSpokesStomp",
				-- Its bones: Shared.Assets.BossAttacks.FossilWarden.
				AssetFolder = "FossilWarden",
				Damage = 26,
				-- Starts with a player within this many studs of its centre.
				TriggerRange = 26,
				-- Six lanes from InnerRadius to Length studs out, HitWidth across;
				-- the bones race out at RunSpeed studs a second.
				Spokes = 6,
				InnerRadius = 6,
				Length = 40,
				HitWidth = 4.5,
				RunSpeed = 65,
				-- Two waves TickInterval apart, the second turned half a gap.
				Ticks = 2,
				TickInterval = 1,
				Windup = 1.2,
				-- The second wave, its run, straightening up and the drawing delay.
				Recovery = 2.3,
				Cooldown = 6,
				Knockback = { Force = 30, Up = 50, Stun = 0.6 },
				-- Its look (EnemyAttacksConfig.Kinds.Spokes): bone spikes, a cluster
				-- at each end, its own shoulders.
				RootAsset = "BoneSpikeSegment",
				TipAsset = "BoneSpikeCluster",
				ArmRig = EnemyAttacksConfig.ArmRigs.UpperArms,
				DustColor = Color3.fromRGB(190, 175, 140),
				LeafColor = Color3.fromRGB(235, 225, 200),
			},
			-- Phase 2 (Phases): only started below half health.
			CrumblingTemple = {
				Kind = "Temple",
				-- Slams the ground at Windup and roars as the ring rises.
				SummonAnimation = "WardenTempleSummon",
				Weight = 0,
				Invulnerable = true,
				AssetFolder = "FossilWarden",
				-- Per topple, to everyone on its lane as it lands.
				Damage = 30,
				-- PillarCount pillars, EdgeInset studs in from the area's edge,
				-- PillarRadius x 2 across and PillarHeight tall; a fallen one covers
				-- a lane that wide and long, and enemies keep PillarRadius off them.
				PillarCount = 14,
				EdgeInset = 10,
				PillarRadius = 4.5,
				PillarHeight = 30,
				-- One topples every ToppleInterval seconds: its lane lights WarnTime
				-- before it lands, and it tips over its last FallTime. Every
				-- AimEvery-th falls at a player in reach (at most MaxAimAngle off
				-- straight inward); the rest fall inward, up to InwardJitter off.
				ToppleInterval = 2.5,
				WarnTime = 1.4,
				FallTime = 0.5,
				AimEvery = 2,
				MaxAimAngle = 60,
				InwardJitter = 25,
				-- It lies LieTime seconds as a wall, crumbles, and RebuildDelay
				-- later a new one rises in its slot.
				LieTime = 4,
				RebuildDelay = 3,
				-- The slam, then the ring rising (RiseStagger + RiseTime) and the
				-- camera easing back, with the drawing delay.
				Windup = 0.9,
				Recovery = 3,
				Cooldown = 1,
				Knockback = { Force = 45, Up = 35, Stun = 0.5 },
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
	FieldZombie = areaZombie("Field Zombie", "FieldZombie", 100, { -- Green Fields
		Attacks = { LineLunge = Specials.LineLunge() },
	}),
	SmallFieldZombie = smallAreaZombie("Small Field Zombie", "SmallFieldZombie", 75, {
		Attacks = { Pounce = Specials.Pounce() },
	}),
	MarshZombie = areaZombie("Marsh Zombie", "MarshZombie", 250, { -- Wet Lands
		Attacks = { Grab = Specials.Grab() },
		Death = DeathBursts.Mud,
	}),
	SmallMarshZombie = smallAreaZombie("Small Marsh Zombie", "SmallMarshZombie", 190, {
		Attacks = { Pounce = Specials.Pounce() },
	}),
	Mummy = areaZombie("Mummy", "Mummy", 600, { -- Sand Lands
		Attacks = { Burrow = Specials.Burrow(), LineLunge = Specials.LineLunge() },
	}),
	FeralVineZombie = areaZombie("Feral Vine Zombie", "FeralVineZombie", 1_500, { -- Wild Woods
		Attacks = { Howl = Specials.Howl(), Pounce = Specials.Pounce() },
	}),
	FrozenWalker = areaZombie("Frozen Walker", "FrozenWalker", 4_000, { -- Frozen Lands
		Attacks = { LineLunge = Specials.LineLunge() },
		Death = DeathBursts.Ice,
	}),
	MagmaGhoul = areaZombie("Magma Ghoul", "MagmaGhoul", 10_000, { -- Lava Lands
		Attacks = { Pounce = Specials.Pounce() },
		Death = DeathBursts.Lava,
	}),
	DrownedSailor = areaZombie("Drowned Sailor", "DrownedSailor", 25_000, { -- Ocean Depths
		Attacks = { Grab = Specials.Grab(), LineLunge = Specials.LineLunge() },
	}),
	Skeleton = areaZombie("Skeleton", "Skeleton", 60_000, { -- Ancient Lands
		Attacks = { Burrow = Specials.Burrow(), Howl = Specials.Howl() },
	}),
	CosmicZombie = areaZombie("Cosmic Zombie", "CosmicZombie", 150_000, { -- Cosmic Lands
		Attacks = { Pounce = Specials.Pounce(), Burrow = Specials.Burrow() },
		Death = DeathBursts.Void,
	}),
	BlossomZombie = areaZombie("Blossom Zombie", "BlossomZombie", 375_000, { -- Cherry Blossom
		Attacks = { Howl = Specials.Howl(), LineLunge = Specials.LineLunge() },
	}),
	MushroomZombie = areaZombie("Mushroom Zombie", "MushroomZombie", 950_000, { -- Enchanted Mushroom Forest
		Attacks = { Grab = Specials.Grab() },
		Death = DeathBursts.Spores,
	}),
	StormZombie = areaZombie("Storm Zombie", "StormZombie", 2_400_000, { -- Stormpeak Highlands
		Attacks = { LineLunge = Specials.LineLunge(), Pounce = Specials.Pounce(), Howl = Specials.Howl() },
		Death = DeathBursts.Static,
	}),
	-- Each biome's exploder (see exploder), its blast the biome's colour.
	FieldExploder = exploder("Field Exploder", "FieldZombieExploder", 100, Color3.fromRGB(150, 230, 70)),
	MarshExploder = exploder("Marsh Exploder", "MarshZombieExploder", 250, Color3.fromRGB(120, 170, 60)),
	MummyExploder = exploder("Mummy Exploder", "MummyExploder", 600, Color3.fromRGB(255, 200, 90)),
	FeralVineExploder = exploder("Feral Vine Exploder", "FeralVineZombieExploder", 1_500, Color3.fromRGB(90, 220, 90)),
	FrozenExploder = exploder("Frozen Exploder", "FrozenWalkerExploder", 4_000, Color3.fromRGB(150, 220, 255)),
	MagmaExploder = exploder("Magma Exploder", "MagmaGhoulExploder", 10_000, Color3.fromRGB(255, 120, 30)),
	DrownedExploder = exploder("Drowned Exploder", "DrownedSailorExploder", 25_000, Color3.fromRGB(60, 200, 220)),
	SkeletonExploder = exploder("Skeleton Exploder", "SkeletonExploder", 60_000, Color3.fromRGB(240, 230, 200)),
	CosmicExploder = exploder("Cosmic Exploder", "CosmicZombieExploder", 150_000, Color3.fromRGB(170, 100, 255)),
	BlossomExploder = exploder("Blossom Exploder", "BlossomZombieExploder", 375_000, Color3.fromRGB(255, 140, 200)),
	MushroomExploder = exploder("Mushroom Exploder", "MushroomZombieExploder", 950_000, Color3.fromRGB(200, 90, 255)),
	StormExploder = exploder("Storm Exploder", "StormZombieExploder", 2_400_000, Color3.fromRGB(120, 200, 255)),
	-- Cosmic Lands' boss (GDD boss 9): a crystal golem pulsing with cosmic
	-- energy. Gravity and space: meteors, a ring dropped round you, a pull, a
	-- beam, and the whole arena turning on players bar a few spots. Below half
	-- health a black hole opens in the middle and keeps pulling.
	CosmicBehemoth = lateBoss({
		Name = "Cosmic Behemoth",
		Model = "CosmicBehemoth",
		MaxHealth = 1_470_000,
		-- About half its width.
		Radius = 10,
		Phases = {
			{ HealthBelow = 0.5, Attack = "BlackHole", CooldownScale = 0.8 },
		},
		Attacks = {
			MeteorShower = {
				Kind = "DropRain",
				AssetFolder = "CosmicBehemoth",
				-- Once a wave, to everyone within Radius studs of where one lands.
				Damage = 28,
				Radius = 5,
				-- One on each of up to MaxTargets players (within AimJitter studs
				-- of them) and ScatterCount more anywhere, three waves.
				MaxDistance = 200,
				MaxTargets = 4,
				ScatterCount = 4,
				AimJitter = 2,
				Windup = 2,
				Ticks = 3,
				TickInterval = 0.9,
				-- Its waves (1.8s), straightening up and the drawing delay.
				Recovery = 2.6,
				Cooldown = 8,
				Weight = 0.8,
				Knockback = { Force = 30, Up = 25, Stun = 0.4 },
				-- A meteor that shatters into a purple shard, standing StandTime.
				DropAsset = "MeteorProjectile",
				LandAsset = "ImpactShard_Purple",
				LandScale = 0.8,
				StandTime = 2.5,
				FallSound = "FallWhistle",
				LandSound = "Explosion",
				CrumbleColor = Color3.fromRGB(170, 110, 255),
				DustColor = Color3.fromRGB(170, 110, 255),
			},
			OrbitRing = {
				Kind = "DropRain",
				AssetFolder = "CosmicBehemoth",
				-- A ring 22 studs across drops round each player: be out of it.
				Damage = 30,
				Radius = 11,
				MaxDistance = 200,
				MaxTargets = 4,
				AimJitter = 1,
				-- It shows FallTime before it lands: time to walk 11 studs out.
				Windup = 2.2,
				FallTime = 1.6,
				DropHeight = 40,
				Recovery = 0.8,
				Cooldown = 8,
				Knockback = { Force = 35, Up = 30, Stun = 0.5 },
				DropAsset = "OrbitAttackRing",
				StandTime = 1,
				FallSound = "Whoosh",
				LandSound = "Boss Stomp",
				CrumbleColor = Color3.fromRGB(120, 230, 255),
				DustColor = Color3.fromRGB(120, 230, 255),
			},
			CrystalSlam = {
				Kind = "Quake",
				AssetFolder = "CosmicBehemoth",
				Damage = 28,
				-- Starts with a player within this many studs of its centre (above
				-- its Radius + StopDistance, 13).
				TriggerRange = 22,
				-- A ring of crystal rolls out: jump it.
				StartRadius = 8,
				MaxRadius = 50,
				RingSpeed = 32,
				RingWidth = 4,
				Windup = 1.1,
				-- Only time the attack: its roll ((50 - 8) / 32 = 1.3s).
				Ticks = 14,
				TickInterval = 0.1,
				Recovery = 1,
				Cooldown = 6,
				Knockback = { Force = 40, Up = 50, Stun = 0.6 },
				ArmRig = EnemyAttacksConfig.ArmRigs.UpperArms,
				JawOpen = 0,
				RingColor = Color3.fromRGB(120, 230, 255),
				RingMaterial = Enum.Material.Neon,
				DebrisAssets = { "ImpactShard_Cyan", "ImpactShard_Purple" },
				DebrisScale = 0.6,
				DustColor = Color3.fromRGB(170, 110, 255),
				LandSound = "Boss Stomp",
			},
			GravityPull = {
				Kind = "Quake",
				AssetFolder = "CosmicBehemoth",
				Damage = 30,
				TriggerRange = 30,
				-- From PullFrom seconds in until the slam, players within PullRadius
				-- are dragged in at PullSpeed (they walk at 25: they can still get
				-- out, slowly); then a ring rolls out to jump.
				PullRadius = 40,
				PullSpeed = 13,
				PullFrom = 0.2,
				StartRadius = 8,
				MaxRadius = 46,
				RingSpeed = 30,
				RingWidth = 4,
				Windup = 2,
				Ticks = 14,
				TickInterval = 0.1,
				Recovery = 1,
				Cooldown = 9,
				Knockback = { Force = 40, Up = 50, Stun = 0.6 },
				ArmRig = EnemyAttacksConfig.ArmRigs.UpperArms,
				JawOpen = 0,
				SwirlAsset = "ImpactShard_Cyan",
				RingColor = Color3.fromRGB(170, 110, 255),
				RingMaterial = Enum.Material.Neon,
				DebrisAssets = { "ImpactShard_Cyan", "ImpactShard_Purple" },
				DebrisScale = 0.6,
				DustColor = Color3.fromRGB(170, 110, 255),
				LandSound = "Boss Stomp",
			},
			VoidBeam = {
				Kind = "Blast",
				Damage = 34,
				-- At the nearest player between these many studs: a lane HitWidth
				-- wide out to Overshoot past them (at most Length), torn down at
				-- BlastSpeed studs a second.
				MinDistance = 22,
				MaxDistance = 85,
				Overshoot = 15,
				InnerRadius = 8,
				Length = 95,
				HitWidth = 12,
				BlastSpeed = 130,
				Windup = 1.2,
				Recovery = 1.5,
				Cooldown = 6,
				Knockback = { Force = 60, Up = 30, Stun = 0.6 },
				-- Its chest crystal charges.
				CorePart = "Chest",
				CoreColor = Color3.fromRGB(190, 110, 255),
				ArmRig = EnemyAttacksConfig.ArmRigs.UpperArms,
			},
			Supernova = {
				Kind = "Flood",
				Layout = "Spots",
				AssetFolder = "CosmicBehemoth",
				-- Everyone outside SafeCount circles of SafeRadius when it erupts.
				Damage = 40,
				SafeCount = 3,
				SafeRadius = 6.5,
				Windup = 2.2,
				Recovery = 1.2,
				Cooldown = 14,
				Weight = 0.6,
				TelegraphColor = Color3.fromRGB(190, 90, 255),
				StrikeColor = Color3.fromRGB(190, 110, 255),
				SpikeAsset = "ImpactShard_Cyan",
			},
			GravityGrid = {
				Kind = "Grid",
				Layout = "Checker",
				AssetFolder = "CosmicBehemoth",
				-- A checkerboard of tiles about 21 by 23 studs (the area is 83 by
				-- 138): one colour slams down, then the other, faster each time.
				Damage = 30,
				Columns = 4,
				Rows = 6,
				WaveTimes = { 0, 1.2, 2.1, 2.8 },
				Warnings = { 1.2, 1, 0.8, 0.6 },
				Windup = 1.4,
				-- Its waves (2.8s), HoldTime, SettleTime and the drawing delay.
				Recovery = 3.9,
				Cooldown = 14,
				Weight = 0.6,
				Knockback = { Force = 25, Up = 40, Stun = 0.3 },
				SpikeAsset = "ImpactShard_Purple",
				AssetSpacing = 9,
				DustColor = Color3.fromRGB(170, 110, 255),
			},
			MeteorWall = {
				Kind = "Sweep",
				Layout = "Walls",
				AssetFolder = "CosmicBehemoth",
				-- Two walls of meteors down the arena's length, the second 1.6s
				-- after the first, each with a GapWidth gap somewhere else.
				Damage = 32,
				Walls = { { Axis = "Length", At = 0 }, { Axis = "Length", At = 1.6 } },
				GapWidth = 12,
				Speed = 50,
				HitDepth = 7,
				Windup = 1.6,
				-- The second wall setting off, and the drawing delay.
				Recovery = 1.9,
				Cooldown = 14,
				Weight = 0.6,
				Knockback = { Force = 40, Up = 30, Stun = 0.5 },
				MoverAsset = "MeteorProjectile",
				SprayAssets = { "ImpactShard_Cyan" },
				SprayColor = Color3.fromRGB(170, 110, 255),
				SetOffSound = "Whoosh",
				ArmRig = EnemyAttacksConfig.ArmRigs.RightUpperArm,
			},
			-- Phase 2 (Phases): only started below half health.
			BlackHole = {
				Kind = "Volcano",
				Weight = 0,
				Invulnerable = true,
				AssetFolder = "CosmicBehemoth",
				-- Per meteor, to everyone within Radius studs of where it lands.
				Damage = 24,
				Radius = 5,
				VolcanoRadius = 7,
				DropInterval = 0.7,
				FlightTime = 1.4,
				WarnTime = 1,
				AimEvery = 3,
				AimJitter = 2,
				Windup = 0.9,
				Recovery = 2.8,
				Cooldown = 1,
				Knockback = { Force = 35, Up = 30, Stun = 0.4 },
				-- A black hole floating over the middle, pulling everyone toward it
				-- at PullSpeed while within PullRadius, raining meteors.
				PullRadius = 70,
				PullSpeed = 6,
				VolcanoAsset = "BlackHole",
				VolcanoSink = -4,
				BlobAsset = "MeteorProjectile",
				BlobScale = 0.6,
				SplashAsset = "ImpactShard_Purple",
				SplashScale = 0.6,
				DebrisAssets = { "ImpactShard_Cyan" },
				DebrisScale = 0.5,
				LavaColor = Color3.fromRGB(170, 110, 255),
				DustColor = Color3.fromRGB(120, 60, 200),
				ArmRig = EnemyAttacksConfig.ArmRigs.UpperArms,
			},
		},
	}),
	-- Cherry Blossom's boss (GDD boss 10): a living cherry tree. Roots and
	-- petals: roots up close, a cage round you, a petal storm, a mark that
	-- bursts, walls of petals and a shelter under its canopy. Below half
	-- health it blooms and attacks much faster.
	BlossomColossus = lateBoss({
		Name = "Blossom Colossus",
		Model = "BlossomColossus",
		MaxHealth = 3_670_000,
		Radius = 9,
		AttackGap = 1.5,
		Phases = {
			{ HealthBelow = 0.5, Attack = "FullBloom", CooldownScale = 0.5 },
		},
		Attacks = {
			RootEruption = {
				Kind = "Spokes",
				AssetFolder = "BlossomColossus",
				Damage = 26,
				TriggerRange = 22,
				-- Six lanes of roots from InnerRadius to Length studs out, two
				-- waves, the second turned half a gap.
				Spokes = 6,
				InnerRadius = 5,
				Length = 36,
				HitWidth = 4,
				RunSpeed = 70,
				Ticks = 2,
				TickInterval = 1,
				Windup = 1.2,
				Recovery = 2.2,
				Cooldown = 6,
				Knockback = { Force = 30, Up = 50, Stun = 0.6 },
				RootAsset = "RootCageSegment",
				TipAsset = "RootEruptionCluster",
				TipScale = 0.6,
				ArmRig = EnemyAttacksConfig.ArmRigs.UpperArms,
				DustColor = Color3.fromRGB(120, 80, 60),
				LeafColor = Color3.fromRGB(255, 170, 210),
			},
			RootCage = {
				Kind = "Cage",
				AssetFolder = "BlossomColossus",
				-- To whoever is on the ring as the walls burst up.
				Damage = 24,
				-- Round up to MaxTargets players between these many studs.
				MinDistance = 10,
				MaxDistance = 60,
				MaxTargets = 2,
				CageRadius = 8,
				Windup = 1.4,
				Recovery = 0.8,
				Cooldown = 9,
				Knockback = { Force = 30, Up = 30, Stun = 0.3 },
				SpikeAsset = "RootCageSegment",
				SpikeScale = 0.8,
			},
			PetalStorm = {
				Kind = "StrawBurst",
				AssetFolder = "BlossomColossus",
				-- Per blade, to everyone within Radius studs of where it lands.
				Damage = 14,
				Radius = 6,
				MaxDistance = 65,
				Windup = 1.6,
				Ticks = 8,
				TickInterval = 0.22,
				AimEvery = 2,
				AimJitter = 3,
				ScatterMin = 10,
				ScatterMax = 38,
				Recovery = 2.4,
				Cooldown = 7,
				Knockback = { Force = 25, Up = 20, Stun = 0.3 },
				ClumpAsset = "PetalA",
				ClumpScale = 1,
				ArmRig = EnemyAttacksConfig.ArmRigs.UpperArms,
				DustColor = Color3.fromRGB(255, 170, 210),
			},
			BlossomMark = {
				Kind = "Mark",
				-- To everyone within Radius of the marked player as it bursts.
				Damage = 34,
				Radius = 9,
				MaxDistance = 200,
				MaxTargets = 1,
				Windup = 3,
				Recovery = 0.8,
				Cooldown = 10,
				Weight = 0.8,
				Knockback = { Force = 35, Up = 35, Stun = 0.5 },
			},
			PetalTide = {
				Kind = "Sweep",
				Layout = "Walls",
				AssetFolder = "BlossomColossus",
				-- Three walls of petals 1.2s apart, each gap somewhere else.
				Damage = 30,
				Walls = { { Axis = "Length", At = 0 }, { Axis = "Length", At = 1.2 }, { Axis = "Length", At = 2.4 } },
				GapWidth = 10,
				Speed = 45,
				HitDepth = 6,
				Windup = 1.6,
				Recovery = 2.7,
				Cooldown = 15,
				Weight = 0.6,
				Knockback = { Force = 40, Up = 30, Stun = 0.5 },
				MoverAsset = "PetalWave",
				SprayAssets = { "PetalA", "PetalB" },
				SprayColor = Color3.fromRGB(255, 170, 210),
				SetOffSound = "Whoosh",
				ArmRig = EnemyAttacksConfig.ArmRigs.RightUpperArm,
			},
			RootLattice = {
				Kind = "Grid",
				Layout = "Lanes",
				AssetFolder = "BlossomColossus",
				-- Eight strips along the arena: roots burst from every one but one,
				-- three times, the safe one moving each time.
				Damage = 30,
				Columns = 8,
				Rows = 1,
				WaveTimes = { 0, 1.3, 2.5 },
				Warnings = { 1.3, 1.1, 0.9 },
				MaxSafeShift = 3,
				Windup = 1.4,
				Recovery = 3.6,
				Cooldown = 14,
				Weight = 0.6,
				Knockback = { Force = 25, Up = 45, Stun = 0.3 },
				SpikeAsset = "RootEruptionCluster",
				SpikeScale = 0.6,
				AssetSpacing = 11,
				DustColor = Color3.fromRGB(120, 80, 60),
			},
			CanopyShelter = {
				Kind = "Flood",
				Layout = "Ring",
				AssetFolder = "BlossomColossus",
				-- Petals rain everywhere for HoldTime but the ring under its canopy,
				-- SafeInner to SafeRadius studs from it: in reach of its blows.
				Damage = 14,
				SafeInner = 12,
				SafeRadius = 20,
				HoldTime = 3,
				Rehit = 1,
				Windup = 3,
				Recovery = 3.8,
				Cooldown = 16,
				Weight = 0.5,
				TelegraphColor = Color3.fromRGB(255, 90, 160),
				StrikeColor = Color3.fromRGB(255, 170, 210),
				StrikeBursts = 30,
				LingerBursts = 10,
			},
			-- Phase 2 (Phases): only started below half health.
			FullBloom = {
				Kind = "Enrage",
				AssetFolder = "BlossomColossus",
				AuraAsset = "PetalAura",
				Weight = 0,
				Invulnerable = true,
				Damage = 0,
				Windup = 1.4,
				Recovery = 1.6,
				Cooldown = 1,
				ArmRig = EnemyAttacksConfig.ArmRigs.UpperArms,
			},
		},
	}),
	-- Enchanted Mushroom Forest's boss (GDD boss 11): a mushroom beast that
	-- fills the arena with spores. Spore clouds, mushroom mines, a spore ring,
	-- charges that leave spores behind, a closing fog and a minefield path.
	-- Below half health a giant mushroom bursts up and rains spores.
	Moldmaw = lateBoss({
		Name = "Moldmaw",
		Model = "Moldmaw",
		MaxHealth = 9_180_000,
		Radius = 11,
		Phases = {
			{ HealthBelow = 0.5, Attack = "Overgrowth", CooldownScale = 0.8 },
		},
		Attacks = {
			SporeLob = {
				Kind = "MudBomb",
				AssetFolder = "Moldmaw",
				-- The splash; then a cloud PuddleRadius across for PuddleTime,
				-- hurting PuddleDamage every PuddleRehit seconds and slowing to
				-- SlowMultiplier.
				Damage = 22,
				Radius = 6,
				MinDistance = 15,
				MaxDistance = 80,
				MaxTargets = 3,
				AimJitter = 2,
				PuddleRadius = 6,
				PuddleTime = 5,
				PuddleDamage = 8,
				PuddleRehit = 1,
				SlowMultiplier = 0.8,
				Windup = 1.4,
				Recovery = 1,
				Cooldown = 7,
				Knockback = { Force = 25, Up = 25, Stun = 0.3 },
				ProjectileAsset = "SporeProjectile",
				PuddleAsset = "SporeCloud",
				ArmRig = EnemyAttacksConfig.ArmRigs.UpperArms,
			},
			MushroomMines = {
				Kind = "DropRain",
				AssetFolder = "Moldmaw",
				-- Mushrooms sprout under every player and scattered round, swell
				-- (PrimeTime) and pop, two waves.
				Sprout = true,
				Damage = 30,
				Radius = 6,
				MaxDistance = 200,
				MaxTargets = 4,
				ScatterCount = 3,
				AimJitter = 1.5,
				Windup = 2,
				FallTime = 1.5,
				Ticks = 2,
				TickInterval = 1.2,
				Recovery = 2,
				Cooldown = 9,
				Knockback = { Force = 30, Up = 40, Stun = 0.4 },
				DropAsset = "ExplodingMushroom",
				PrimeAsset = "PrimedExplodingMushroom",
				DropScale = 0.8,
				FallSound = "Slide",
				LandSound = "Explosion",
				BurstColor = Color3.fromRGB(150, 255, 120),
				CrumbleColor = Color3.fromRGB(150, 255, 120),
				DustColor = Color3.fromRGB(150, 255, 120),
			},
			SporeRoar = {
				Kind = "Quake",
				AssetFolder = "Moldmaw",
				Damage = 26,
				-- Above its Radius + StopDistance (14).
				TriggerRange = 24,
				StartRadius = 9,
				MaxRadius = 48,
				RingSpeed = 30,
				RingWidth = 4,
				Windup = 1.2,
				Ticks = 14,
				TickInterval = 0.1,
				Recovery = 1,
				Cooldown = 6,
				Knockback = { Force = 40, Up = 50, Stun = 0.6 },
				ArmRig = EnemyAttacksConfig.ArmRigs.UpperArms,
				JawOpen = 0,
				RingColor = Color3.fromRGB(120, 200, 110),
				RingMaterial = Enum.Material.Neon,
				DebrisAssets = { "SporeParticle" },
				DebrisScale = 1.5,
				DustColor = Color3.fromRGB(150, 235, 140),
				LandSound = "Boss Stomp",
			},
			FungalCharge = {
				Kind = "Charge",
				AssetFolder = "Moldmaw",
				-- Two charges; each leaves spores burning behind it for TrailTime.
				Damage = 30,
				MinDistance = 15,
				MaxDistance = 70,
				Overshoot = 10,
				HitWidth = 10,
				DashTime = 0.7,
				Dashes = 2,
				TurnTime = 0.7,
				Windup = 1,
				Recovery = 2.8,
				Cooldown = 8,
				Knockback = { Force = 50, Up = 30, Stun = 0.5 },
				TrailTime = 3,
				TrailWidth = 6,
				TrailDamage = 8,
				TrailRehit = 1,
				TrailAsset = "SporeCloud",
				TrailScale = 0.6,
				JawOpen = 0,
				DustColor = Color3.fromRGB(150, 235, 140),
			},
			SporeBloom = {
				Kind = "Flood",
				Layout = "Shrink",
				AssetFolder = "Moldmaw",
				-- Fog closes in from the edges over ShrinkTime to one circle of
				-- SafeRadius, then hurts outside it for HoldTime.
				Damage = 12,
				SafeRadius = 8,
				ShrinkTime = 3,
				HoldTime = 2,
				Rehit = 0.8,
				Windup = 3.5,
				Recovery = 2.8,
				Cooldown = 15,
				Weight = 0.6,
				-- Replaced by SporeBloomDecoy from phase 2.
				UntilPhase = 1,
				TelegraphColor = Color3.fromRGB(170, 90, 200),
				StrikeColor = Color3.fromRGB(170, 90, 200),
			},
			SporeBloomDecoy = {
				Kind = "Flood",
				Layout = "Shrink",
				AssetFolder = "Moldmaw",
				-- Phase 2's Spore Bloom: a second circle closes in too, a fake
				-- that turns red DecoyReveal seconds before the end.
				Damage = 12,
				SafeRadius = 8,
				ShrinkTime = 3,
				HoldTime = 2,
				Rehit = 0.8,
				Decoys = 1,
				DecoyDistance = 20,
				DecoyReveal = 1.1,
				Windup = 3.5,
				Recovery = 2.8,
				Cooldown = 15,
				Weight = 0.6,
				FromPhase = 1,
				TelegraphColor = Color3.fromRGB(170, 90, 200),
				StrikeColor = Color3.fromRGB(170, 90, 200),
			},
			Minefield = {
				Kind = "Grid",
				Layout = "Path",
				AssetFolder = "Moldmaw",
				-- Tiles about 17 by 17 studs: mushrooms burst everywhere but a
				-- winding path two tiles wide, twice, the path moving between.
				Damage = 32,
				Columns = 5,
				Rows = 8,
				PathWidth = 2,
				WaveTimes = { 0, 2 },
				Warnings = { 1.6, 1.4 },
				Windup = 1.8,
				Recovery = 3.1,
				Cooldown = 15,
				Weight = 0.6,
				Knockback = { Force = 25, Up = 45, Stun = 0.3 },
				SpikeAsset = "ExplodingMushroom",
				SpikeScale = 0.5,
				AssetSpacing = 9,
				DustColor = Color3.fromRGB(150, 235, 140),
			},
			SporeWave = {
				Kind = "Sweep",
				Layout = "Walls",
				AssetFolder = "Moldmaw",
				-- A wall of spores down the arena with a gap; the ground behind it
				-- stays foul for LingerTime but the gap's lane.
				Damage = 28,
				Walls = { { Axis = "Length", At = 0 } },
				GapWidth = 12,
				Speed = 40,
				HitDepth = 6,
				LingerTime = 3,
				LingerDamage = 8,
				LingerRehit = 1,
				Windup = 1.6,
				Recovery = 1,
				Cooldown = 14,
				Weight = 0.6,
				Knockback = { Force = 40, Up = 30, Stun = 0.5 },
				MoverAsset = "SporeWave",
				SprayAssets = { "SporeParticle" },
				SprayColor = Color3.fromRGB(150, 235, 140),
				LingerColor = Color3.fromRGB(170, 90, 200),
				SetOffSound = "Whoosh",
				ArmRig = EnemyAttacksConfig.ArmRigs.RightUpperArm,
			},
			-- Phase 2 (Phases): only started below half health.
			Overgrowth = {
				Kind = "Volcano",
				Weight = 0,
				Invulnerable = true,
				AssetFolder = "Moldmaw",
				-- Per spore bomb, to everyone within Radius studs of where it lands.
				Damage = 22,
				Radius = 5.5,
				VolcanoRadius = 10,
				DropInterval = 0.55,
				FlightTime = 1.4,
				WarnTime = 1,
				AimEvery = 3,
				AimJitter = 2,
				Windup = 0.9,
				Recovery = 2.8,
				Cooldown = 1,
				Knockback = { Force = 35, Up = 30, Stun = 0.4 },
				-- A giant mushroom bursting up in the middle, spitting spore bombs.
				VolcanoAsset = "GiantMushroom",
				BlobAsset = "SporeProjectile",
				BlobScale = 0.7,
				SplashAsset = "ExplodingMushroom",
				SplashScale = 0.6,
				DebrisAssets = { "SporeParticle" },
				DebrisScale = 1.5,
				LavaColor = Color3.fromRGB(150, 235, 140),
				DustColor = Color3.fromRGB(120, 200, 110),
				ArmRig = EnemyAttacksConfig.ArmRigs.UpperArms,
			},
		},
	}),
	-- Stormpeak Highlands' boss (GDD boss 12, the last): a storm giant with
	-- lightning horns. It tests everything: lightning on every player, charges
	-- that leave live trails, a ring to jump, a chain that punishes grouping,
	-- a floor to jump on a beat, lanes and crossing walls. Below half health a
	-- line of lightning sweeps round it for the rest of the fight.
	ThunderColossus = lateBoss({
		Name = "Thunder Colossus",
		Model = "ThunderColossus",
		MaxHealth = 22_950_000,
		Radius = 9.5,
		Phases = {
			{ HealthBelow = 0.5, Attack = "EyeOfTheStorm", CooldownScale = 0.8 },
		},
		Attacks = {
			LightningStrikes = {
				Kind = "DropRain",
				AssetFolder = "ThunderColossus",
				-- A spark falls on every player (and a few spots) and lightning
				-- strikes where it lands, three waves.
				Damage = 28,
				Radius = 5,
				MaxDistance = 200,
				MaxTargets = 4,
				ScatterCount = 2,
				AimJitter = 1,
				Windup = 1.8,
				FallTime = 1,
				DropHeight = 30,
				Ticks = 3,
				TickInterval = 0.8,
				Recovery = 2.4,
				Cooldown = 7,
				Knockback = { Force = 30, Up = 30, Stun = 0.4 },
				DropAsset = "ImpactSpark_1",
				DropScale = 1.5,
				LandAsset = "LightningStrike",
				LandScale = 0.7,
				StandTime = 0.4,
				FallSound = "Whoosh",
				LandSound = "Explosion",
				CrumbleColor = Color3.fromRGB(255, 240, 120),
				DustColor = Color3.fromRGB(255, 240, 120),
			},
			StaticCharge = {
				Kind = "Charge",
				AssetFolder = "ThunderColossus",
				-- Three charges; each leaves a live trail for TrailTime.
				Damage = 30,
				MinDistance = 15,
				MaxDistance = 75,
				Overshoot = 10,
				HitWidth = 9,
				DashTime = 0.6,
				Dashes = 3,
				TurnTime = 0.6,
				Windup = 1,
				Recovery = 3.7,
				Cooldown = 9,
				Knockback = { Force = 50, Up = 30, Stun = 0.5 },
				TrailTime = 4,
				TrailWidth = 5,
				TrailDamage = 10,
				TrailRehit = 0.8,
				TrailAsset = "ElectricTrailSegment",
				TrailScale = 0.7,
				JawOpen = 0,
				DustColor = Color3.fromRGB(255, 240, 120),
			},
			ThunderClap = {
				Kind = "Quake",
				AssetFolder = "ThunderColossus",
				Damage = 28,
				TriggerRange = 22,
				StartRadius = 8,
				MaxRadius = 50,
				RingSpeed = 34,
				RingWidth = 4,
				Windup = 1,
				Ticks = 13,
				TickInterval = 0.1,
				Recovery = 1,
				Cooldown = 6,
				Knockback = { Force = 40, Up = 50, Stun = 0.6 },
				ArmRig = EnemyAttacksConfig.ArmRigs.UpperArms,
				JawOpen = 0,
				RingColor = Color3.fromRGB(255, 240, 120),
				RingMaterial = Enum.Material.Neon,
				DebrisAssets = { "ImpactSpark_1", "ImpactSpark_2", "ImpactSpark_3" },
				DustColor = Color3.fromRGB(255, 240, 160),
				LandSound = "Boss Stomp",
			},
			ChainLightning = {
				Kind = "Mark",
				AssetFolder = "ThunderColossus",
				-- To everyone within Radius of the marked player as it strikes.
				Damage = 34,
				Radius = 12,
				MaxDistance = 200,
				MaxTargets = 1,
				Windup = 2.2,
				LockTime = 0.7,
				Recovery = 0.8,
				Cooldown = 10,
				Knockback = { Force = 35, Up = 35, Stun = 0.5 },
				StrikeStyle = "Bolt",
				BoltAsset = "LightningStrike",
				TelegraphColor = Color3.fromRGB(255, 230, 80),
			},
			StaticFloor = {
				Kind = "Grid",
				Layout = "All",
				AssetFolder = "ThunderColossus",
				-- The whole floor crackles on a beat: jump each pulse.
				Damage = 20,
				Dodge = "Airborne",
				Columns = 1,
				Rows = 1,
				WaveTimes = { 0, 0.8, 1.6 },
				Warnings = 0.8,
				ShowSafe = false,
				Windup = 1.2,
				Recovery = 2.7,
				Cooldown = 13,
				Weight = 0.6,
				-- Replaced by StaticStorm from phase 2.
				UntilPhase = 1,
				Knockback = { Force = 20, Up = 30, Stun = 0.3 },
				StrikeStyle = "Bolt",
				BoltAsset = "LightningStrike",
				BoltScale = 0.5,
				AssetSpacing = 14,
				MaxAssetsPerWave = 20,
				TelegraphColor = Color3.fromRGB(255, 230, 80),
			},
			StaticStorm = {
				Kind = "Grid",
				Layout = "All",
				AssetFolder = "ThunderColossus",
				-- Phase 2's Static Floor: four pulses, quicker.
				Damage = 20,
				Dodge = "Airborne",
				Columns = 1,
				Rows = 1,
				WaveTimes = { 0, 0.7, 1.4, 2.1 },
				Warnings = 0.7,
				ShowSafe = false,
				Windup = 1.1,
				Recovery = 3.2,
				Cooldown = 13,
				Weight = 0.6,
				FromPhase = 1,
				Knockback = { Force = 20, Up = 30, Stun = 0.3 },
				StrikeStyle = "Bolt",
				BoltAsset = "LightningStrike",
				BoltScale = 0.5,
				AssetSpacing = 14,
				MaxAssetsPerWave = 20,
				TelegraphColor = Color3.fromRGB(255, 230, 80),
			},
			StormLanes = {
				Kind = "Grid",
				Layout = "Lanes",
				AssetFolder = "ThunderColossus",
				-- Six strips along the arena: lightning hits all but one, four
				-- times, the warning shorter each time.
				Damage = 30,
				Columns = 6,
				Rows = 1,
				WaveTimes = { 0, 1.2, 2.2, 3 },
				Warnings = { 1.2, 1, 0.8, 0.6 },
				Windup = 1.4,
				Recovery = 4.1,
				Cooldown = 15,
				Weight = 0.6,
				Knockback = { Force = 25, Up = 40, Stun = 0.3 },
				StrikeStyle = "Bolt",
				BoltAsset = "LightningStrike",
				BoltScale = 0.6,
				AssetSpacing = 12,
				MaxAssetsPerWave = 30,
				TelegraphColor = Color3.fromRGB(255, 230, 80),
			},
			Crossfire = {
				Kind = "Sweep",
				Layout = "Walls",
				AssetFolder = "ThunderColossus",
				-- Two walls of lightning at once, one down the arena and one
				-- across it: only where their gaps cross is safe.
				Damage = 30,
				Walls = { { Axis = "Length", At = 0 }, { Axis = "Width", At = 0 } },
				GapWidth = 12,
				Speed = 45,
				HitDepth = 5,
				Windup = 1.6,
				Recovery = 1,
				Cooldown = 15,
				Weight = 0.6,
				Knockback = { Force = 40, Up = 30, Stun = 0.5 },
				MoverAsset = "LightningStrike",
				MoverScale = 0.6,
				SprayAssets = { "ImpactSpark_1", "ImpactSpark_2" },
				SprayColor = Color3.fromRGB(255, 240, 120),
				SetOffSound = "Whoosh",
				ArmRig = EnemyAttacksConfig.ArmRigs.RightUpperArm,
			},
			-- Phase 2 (Phases): only started below half health.
			EyeOfTheStorm = {
				Kind = "Rotor",
				Weight = 0,
				Invulnerable = true,
				AssetFolder = "ThunderColossus",
				-- Lines lines of lightning turning round it at Speed degrees a
				-- second, InnerRadius to Length studs out, electrifying TrailAngle
				-- degrees behind each: Damage every Rehit seconds.
				Damage = 14,
				Lines = 2,
				InnerRadius = 8,
				Length = 45,
				Speed = 28,
				TrailAngle = 24,
				Rehit = 0.8,
				Windup = 1.2,
				Recovery = 1,
				Cooldown = 1,
				SegmentAsset = "ElectricTrailSegment",
				SegmentScale = 0.8,
				BoltAsset = "LightningStrike",
				BoltScale = 0.6,
			},
		},
	}),

	-- The world boss Cagebreaker (WorldBossConfig.Bosses.Cagebreaker). It
	-- drops into its arena (Entrance), and fights with four attacks: Cage
	-- Smash up close (two to five slams in a row, more as it weakens, each
	-- sending a ring to jump), Ground Smash right next to it (one slam that
	-- throws and stuns, no ring), Feeding Frenzy at range (a feed sack that
	-- bursts into minions) and Cage Shower at any range (cages rain down and
	-- lock in whoever they land on, until someone picks the lock). Health is
	-- for one player; WorldBossConfig raises it per player in the fight.
	Cagebreaker = {
		Name = "Cagebreaker",
		Model = "Cagebreaker",
		IdleAnimation = "CagebreakerIdle",
		WalkAnimation = "CagebreakerWalk",
		-- Its walk cycle was made for this speed.
		WalkAnimationSpeed = 2.5,
		MaxHealth = 15_000,
		WalkSpeed = BOSS_WALK_SPEED,
		StopDistance = 3,
		Separation = 10,
		-- About half its 21-stud width.
		Radius = 10,
		KnockbackTaken = 0,
		AttackGap = 1,
		Attacks = {
			-- Falls into the arena during the intro cutscene (never picked).
			Entrance = {
				Kind = "Entrance",
				Weight = 0,
				Invulnerable = true,
				AssetFolder = "Cagebreaker",
				-- The fall, then standing through its slam-roar (CageSmash plays
				-- RoarAt after landing: 0.6 + its 2.2s).
				Windup = 1.6,
				Recovery = 3,
				Cooldown = 0,
				RoarAnimation = "CagebreakerCageSmash",
				Damage = 0,
				Radius = 18,
				Knockback = { Force = 45, Up = 30, Stun = 0.6 },
			},
			-- Two slams above 75% health, then 3, 4 and 5 below 75, 50 and 25%.
			CageSmash = {
				Kind = "Quake",
				-- The cage hits the ground 1.05s in (its "Impact" marker).
				SlamAnimation = "CagebreakerCageSmash",
				ArmRig = EnemyAttacksConfig.ArmRigs.UpperArms,
				AssetFolder = "Cagebreaker",
				DebrisAssets = { "Rubble_A", "Rubble_B", "Rubble_C" },
				-- Once per player each ring passes while they're on the ground.
				Damage = 20,
				TriggerRange = 30,
				StartRadius = 7,
				MaxRadius = 55,
				RingSpeed = 26,
				RingWidth = 4,
				RingColor = Color3.fromRGB(120, 110, 100),
				Windup = 1.05,
				-- Seconds between one slam landing and the next.
				SlamInterval = 1.3,
				SlamsByHealth = {
					{ Below = 1.01, Slams = 2 },
					{ Below = 0.75, Slams = 3 },
					{ Below = 0.5, Slams = 4 },
					{ Below = 0.25, Slams = 5 },
				},
				-- Only time one slam's ring ((55 - 7) / 26 = 1.85s); each extra
				-- slam adds its SlamInterval to the attack.
				Ticks = 19,
				TickInterval = 0.1,
				Recovery = 1.2,
				Cooldown = 9,
				Knockback = { Force = 40, Up = 50, Stun = 0.6 },
			},
			-- One slam right beside it: no ring, it just throws and stuns.
			GroundSmash = {
				Kind = "Roar",
				RoarAnimation = "CagebreakerCageSmash",
				Damage = 25,
				TriggerRange = 16,
				Radius = 16,
				Windup = 1.05,
				Recovery = 1.3,
				Cooldown = 5,
				Knockback = { Force = 55, Up = 30, Stun = 1.2 },
				RoarSound = "GroundSmash",
				RoarShake = 1.1,
				RingColor = Color3.fromRGB(150, 130, 110),
				DustColor = Color3.fromRGB(150, 130, 110),
			},
			-- A feed sack thrown at someone further off; it bursts into minions.
			FeedingFrenzy = {
				Kind = "SackThrow",
				-- Grabs the sack 0.25s in, lets go at 0.98s ("Grab"/"Release").
				ThrowAnimation = "CagebreakerFoodThrow",
				AssetFolder = "Cagebreaker",
				Damage = 15,
				Radius = 7,
				MinDistance = 12,
				MaxDistance = 90,
				-- The sack lands at Windup.
				Windup = 1.7,
				Recovery = 0.6,
				Cooldown = 12,
				SummonType = "CagebreakerMinion",
				SummonCount = 4,
				SummonRadius = 8,
				-- No throw while this many minions are still up.
				MaxAlive = 8,
				Knockback = { Force = 35, Up = 25, Stun = 0.4 },
			},
			-- Cages rain on everyone (and around them) in three waves; one that
			-- lands on a player locks them in (TrapService) until it's picked.
			CageShower = {
				Kind = "DropRain",
				ArmRig = EnemyAttacksConfig.ArmRigs.UpperArms,
				AssetFolder = "Cagebreaker",
				DropAsset = "FallingCage",
				Damage = 10,
				Radius = 4.5,
				MaxDistance = 250,
				MaxTargets = 8,
				AimJitter = 3,
				ScatterCount = 6,
				Windup = 2,
				Ticks = 3,
				TickInterval = 1.2,
				-- A cage that missed stands a moment, then breaks apart.
				StandTime = 0.8,
				Trap = { Asset = "PlayerCage", Lock = "PlayerCage" },
				-- Its waves (2.4s), lowering its arms and the drawing delay.
				Recovery = 3.2,
				Cooldown = 18,
				FallSound = "Whoosh",
				LandSound = "GroundSmash",
				CrumbleSound = "Cage/Break",
				CrumbleColor = Color3.fromRGB(110, 110, 115),
				DustColor = Color3.fromRGB(150, 130, 110),
			},
		},
	},
	-- The Cagebreaker's minions, out of its feed sacks: R6 zombies that walk,
	-- punch and pounce like the area zombies.
	CagebreakerMinion = areaZombie("Cage Minion", "CagebreakerMinion", 400, {
		Attacks = { Pounce = Specials.Pounce() },
	}),
} :: { [string]: Enemy }

-- Stage II of a biome fights a tougher version of its zombies: the same zombie
-- (name, model, health) with one more special attack on top of its own. Each
-- becomes its own entry, `<Type>II` (EnemiesConfig.StageTwo gives the id),
-- which AreasConfig's stage II waves use. Pick a special the zombie lacks.
local STAGE_TWO_EXTRAS: { [string]: { [string]: () -> Attack } } = {
	FieldZombie = { Pounce = Specials.Pounce },
	SmallFieldZombie = { LineLunge = Specials.LineLunge },
	MarshZombie = { Pounce = Specials.Pounce },
	SmallMarshZombie = { LineLunge = Specials.LineLunge },
	Mummy = { Grab = Specials.Grab },
	FeralVineZombie = { LineLunge = Specials.LineLunge },
	FrozenWalker = { Grab = Specials.Grab },
	MagmaGhoul = { Burrow = Specials.Burrow },
	DrownedSailor = { Pounce = Specials.Pounce },
	Skeleton = { LineLunge = Specials.LineLunge },
	CosmicZombie = { Howl = Specials.Howl },
	BlossomZombie = { Pounce = Specials.Pounce },
	MushroomZombie = { Burrow = Specials.Burrow },
	StormZombie = { Grab = Specials.Grab },
}

local function stageTwoId(enemyType: string): string
	return enemyType .. "II"
end

for baseId, extras in STAGE_TWO_EXTRAS do
	local base = EnemiesConfig.Items[baseId]
	if not base then
		error(`EnemiesConfig STAGE_TWO_EXTRAS: "{baseId}" isn't an enemy`)
	end
	local variant = table.clone(base)
	local attacks = table.clone(base.Attacks :: { [string]: Attack })
	for name, make in extras do
		if attacks[name] then
			error(`EnemiesConfig STAGE_TWO_EXTRAS.{baseId}: it already has {name}`)
		end
		attacks[name] = make()
	end
	variant.Attacks = attacks
	EnemiesConfig.Items[stageTwoId(baseId)] = variant
end

-- The enemy a stage II wave uses for `enemyType`: its tougher version if it
-- has one, else itself (exploders).
function EnemiesConfig.StageTwo(enemyType: string): string
	local id = stageTwoId(enemyType)
	return if EnemiesConfig.Items[id] then id else enemyType
end

-- Seconds from an attack's first hit to its last (0 for a single hit).
function EnemiesConfig.HitWindow(attack: Attack): number
	return ((attack.Ticks or 1) - 1) * (attack.TickInterval or 0)
end

-- Server time an attack whose first hit lands at `landsAt` ends: its
-- Recovery, or its last tick if that's later. A plan can add ExtraTime (more
-- slams in a row than one, a Quake's SlamsByHealth).
function EnemiesConfig.AttackEnd(attack: Attack, landsAt: number, plan: any?): number
	local extra = if typeof(plan) == "table" and typeof(plan.ExtraTime) == "number" then plan.ExtraTime else 0
	return landsAt + extra + math.max(attack.Recovery or 0, EnemiesConfig.HitWindow(attack))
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
