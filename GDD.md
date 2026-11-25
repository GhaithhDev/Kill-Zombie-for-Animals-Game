# Kill Zombies for Animals — GDD

Last updated 2026-10-04. Shared copy for comments: [Claude Doc](https://claude.ai/code/artifact/5a896ed2-231d-4e2b-b573-4c1e227b065d).
Web page version: [GDD artifact](https://claude.ai/artifact/CBS6we6UqqAYJnAYeeM4Pe).
This is the plan, not the current state: CLAUDE.md describes what is built.

## Overview

Kill Zombies for Animals is a Roblox incremental simulator. Players kill zombies in 10 themed areas, beat a boss to win an animal from a reward cage, and place animals in their base to earn Cash for better weapons. This GDD covers the 12 bosses, their 36 attacks (30 unique) and the 20-weapon ladder. Regular zombies are left for a later pass.

**Pillars**

- **Simple:** one button, auto-targeting, and a goal you can read at a glance (the next weapon, the next area).
- **Juicy:** every hit, kill and clear has to feel great, with hit-stop, flings, orbs, reveals and camera work.
- **Zombies vs animals:** the enemies are always undead and the rewards are always animals that need saving, so the two never blur.
- **Readable danger:** every boss attack is telegraphed on the ground or the body and has a clear counter.

**Core loop**

1. Enter an area and clear its waves of zombies, then its boss.
2. Pick 1 of 3 cages and get an animal (rarity and size are rolled).
3. Place the animal in your base; it earns Cash every second.
4. Spend Cash on the next weapon in the ladder.
5. Clearing an area unlocks the next one, with a stronger boss and better animals.

The zombie horde changes with each area: mummies in the desert, frozen walkers in the snow, drowned sailors in the ocean, skeletons in the ancient lands. Every area looks new while the faction and the hook stay the same.

## World

There are 10 areas, unlocked in order: the 8 already in AreasConfig.Order plus 2 new ones at the end (Toxic Wastes and Necropolis). Each area has its own kind of undead, one final boss, and unlocks 2 weapons on the ladder.

| # | Area (id) | Undead theme | Boss | Weapons it unlocks | Animal rarities |
| --- | --- | --- | --- | --- | --- |
| 1 | Green Fields (GreenFields) | Classic zombies | Zombie Brute | Sword, Katana | Common – Rare |
| 2 | Wet Lands (WetLands) | Bog and bloated zombies | Bog Bloater | Greatsword, Pistol, Submachine Gun | Rare – Legendary |
| 3 | Sand Lands (SandLands) | Mummies | Pharaoh Mummy | Rifle, Shotgun | Epic – Cosmic |
| 4 | Wild Woods (WildWoods) | Feral, vine-covered zombies | Thornstalker | Minigun, Sniper Rifle | Mythic – Secret |
| 5 | Frozen Lands (FrozenLands) | Frozen walkers | Undead Yeti | War Hammer, Dual Pistols, Freeze Gun | Mythic – Secret |
| 6 | Lava Lands (LavaLands) | Magma ghouls | Molten Colossus | Grenade Launcher, Flamethrower | Mythic – Secret |
| 7 | Ocean Depths (OceanDepths) | Drowned sailors | Sunken Captain (replaced Rotfin) | Scythe, Harpoon Gun | Mythic – Eternal |
| 8 | Ancient Lands (AncientLands) | Skeletons | Fossil Warden (replaced Bone Rex) | Rocket Launcher, Laser Rifle | Mythic – Eternal |
| 9 | Toxic Wastes (new) | Radioactive mutants | Toxic Abomination | Tesla Gun, Plasma Cannon | No animals yet |
| 10 | Necropolis (new, final) | The Zombie King's court | The Zombie King | Soul Reaper, Apocalypse Minigun | No animals yet |

Areas 9 and 10 need a box part, waves, and about 6 animals each (with a Secret and an Eternal) before they can ship.

The 2 world bosses, Zombie Titan and Bone Dragon, take turns in the world boss arena. Anyone can join with the Join button, whatever areas they have unlocked.

## Bosses

There are 12 bosses: one at the end of each area's last wave, and 2 that take turns in the world boss arena. Each has 3 attacks. Later bosses mix attacks that cover each other: one punishes standing close, one punishes standing still, one punishes grouping up.

Shared rules for every boss:

- **Health is set by time to kill, not a fixed number.** A solo player holding the area's first weapon should take about 45 s on boss 1, rising to about 120 s on boss 10. Party scaling stays as it is (+50% per extra member inside).
- **Enrage below 50% health:** attack cooldowns ×0.75 and a red glow, so the fight speeds up at the end. Bosses 1–3 skip it.
- **Every attack is telegraphed** (a ground shape, a wind-up glow or a body pose) for at least 0.6 s on bosses 1–4 and 0.45 s later on.

### 1. Zombie Brute (Green Fields)

A hulking classic zombie in torn overalls; the model already exists. This boss teaches dodging. Every attack is slow and loud.

- **Brute Lunge:** leans back, then lunges. Step back.
- **Jump Smash:** leaps at a player and lands on a red circle. Leave the circle.
- **Ground Pound:** both fists into the ground, with a big circle around itself. Run out.

### 2. Bog Bloater (Wet Lands)

**Built:** `EnemiesConfig.BogBloater` (kinds Lob, Cone and JumpSmash), with a placeholder model.

A swollen, green, dripping zombie with frogs stuck to it. This boss teaches ranged dodging and facing.

- **Acid Spit:** lobs a glob at where a player stands. Move off the landing circle.
- **Bile Breath:** vomits a cone in front of it. Get behind it or to the side.
- **Belly Flop:** a heavy Jump Smash with a bigger circle and a slower wind-up (shared with Jump Smash).

### 3. Pharaoh Mummy (Sand Lands)

A tall, bandaged mummy-king with a gold mask and a staff. This boss teaches movement under pressure.

- **Bandage Lash:** a long, thin line shoots out of its arm; the first player it reaches is wrapped and yanked in close. Sidestep.
- **Sand Eruption** (replaced Sandstorm Vortex): it slams its fists down and sand spikes burst up in a pattern of pie slices round it, in two waves. Stand in a slice that isn't about to go, then step into one that just did.
- **Sarcophagus Rain:** a coffin drops on every player, three waves in a row; each stands as an obstacle for a few seconds, then crumbles. Keep moving.

### 4. Thornstalker (Wild Woods)

A hulking, antlered forest creature in bark armour, wrapped in leafy vines (replaced the Zombie Bigfoot). This boss teaches reading lanes and distances.

- **Bramble Spokes** (replaced Tree Slam), up close: it stomps and thorny roots burst along six lanes running out from it like spokes, then a second wave turned half a gap. Step into a gap, then into where the first lanes were.
- **Antler Rampage** (the Rampage Charge), mid range: it lowers its antlers, a lane lights up and it charges down it, knocking players flying; it skids, re-aims at the nearest player and charges twice more. Leave each lane.
- **Rolling Log** (replaced Boulder Throw), far out: it rips a log out of the ground, holds it overhead and bowls it down a lane to the edge of the area. Sidestep the lane or jump the log.

### 5. Undead Yeti (Frozen Lands)

**Built:** `EnemiesConfig.UndeadYeti` (kinds Quake, Spokes in its fan layout and RollingLog). A hulking white yeti with ice crystals on its back (replaced Frost Nova, Icicle Rain and Freezing Breath). This boss teaches reading lanes at every range.

- **Frost Stomp** (the Swamp Quake in ice), up close: it rears up on one leg and stomps; a ring of ice rolls out with ice chunks flying. Jump it as it reaches you.
- **Crystal Lanes**, mid range: it hammers its fists into the ground and three lanes of ice crystals race out in a fan at a player. Step out of the fan or into a gap between lanes.
- **Ice Boulder** (the Rolling Log with a boulder), far out: it rips an ice boulder out of the ground, holds it overhead and bowls it down a lane to the edge of the area. Sidestep the lane or jump the boulder.

### 6. Molten Colossus (Lava Lands)

**Built:** `EnemiesConfig.MoltenColossus` (kinds Quake, Spokes, Blast and Volcano, with a phase 2). A zombie giant of cooling rock with lava in its cracks and a glowing core in its chest. This boss is about reading the ground while the arena turns against you.

- **Magma Quake** (the Swamp Quake in lava), up close: both fists slam down and a ring of lava rolls out. Jump it.
- **Explosive Lanes** (the Crystal Lanes with explosions), mid range: three lanes fan out at a player and explosions go off along them one after another. Step out of the fan or into a gap.
- **Core Blast**, far out: its core swells and glows while a wide strip fills toward a player, then it fires a blast down the strip. Step out before it fires.
- **Magma Fissure**, at any range: a crack races from it toward each player, and the strip keeps burning for 3 s. Sidestep, then don't walk back across it.
- **Phase 2, the Volcano** (below half health): it slams the ground and a volcano rises in the middle of the area while the camera watches. Until it dies, the volcano rains lava on random spots (some on players), each lit red a second before it lands, and stands as a wall to walk around. Dodge the boss and the lava at once.

### 7. Sunken Captain (Ocean Depths)

**Built:** `EnemiesConfig.SunkenCaptain` (kinds Lash, Sweep, Quake and Enrage, with a phase 2). A drowned pirate captain, replacing Rotfin. This boss sweeps the whole area, so where you stand matters more than how close you are.

- **Anchor Hook** (the Bandage Lash with an anchor on a chain), mid range: it swings an anchor back and hurls it down a lit line; the player it catches is dragged in. Sidestep the line.
- **Pirate Ships**, at any range: it raises a hand and three placeholder ships sail across the area's width side by side, one after another, each from a random side, along lit lanes centred on a player. Leave the band, or step into a lane whose ship has passed.
- **Tidal Wave**, at any range: a wall of water sweeps the length of the area with one gap, lit green. Get to the gap.
- **Whirlpool** (the Swamp Quake in water), up close: water swirls round it and drags nearby players in, then it slams and a ring of water rolls out. Walk out against the pull, then jump the ring.
- **Phase 2, Enrage** (below half health): it looks up at the sky and roars while the camera watches from below, and a red haze rises off it for the rest of the fight. From then on it rests far less between attacks (its 2 s gap becomes 0.7 s, and its cooldowns shrink the same).

### 8. Fossil Warden (Ancient Lands)

**Built:** `EnemiesConfig.FossilWarden` (kinds Roar, FenceLine, DropRain, Spokes and Temple, with a phase 2). A fossil golem of bone and stone, replacing Bone Rex. This boss reshapes the arena with walls you have to read.

- **Ancient Roar**, up close: it rears back and roars; everyone nearby is thrown away and stunned for 1 s, without damage. It sets up the next attack.
- **Pillar Row** (the Pitchfork Fence with stone pillars), mid range: it punches the ground and a row of pillars bursts up toward a player, standing as walls for 5 s.
- **Ruin Collapse** (Sarcophagus Rain with scattered drops), at any range: chunks of ruin fall on every player and on random spots, and leave rubble piles that block the way for 5 s.
- **Bone Spokes** (Bramble Spokes in bone), up close: bones burst along six lanes round it, in two waves. Stand in a gap.
- **Phase 2, Crumbling Temple** (below half health): it slams the ground and a ring of pillars rises round the edge of the area while the camera watches from above. Every few seconds a pillar topples inward along a lit lane (some at players), lies as a wall, crumbles, and is rebuilt.

### 9. Toxic Abomination (Toxic Wastes)

A mass of fused mutant zombies dripping radioactive green. This boss crowds the arena.

- **Radiation Pulse:** 3 rings pulse out from it on a beat. Step through the gaps between pulses.
- **Sludge Trail:** walks fast and leaves puddles that hurt over time for 6 s. Don't fight in the puddles.
- **Mutant Brood:** spawns 4 small mutant zombies. Kill them or kite them.

### 10. The Zombie King (Necropolis)

The final boss: a crowned, robed zombie king on a bone throne that he leaves at the start of the fight. This boss tests everything.

- **Bone Spikes:** a circle under every player, then spikes erupt. Move.
- **Necro Beam:** a beam that rotates slowly around him. Keep running ahead of it.
- **Death Mark:** marks one player; after 3 s it explodes around them. The marked player runs away from the team.

### W1. Zombie Titan (world boss)

The current world boss: a giant zombie fought by everyone in the arena.

- **Titan Swipe:** a wide arc in front of it (the current Swipe).
- **Titan Slam:** a giant circle around itself (the current Slam; shared with Ground Pound).
- **Soul Drain:** green tethers latch onto every player within 25 studs, draining health and healing it. Leave the tether's range.

### W2. Bone Dragon (world boss)

An undead dragon that circles the arena and lands to fight.

- **Plague Breath:** a huge cone of green breath (shared with Bile Breath).
- **Dive Bomb:** flies along a lit lane and crashes through it (shared with Rampage Charge).
- **Wing Gust:** one wing beat blows everyone out toward the arena's edge. Walk against it, then come back to fight.

## Attack library

The 12 bosses have 36 attack slots: 30 unique attacks plus 6 shared slots, above the 25 required. A shared slot reuses another attack's behaviour with its own look, sound and numbers.

| # | Attack | What it does | Telegraph | Counter | Kind | Used by |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | Brute Lunge | Short lunge at the nearest player | Leans back, red glow | Step back | Lunge (exists) | Zombie Brute |
| 2 | Jump Smash | Leaps at a player, hits a circle on landing | Circle fills on the ground | Leave the circle | JumpSmash (exists) | Zombie Brute; Bog Bloater (Belly Flop) |
| 3 | Ground Pound | Hits a big circle around itself | Circle around the boss | Run out | Zone (Self) | Zombie Brute; Zombie Titan (Titan Slam) |
| 4 | Acid Spit | Lobs a glob at a player's spot | Landing circle | Move off it | Lob | Bog Bloater |
| 5 | Bile Breath | Cone in front | Cone on the ground | Go behind or to the side | Cone | Bog Bloater; Bone Dragon (Plague Breath) |
| 6 | Bandage Lash | Long, thin, fast line | Thin line | Sidestep | Line | Pharaoh Mummy |
| 7 | Sand Eruption | Spikes burst up in pie slices round it, two waves | Slices light up in turn | Stand in a quiet slice | Eruption (built) | Pharaoh Mummy |
| 8 | Sarcophagus Rain | A drop on every player at once | Circle under each player | Keep moving | Zone (Targets) | Pharaoh Mummy |
| 9 | Rampage Charge | Dashes through a lane with knockback, re-aiming between dashes | Lit lane | Leave the lane | Charge (built, Dashes) | Swampjaw (Gator Lunge, ×1); Thornstalker (Antler Rampage, ×3); Bone Dragon (Dive Bomb) |
| 10 | Rolling Log | A log rolls down a lane to the edge of the area | Log overhead, lit lane | Sidestep or jump it | RollingLog (built) | Thornstalker; Undead Yeti (Ice Boulder) |
| 10b | Bramble Spokes | Roots burst along lanes radiating from it, two waves | Lanes light up | Stand in a gap | Spokes (built) | Thornstalker |
| 11 | Frost Stomp | Ring shockwave rolls out from a stomp | Circle of its reach | Jump the ring | Quake (built) | Swampjaw (Swamp Quake); Undead Yeti; Molten Colossus (Magma Quake) |
| 12 | Crystal Lanes | Three lanes of crystals race out in a fan at a player | Lanes light up | Leave the fan or stand in a gap | Spokes (built, fan) | Undead Yeti |
| 14 | Magma Fissure | Crack races toward each player, then burns 3 s | Lit lane per player | Sidestep, stay off it | Spokes (built, Targets, BurnTime) | Molten Colossus |
| 15 | Core Blast | Wide blast down a lane from its core | Core glows, strip fills | Leave the strip | Blast (built) | Molten Colossus |
| 16 | Volcano (phase 2) | Volcano rains lava on random spots for the rest of the fight | Red circle 1 s before each lands | Keep moving | Volcano (built, Persistent) | Molten Colossus |
| 16b | Explosive Lanes | Explosions race along three lanes fanned at a player | Lanes light up | Leave the fan or stand in a gap | Spokes (built, Fan, Explode) | Molten Colossus |
| 17 | Pirate Ships | Three ships cross the area's width in lanes, one after another | Lanes light up | Leave the band or step behind a passed ship | Sweep (built, Lanes) | Sunken Captain |
| 18 | Tidal Wave | A wall sweeps the area with one gap | Wall's lane plus the gap in green | Get to the gap | Sweep (built, Wall) | Sunken Captain |
| 18b | Whirlpool | Drags players in, then a ring rolls out | Swirl and its reach | Walk out, jump the ring | Quake (built, PullRadius) | Sunken Captain |
| 18c | Anchor Hook | An anchor down a line catches and drags one player | Thin line | Sidestep | Lash (built) | Sunken Captain |
| 18d | Enrage (phase 2) | Rages and attacks more often for the rest of the fight | Looks up and roars, red haze | Nothing to dodge | Enrage (built, Persistent; Phases CooldownScale) | Sunken Captain |
| 19 | Ancient Roar | Pushes away and stuns 1 s, no damage | Rears back, circle of its reach | Stay out of range | Roar (built) | Fossil Warden |
| 20 | Pillar Row | Pillars burst up in a row toward a player and stand as walls | Lit strip | Leave the strip | FenceLine (built, pillars) | Fossil Warden |
| 21 | Ruin Collapse | Ruins fall on players and scattered spots, rubble blocks the way | Circles | Keep moving | DropRain (built, ScatterCount, LandAsset) | Fossil Warden |
| 21b | Bone Spokes | Bones burst along six lanes round it, two waves | Lanes light up | Stand in a gap | Spokes (built) | Fossil Warden |
| 21c | Crumbling Temple (phase 2) | A ring of pillars; one topples inward every few seconds for the rest of the fight | Lit lane, the pillar shudders | Leave the lane | Temple (built, Persistent) | Fossil Warden |
| 22 | Radiation Pulse | 3 rings on a beat | Pulsing green rings | Step through the gaps | Ring (×3) | Toxic Abomination |
| 23 | Sludge Trail | Fast walk leaving damaging puddles for 6 s | The puddles themselves | Stay off them | Hazard | Toxic Abomination |
| 24 | Mutant Brood | Spawns 4 small mutants | Body bulges, then bursts | Kill or kite them | Summon | Toxic Abomination |
| 25 | Bone Spikes | Spikes erupt under every player | Circle under each player | Move | Zone (Targets) | The Zombie King |
| 26 | Necro Beam | Beam rotates around the boss | Beam line shown ahead of its sweep | Run ahead of it | Beam | The Zombie King |
| 27 | Death Mark | Marks a player; explodes around them after 3 s | Skull over the player, circle around them | Marked player leaves the team | Mark | The Zombie King |
| 28 | Titan Swipe | Wide arc in front | Arc on the ground | Get behind or out of range | Arc | Zombie Titan |
| 29 | Soul Drain | Tethers drain health and heal the boss | Green tethers | Leave the range | Tether | Zombie Titan |
| 30 | Wing Gust | Blows everyone toward the edges | Wings spread | Walk against it | Force (Push) | Bone Dragon |

Note: Sarcophagus Rain and Bone Spikes are both "a circle under every player". They count as unique because Bone Spikes waits longer and covers a much bigger circle. If you want a stricter count, there are 29 unique without one of them, still above 25.

## Attack kinds and new systems

The 30 attacks are built from 17 attack kinds (modules in Shared.Combat.EnemyAttacks): 3 already exist and 14 are new. A kind's parameters cover the variants: the target pattern (Self, Targets, Scatter, Sequence, Inverse), radius, count and delays. New attacks are then mostly config.

| Kind | Status | Attacks | Extra work |
| --- | --- | --- | --- |
| Animation | Exists | (regular zombies) | — |
| Lunge | Exists | Brute Lunge | — |
| JumpSmash | Exists | Jump Smash, Belly Flop | — |
| Zone | New | Ground Pound, Sarcophagus Rain, Icicle Rain, Eruption, Stomp Quake, Bone Spikes, Vortex slam | One kind, five patterns; the inverse pattern draws safe circles |
| Lob | Built | Acid Spit, Meteor Volley | A projectile drawn in an arc, then a Zone hit |
| Spokes | Built | Bramble Spokes | Lanes radiating from the boss, waves turned between |
| RollingLog | Built | Rolling Log | A box rolling down a lane, jumpable (Airborne dodge) |
| Cone | Built | Bile Breath, Freezing Breath, Plague Breath | Optional on-hit status |
| Line | New | Bandage Lash, Magma Fissure, Tidal Wave | Static, per-target and moving-wall variants |
| Charge | Built | Gator Lunge, Antler Rampage, Feeding Frenzy, Dive Bomb | Moves the boss through a Step; Dashes repeats it, re-aimed |
| Ring | New | Frost Nova, Radiation Pulse | An expanding band; hits as it passes |
| Arc | New | Tail Swipe, Titan Swipe | A wedge at any angle around the boss |
| Force | New | Primal Roar, Wing Gust | Pushes or pulls players over time (KnockbackService or a client-side force) |
| Hazard | New | Sludge Trail | Lingering areas that hurt over time |
| Burrow | New | Burrow Ambush | The boss can't be hit while under (HittableAt) |
| Beam | New | Necro Beam | Rotating line, checked every tick |
| Tether | New | Soul Drain | Drains health over time and heals the boss |
| Mark | New | Death Mark | A delayed Zone that follows one player |
| Summon | New | Mutant Brood | Adds enemies to a live fight |

**New systems some attacks need:**

- **Status effects (Slow):** walk speed changed for a few seconds, with an icon. It's needed by Freezing Breath.
- **Summons inside a fight:** EncounterService must add enemies mid-wave, sync them to the party and not count them for the clear.
- **Lingering hazards:** damage over time in an area, checked on the server each tick.
- **Healing bosses:** Soul Drain raises boss health, so the boss bar and the clients must accept health going up.
- **World bosses on EnemyAttacks:** today WorldBossService has its own Swipe and Slam. Moving both world bosses onto EnemyAttacks would let them share the kinds above. It reverses an earlier decision to keep them separate, so it needs a yes.

**Suggested build order:** follow the areas. Zone and Lob unlock bosses 1–2, then Line, Force and Charge open bosses 3–4. Each new area then needs only 1–2 new kinds.

## Weapons

The ladder grows from 7 to 20 weapons, 2 per area. Each weapon should feel different to use, not just hit harder. Melee weapons crowd-clear and knock back, guns trade that for range, and the late weapons add explosions, streams, beams and chains.

| # | Area | Weapon | Price (Cash) | Fire mode | Role | Stat sketch | Work |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | 1 | Sword | 0 | Melee | Starter | 25 dmg, 0.55 s, 3 targets | Exists |
| 2 | 1 | Katana | 5K | Melee chain | Fast 2-hit combo | 25/35 dmg | Exists |
| 3 | 2 | Greatsword | 25K | Melee | Slow cleave that flings | 60 dmg, 1.1 s, 6 targets | Exists |
| 4 | 2 | Pistol | 100K | Projectile | First ranged weapon | 14 dmg, 0.3 s, 40 studs | Exists |
| 4b | 2 | Submachine Gun | 200K | Projectile | First automatic (an extra, not in the original 20) | 6 dmg, 0.12 s, 35 studs, spread 3° | Exists |
| 5 | 3 | Rifle | 350K | Projectile | Long range, pierces 2 | 33 dmg, 0.6 s, 70 studs | Exists |
| 6 | 3 | Shotgun | 1M | Projectile | Close burst | 7 × 7 pellets, 0.85 s | Exists |
| 7 | 4 | Minigun | 3M | Projectile | Sustained fire after spin-up | 5 dmg, 0.08 s | Exists |
| 8 | 4 | Sniper Rifle | 8M | Projectile | Slow, heavy, pierces 5 | High damage, 1.4 s, 110 studs | Config only |
| 9 | 5 | War Hammer | 20M | Melee | 360° slam around the player | Huge hitbox centred on the player | Config only |
| 10 | 5 | Dual Pistols | 50M | Projectile | Fast, alternating hands | Muzzle on each hand | Small code |
| 10b | 5 | Freeze Gun | 60M | Stream | Cone of snow that freezes what it holds (an extra, not in the original 20) | 6 dmg a tick to each enemy in an 18-stud, 44° cone, 6 targets; freezes an enemy for 3 s after 25% of its health without a break | Exists |
| 11 | 6 | Grenade Launcher | 125M | Explosive (new) | Arcing shot, area damage | 80 dmg, 0.9 s, blast radius 8 | Exists |
| 12 | 6 | Flamethrower | 300M | Stream (new) | Short cone, damage over time | 10 dmg a tick (every 0.1 s) to each enemy in a 20-stud, 50° cone, 8 targets | Exists |
| 13 | 7 | Scythe | 750M | Melee chain | 3-step chain, spin finisher | Finisher hits all around | Config and animations |
| 14 | 7 | Harpoon Gun | 2B | Projectile | Pierces every enemy in a line, out and back | 120 dmg, 1.2 s, 60 studs, 50 targets | Exists |
| 15 | 8 | Rocket Launcher | 5B | Explosive | Big blast, big knockback | 200 dmg, 1.6 s, blast radius 14 | Exists |
| 16 | 8 | Laser Rifle | 12B | Beam (new) | Continuous hitscan | 15 dmg a tick (every 0.1 s) to the first enemy in a 60-stud beam, which stops against it, spin-up 0.6 s | Exists |
| 17 | 9 | Tesla Gun | 30B | Chain (new) | Hits one, arcs to 4 nearby | 90 dmg a shot (every 0.5 s), jumping up to 14 studs to 4 more at 75% each jump (68, 51, 38, 28), 45 studs, spin-up 0.5 s | Exists |
| 18 | 9 | Plasma Cannon | 75B | Explosive | Slow, huge blast | 450 dmg, 1.5 s charge, 2.2 s a shot, blast radius 18 | Exists |
| 19 | 10 | Soul Reaper | 200B | Melee chain | Finisher sends a shockwave forward | Melee and a projectile | Small code |
| 20 | 10 | Apocalypse Minigun | 500B | Explosive | Minigun with small explosive rounds | 20 dmg, 0.1 s, spin-up 0.8 s, blast radius 4 | Exists |

**New fire modes (4):**

- **Explosive:** a projectile that arcs and deals area damage where it lands, with falloff. It's used by 4 weapons, so it comes first. Built: it leads the auto-target (nearest, as for every gun), bursts on contact or at its landing point, does full damage near the middle falling to half at the edge, and shows the shooter a ring where it will land. A straight shot (no `Gravity`) is ready for the Rocket Launcher.
- **Stream:** a short cone that ticks damage while held (the Flamethrower). Built: every tick burns each enemy in a flat cone in front of the player (its `Range` and `ConeAngle`), nearest first up to `MaxTargets`, and the flames are drawn to the cone's end.
- **Beam:** continuous hitscan along a line (the Laser Rifle). Built: every tick hits the first enemy within 1.5 studs of a level beam along the aim, out to its range or the first wall, and the beam stops against it (a `MaxTargets` above 1 burns through that many first), after the gun spins up.
- **Chain:** hits the auto-target, then jumps to the nearest enemies (the Tesla Gun). Built: each shot is a bolt of jagged violet lightning that strikes its target, then jumps to the nearest enemy not yet struck within 14 studs, up to 5 in all, each jump doing 75% of the one before; teammates see the same bolt.

Each new fire mode also needs its WeaponValidator rules (reach, hit caps).

**Model effects:**

- **Grenade Launcher:** the model is three parts: Body, Cylinder and Grenade. Each shot lobs the Grenade part as the shell (`Projectile = { Part = "Grenade" }`), and the `DrumTurn` Juice component hides the grenade in the barrel and turns the 6-chamber drum one chamber (60°) on its `CylinderWeld`, bringing the next grenade up.
- **Freeze Gun:** the model is two parts, Body and Coolant (everything that glows cyan: the tank's window, the receiver's stripes, the top pipe's windows, the bands between the barrel's fins and the nozzle's face). The rig makes the Coolant Neon with a light and adds a `FrostMist` at the nozzle: a faint vapour, always on, that sinks. Its snow is `FlameStream`'s Snow style. A frozen enemy stands in an `IceCrystal` sized to it, held mid-pose, and shatters if it dies; the sizing comes from Build Ladder's guard freeze. No sound yet; its hold animation is the Rifle's for now.
- **Tesla Gun:** the model is three parts: Body (a battery-pack stock, a caged core on top, a barrel wound with copper coils); Charge (everything that glows electric violet: the orb at the muzzle, the core, the stock's windows, the indicator lights), Neon with a light; and Electrodes (four copper electrodes and their brass collar around the orb), held by `ElectrodesWeld` on the barrel's axis. The Electrodes spin up before it fires (`SpinUpTime`, `BarrelSpin` with `Part = "Electrodes"`), and each shot's bolt is jagged violet lightning (`Lightning`). Its hold and shoot animations are the Rifle's, and its sounds placeholders, for now.
- **Laser Rifle:** the model is three parts: Body; Emitter (everything that glows laser red: the lens, the coils' bands, the receiver's stripes and lights, the cells), Neon with a light; and Prongs (the two prongs around the lens and the collar holding them), held by `ProngsWeld` on the barrel's axis. The Prongs spin up before it fires (`SpinUpTime`, `BarrelSpin` with `Part = "Prongs"`), and `LaserBeam` draws the beam from the lens and brightens the Emitter while it fires. No beam sound yet; the spin sounds and hold animation are the Minigun's and the Rifle's for now.
- **Flamethrower:** the model is two parts, Body and Pilot (the igniter's tip under the nozzle, Neon with a light, and a small pilot flame that's always lit, added by the rig). The flames themselves are code: the `FlameStream` Juice component draws them from the `Muzzle` to the end of the cone it burns, with smoke, sparks and a flickering light, while it fires. No sound yet: `SoundService.SFX` has no fire sound; `FlameStream`'s `Sound` loops one once there is. Its hold animation is the Rifle's for now.
- **Plasma Cannon:** the model is two parts, Body and Core (the plasma capsule in the cage on top, Neon with a light). Its 1.5 s charge is its `HitTime`; `ChargeGlow` swells the Core and brightens its light through the charge, then it flashes as the cyan plasma ball leaves. Teammates see only the flash, since other players' shots arrive already fired.
- **Apocalypse Minigun:** the model is two parts, Body and Barrels (8 of them), laid out like the Minigun so its hold pose fits. The Barrels spin on their `BarrelsWeld` (`BarrelSpin`), and its rounds fly as small orange balls, with no landing ring at ten a second.
- **Rocket Launcher:** the model is two parts: Body and Rocket, with a `Backblast` attachment at the open back of the blast cone. Each shot flies the Rocket straight as the shell (`Projectile = { Part = "Rocket" }`, no `Gravity`); `ReloadPart` hides the one on the launcher until it reloads, and a second `MuzzleFlash` fires out of the `Backblast`. The flying rocket trails smoke and a flame jet (the `Exhaust` attachment's emitters on the Rocket, off on the launcher).
- **Harpoon Gun:** the model is three parts: Body, Harpoon and Reel. Each shot flies the Harpoon part out as the projectile, tied to the gun by a rope from the reel that sags as it pays out. Where it stops, the rope pulls taut and reels it back, hitting enemies again on the way, until it docks back on the gun; the gun's harpoon is hidden until then. The Reel (the spool and its crank) turns with the rope, out and back. Done in code: the gun's `Projectile = { Part = "Harpoon", ReturnSpeed = 140 }` and the `HarpoonReel` Juice component. Its hold and shoot animations are the Rifle's for now.
- **Harpoon Gun balance:** hitting on the way back roughly doubles its damage on a line (each enemy can be hit out and back), so its 120 damage may want lowering in the balance pass.

## Growth plan: home recommendation signals

Agreed 2026-11-22. Roblox's home recommendations rank a game by 8 signals. The most important are play-through rate, first-play bounce (under 60 s and 61–180 s), play days and playtime; after them come co-play days, qualified sessions, spend days and Robux per user. Our estimate from the code: playtime is strong, and first-play bounce, play days and co-play days are weak. Everything under "Agreed" will be built, in the order under "Implementation order".

### Agreed: first-play bounce

The aim is a new player landing a kill within 10 seconds of getting control.

- **No logo screen and no Press to Start.** The loading screen fades straight into the game once the Essential load stages are done (game, data, controllers, UI). The "Presents" screen goes; it still shows the placeholder logo. Skip still works: it jumps ahead as soon as the Essential stages finish. This applies to every player, not only new ones.
- **No opening cutscene (done 2026-11-24).** The First Rescue (about 73 s) kept new players from playing for over a minute, so it's off: `CutsceneConfig.PlayLive` and `PlayInStudio` are false. A new player goes from the loading screen straight to Green Fields I and the guided first run. The cutscene's code and set are kept, in case a short version comes back later (after the first clear, never before the first fight).
- **First-timers spawn at Green Fields I.** A tutorial session (`TutorialCompleted` false) spawns at a spot built in Studio just outside Green Fields I's entrance, facing into it, instead of the hub. The tutorial beam points at the middle of the stage's box from the first frame. Rejoining during step 1 spawns there too. Afterwards players spawn at home as before.
- **Guaranteed crits on the first hits.** In a tutorial session's first fight, the player's first few hits always crit (a count in `CritConfig`, about 5). The server decides as with every crit: `CritService` knows the tutorial step, and the client predicts from a Player attribute counting down the crits left. These crits don't spend the crit budget. The aim is a big, loud first kill with the crit sting, crit numbers and a hit-stop.

### Agreed: play-through rate

- **Icon and thumbnail test.** Make 2–3 icons and 2–3 thumbnails, each showing the whole hook in one picture: a cute animal in a cage, zombies and a weapon. Test them with Creator Hub's thumbnail and icon experiments and keep the winner. This is art work, not code.
- **One name everywhere.** The store page, the intro title (`IntroConfig.Text.GameTitle`, today "Save Animals from Zombies") and the banner use the same name. The name is still to be chosen (see open questions).

### Agreed: co-play days

- **The Party panel's open slots invite friends.** Every slot on the HUD party bar, "+" included, opens the Party panel. In the panel, clicking an "Open slot" row opens Roblox's friend invite (`SocialService:PromptGameInvite`, after `CanSendGameInviteAsync`). It only invites them to the game: a friend who joins starts in a party of their own, and the player invites them to the party as usual. Where an invite can't be sent, a toast says so.
- **Party luck bonus.** Each extra party member standing in a fight adds cage luck to its clear: the stage's rare odds × (1 + `LUCK_PER_MEMBER` × (members inside − 1)), about +15% per member. It's luck, not Cash, because the friend boost already adds Cash for friends in the server. It counts party members whether they're friends or not, since playing together is what we're rewarding. The party bar shows it next to the count ("+30% Luck"), and the cage drop says so ("Party luck +30%"). `CageService` applies it when it rolls the cages.

### Agreed: spend days and Robux per user

- **Starter pack.** A one-time developer product, about 49–99 Robux, worth roughly 5 times its price. It's offered once, as a popup right after the tutorial's confetti, and then sits in the shop as a tile with a 48-hour countdown. It holds:
  - a Big animal (rolled from the best area with boosted rare odds)
  - a 30-minute x2 boost
  - 30 minutes of income in Cash

  Everything pays through `RewardsService.Grant`, and ownership is saved by item name, like the other one-time unlocks.
- **Badges.** One for beating each biome's boss (12; the first is the Undead Scarecrow, the tutorial's last step) and one for defeating a world boss. The server awards them through `BadgeService:AwardBadge` on `EncounterService.Cleared` for a biome's stage III and on the world boss's Defeated phase. Their ids go in a `BadgesConfig`. They're created in Creator Hub, where Roblox gives a few free badge creations a day.
- **Daily deal: one product, a new reward each day.**
  - **One developer product, "Daily Deal",** at a fixed price (about 49 Robux), with a generic "mystery deal" icon. Roblox's purchase prompt only shows the product's name, icon and price, so that is what never changes.
  - **The reward changes; the product doesn't.** Each day's deal is one animal of Cosmic rarity or rarer, at Huge size. The pool is every such animal, so it runs for about a month before repeating, and a new Cosmic, Secret or Eternal animal joins it by itself. Today's deal is picked from the UTC date (the same for everyone in every server, so players can talk about it).
  - **It lives in the Shop:** a "Daily Deal" section at the top of the Shop, with its own side button, shows the animal, its rarity and income, and a countdown to midnight UTC. It has no HUD tile or popup of its own.
  - **Later, the deal-only animals:** animals sold nowhere else, each with its own Index entry, so missing a day misses a collectable. They join the pool once their models exist.
  - **Getting the receipt right:** when the purchase starts, the deal's day is saved on the profile (as `PendingShopGift` does for gifts), and the receipt pays that day's deal even if it arrives after midnight. One per player per day: `ShopService.SetPurchaseCheck` refuses a second prompt the same day.
  - **Later, if it sells:** a second and third product at higher prices (a small, medium and big deal), using the same pool system.

### Agreed: kills pay Cash

Today every coin comes from base income, so combat, the best part of the game, never speeds up the next weapon. From now on every kill pays Cash, carried by the kill orbs that already fly to the killer.

- **How much, set per stage:** each stage in `AreasConfig` has a `KillCash`, what one ordinary zombie pays there. Its boss pays `BOSS_KILL_MULTIPLIER` (20) times that, and a small zombie or an exploder pays the same as an ordinary one. Stage II and III pay more than stage I of the same biome, and each biome more than the last. The amount is fixed by the stage, never by the player's own income, so farming an old stage pays what that stage is worth, and a new player with an empty base earns the full amount from their first kill.
- **Default sizing:** each stage's `KillCash` is set so a whole clear (its zombies plus 20 for the boss) pays about one minute of the income a player typically has when they reach it (a full base of the previous biome's animals). An early-stage player earns about a minute of income per clear, and a late player farming an old stage earns far less than a minute of theirs. The numbers are filled in at the balance pass and tuned per stage from there.
- **Who gets it:** every party member standing in the area, not only the killer, so nobody steals kills and playing together pays everyone.
- **Server decides, orbs show it:** the server pays on the kill (`EncounterService`'s kill handling), sending the amount to each member. Their orbs carry it: the Cash counter ticks up as each orb lands, with the orb chime. The world boss's minions pay too: what an ordinary zombie pays on each receiver's own best stage, since that fight has no stage of its own.
- **Size:** a clear pays about a minute of income at that point in the game, so a fight is clearly worth more than standing at home, but the base stays the main income.

### Agreed: biome checkpoints

Every trip home resets the run, and a solo death sends the player home, so without this every trip would start at Green Fields I again. Those early stages give a strong player nothing: animals they'll sell, and Cash capped low. By Lava Lands that would be 15 stages and about 8–11 minutes before any new content, every trip. Going home to place animals is part of the loop, so the game would be punishing its own loop. Checkpoints stop sending the player back to the start.

- **Unlocking:** beating a biome's boss (its stage III) once unlocks the next biome's start for good. It's saved in the profile; `UnlockedAreas` already keeps the furthest area ever reached.
- **The Battle button** (in "Hooks waiting") opens a list of the unlocked biomes. Picking one starts a new run there for the party: every stage before it counts as cleared, and everyone moves to its entrance. `StageWarpService` already does this for admins (`AreaRunService.SetClearedQuietly` with replace, then `CharacterMover`), so this opens it to every player, checked against their saved unlocks.
- **Parties:** a party can start in a biome that every member has unlocked (the existing carrying rule). Only the leader picks.
- **What stays:** runs, the walls, Go Home pads and resets work as now. Walking out from Green Fields I is still a normal run. A reset now costs at most the current biome's stages, so going home to place animals, dying or starting a new session puts the player straight back where their content is.
- **Old biomes become optional:** players go back to complete their Index (which pays), hunt Huge or Eternal animals to fuse, or carry a friend.
- **Not chosen:** dropping runs altogether (a bigger rewrite for the same result) and sending animals home from the backpack (it only fixes placing, and it takes away the base visits).

### Agreed: play days and qualified sessions
- **Experience Notifications.** Real: Roblox sends them to the player's Roblox notification feed on the app and the website. A game can only send them to a player who has said yes once (the opt-in). The game asks through `ExperienceNotificationService:PromptOptIn`, a standard Roblox prompt ("Get notifications from this experience?"), only for players aged 13+. The 30-day limit is on asking: a player who closes the prompt can't be asked again for 30 days. A player who says yes stays subscribed, and can then get about 1 notification a day from the game. The server sends them through the Open Cloud user notifications API, from templates written in Creator Hub. The plan:
  - Ask for the opt-in right after the tutorial's confetti, when the player has just won and is most likely to say yes (we only get one try every 30 days).
  - Send one notification a day: "Your daily reward is ready" once it can be claimed, saying how much offline Cash is waiting.
  - The player is offline then, so a running server must send it: each player's send time is kept in a MemoryStore sorted set, and every server sends the ones that are due.
  - "World boss in 5 minutes" doesn't fit: it's per server, and the one notification a day is better spent on the daily reward.
- **"Come back tomorrow" reward.**
  - **Agreed:** day 2 of the daily reward becomes a guaranteed Huge animal from the best area (today it's a boost). The daily reward tile, which already shows the day, also counts down to the next claim between claims.
  - **The "Tomorrow" card at the leave moment.** Roblox's escape menu is the only warning a player may be leaving (`GuiService.MenuOpened`). The game can't draw over the menu or close it, and the menu covers about the middle 80% of the screen. The leave reward already uses this moment: its popup goes up underneath the menu, and a glowing ring round the menu's edge (`Main.LeaveRewardAttention`) plus a sound are what the player sees and hears. The Tomorrow message rides the same moment. A line in the ring's visible top edge reads "Come back tomorrow: a FREE Huge {animal}!", and the popup they find on closing the menu shows the animal, locked, with a countdown. It shows whenever the next daily reward is the Huge one, alongside or without the leave gift. A player who leaves straight away still sees the line in the ring.
  - **The reminder** is the daily-reward Experience Notification above, for players who opted in.
### Added 2026-11-24

- **Loading screen Skip from the first frame** (`IntroConfig.Skip.Delay` 0). First-play bounce under 60 s.
- **Open all cages.** After a pick the other cages lock in gold with a countdown and sell all at once ("Open the rest", 29 Robux, `OpenRestCages`), bought each time (no pass). The moment of wanting the other two is when they're offered. Spend days and Robux per user.
- **Speed upgrade.** +2 walk speed for good per purchase, up to 30 times (about 19 Robux each), in the Shop. Spend days and Robux per user.
- **The reset reads as a gain.** The Battle button names the biome it starts at; a new checkpoint lights the button with "NEW: <biome>!". Play days and sessions.

"Open The Rest" is created (29 Robux); so is the speed upgrade ("+2 Walk Speed", 19 Robux). Prices are first picks.

### Implementation order

Ordered by what moves the most important signals first, then by size of the win for the work. The first three fix the first minute, which every new player goes through.

1. **No logo screen and no Press to Start.** First-play bounce under 60 s; the smallest change with the biggest effect.
1b. **No opening cutscene** (done). First-play bounce under 60 s: the 73-second First Rescue no longer plays before the first fight.
2. **First-timers spawn at Green Fields I,** beam on the stage from the first frame. First-play bounce.
3. **Guaranteed crits on the first hits.** First-play bounce 61–180 s: the first kill lands hard.
4. **Biome checkpoints and the Battle button.** Play days, playtime and sessions: a returning player is back at their content in seconds. The root fix of the core loop.
5. **Kills pay Cash.** Playtime and sessions: fighting now speeds up the next weapon. Best built after checkpoints, so the per-stage amounts are tested on real runs.
6. **Day 2 Huge animal, the daily tile countdown and the Tomorrow message** at the escape menu. Play days.
7. **Experience Notifications:** the opt-in after the tutorial and the daily-reward notification. Play days. Needs an Open Cloud API key stored as a game secret, and the Creator Hub template.
8. **The Party panel's open slots invite friends.** Co-play days; small.
9. **Party luck bonus.** Co-play days.
10. **Starter pack.** Spend days and Robux; needs the tutorial ending (step 2 and 3 work) settled first.
11. **Daily deal.** Spend days; needs its pool of deal-only animals.
12. **Badges.** Retention; small, created in Creator Hub a few a day.

**In parallel, not code:** the name and the icon and thumbnail test (play-through rate, the most important signal). They need the user's decision and art, so they run alongside steps 1–12. The intro title changes as soon as the name is chosen.

### Dropped

- **World boss bonus for friends.** The world boss is fought with strangers from the same server. Friends in a party there already get the party luck bonus on cages, and a second, token-only bonus would need its own place on screen and its own explanation for the same behaviour.

### Before release

All 12 growth items are built and checked in Studio (2026-11-23). These still need doing by hand before the game goes live:

- [ ] **Badges:** create the 13 in Creator Hub (the game > Engagement > Badges). The Studio MCP can't create badges: Roblox doesn't allow badge scopes for it. Their images are in `RobloxDev/Art/KillZombies/export/badges`, one per boss plus `Badge_WorldBoss.png`. Each is named "<Boss> Defeated", e.g. "Undead Scarecrow Defeated" with "Beat the Undead Scarecrow, the boss of Green Fields." Put each id in `BadgesConfig` (by biome name, plus `WorldBoss`). A badge left at 0 is never awarded.
- [ ] **Experience Notifications:** the daily-reward reminder sends nothing until all of these are done (details in `NotificationsConfig`'s header):
  - create the notification template in Creator Hub and put its id in `NotificationsConfig.DAILY_TEMPLATE_ID`
  - create an Open Cloud API key with the user notification permission and save it as the game secret `OpenCloudNotifications`
  - turn on HTTP requests in Game Settings > Security
  - the game needs 100+ visits before Roblox turns notifications on
- [ ] **Name:** choose one name and use it on the store page, the intro title (`IntroConfig.Text.GameTitle`, now "Save Animals from Zombies") and the banner.
- [ ] **Icon and thumbnail test:** make 2–3 icons and 2–3 thumbnails showing the whole hook (a cute animal in a cage, zombies, a weapon) and run Creator Hub's icon and thumbnail experiments. Play-through rate is the most important signal.
- [ ] **Offer prices:** the Starter Pack (product 3735118666) and the Daily Deal (3735125598) are both 49 Robux, first picks. Set the real prices on the Creator Dashboard; the code reads the live price.
- [ ] **Buy each offer once in a live server:** both prompts and receipts were only tested in Studio. Check the Starter Pack pays its three rewards and vanishes, and that the Daily Deal pays the animal, reads BOUGHT and refuses a second buy that day.
- [ ] **Save the place** after every Studio session: UI and Studio assets only exist in the place file.

## Balance placeholders and open questions

Every number in this GDD is a placeholder. A balance pass should set prices and boss health against animal income in each area.

- **Weapon prices** rise about ×2.5 per step, from 5K to 500B. Check that the 2 weapons of area N take a player who has cleared area N−1 about 15–30 minutes of income.
- **Weapon damage** has to grow with prices. Today's damage numbers (5–60) leave little headroom for 13 more weapons, so damage may need a bigger scale or a multiplier per tier.
- **Boss time to kill:** about 45 s for boss 1 up to about 120 s for boss 10, solo, with that area's first weapon.
- **Animal income** in Ancient Lands is already 82K–340K per second for one animal, so areas 9–10 need animals in the high hundreds of thousands to millions.

- [ ] Names and themes for areas 9 and 10 (Toxic Wastes, Necropolis): keep or change?
- [ ] Animals for areas 9 and 10 (about 6 each, including a Secret and an Eternal).
- [ ] Move the world bosses onto EnemyAttacks, or keep WorldBossService separate?
- [ ] Should bosses enrage below 50% health?
- [ ] Which weapons need real models and animations first (Sniper, War Hammer and Scythe are the cheapest wins)?
- [ ] Regular zombies for each area (left out of this pass).
- [ ] Growth plan: which name goes everywhere ("Kill Zombies for Animals" or "Save Animals from Zombies")?
- [ ] Growth plan: starter pack and daily deal prices, and the first deal pool (which deal-only animals?).
- [ ] Growth plan: party luck per member (+15% to start).
