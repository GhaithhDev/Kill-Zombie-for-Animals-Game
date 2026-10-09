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
| 4 | Wild Woods (WildWoods) | Feral, vine-covered zombies | Zombie Bigfoot | Minigun, Sniper Rifle | Mythic – Secret |
| 5 | Frozen Lands (FrozenLands) | Frozen walkers | Undead Yeti | War Hammer, Dual Pistols, Freeze Gun | Mythic – Secret |
| 6 | Lava Lands (LavaLands) | Magma ghouls | Molten Colossus | Grenade Launcher, Flamethrower | Mythic – Secret |
| 7 | Ocean Depths (OceanDepths) | Drowned sailors | Rotfin, the Zombie Shark | Scythe, Harpoon Gun | Mythic – Eternal |
| 8 | Ancient Lands (AncientLands) | Skeletons | Bone Rex | Rocket Launcher, Laser Rifle | Mythic – Eternal |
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

- **Bandage Lash:** a long, thin line shoots out of its arm. Sidestep.
- **Sandstorm Vortex:** sand swirls and pulls every player toward it for 2 s, then a small slam. Walk against the pull.
- **Sarcophagus Rain:** a coffin drops on every player's position at once. Keep moving.

### 4. Zombie Bigfoot (Wild Woods)

A huge, moss-covered undead Bigfoot. This boss teaches reading lanes and distances.

- **Rampage Charge:** a lane lights up, then it charges through and knocks players flying. Leave the lane.
- **Boulder Throw:** rips up a boulder and lobs it slowly onto a big circle with heavy knockback.
- **Tree Slam:** slams a log into the ground around itself (shared with Ground Pound).

### 5. Undead Yeti (Frozen Lands)

A frost-bitten, half-skeletal yeti with icicles for claws. This boss adds a status effect, Slow.

- **Frost Nova:** an ice ring expands out from it. Hug the boss or stay past the ring's reach.
- **Icicle Rain:** many small circles scattered across the area. Thread between them.
- **Freezing Breath:** a cone that hits and slows by 40% for 3 s. Get out of the front.

### 6. Molten Colossus (Lava Lands)

A zombie giant of cooling rock with lava in its cracks. This boss is about safe zones.

- **Magma Fissure:** a crack races along the ground from it toward each player. Sidestep the line.
- **Meteor Volley:** 3 meteors in a row land on one player, each where they stand. Keep moving.
- **Eruption:** the whole floor glows red except 3–4 safe circles. Reach one before it erupts.

### 7. Rotfin, the Zombie Shark (Ocean Depths)

A rotting great white on two legs, with a harpoon stuck in its back. This boss hides from you.

- **Burrow Ambush:** dives into the floor (it can't be hit), a fin circle chases a player, then it bursts up. Keep running until the circle stops.
- **Tidal Wave:** a wall of water sweeps across the area with one gap. Get to the gap.
- **Feeding Frenzy:** 3 Rampage Charges in a row, each aimed again (shared with Rampage Charge).

### 8. Bone Rex (Ancient Lands)

A zombie T-Rex skeleton with glowing green eyes. This boss punishes standing in the wrong place around it.

- **Primal Roar:** pushes everyone nearby away and stuns them for 1 s, without damage. It sets up the next attack.
- **Tail Swipe:** an arc behind and beside it. Don't camp its back.
- **Stomp Quake:** a row of circles that land one after another toward a player. Move sideways.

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
| 3 | Ground Pound | Hits a big circle around itself | Circle around the boss | Run out | Zone (Self) | Zombie Brute; Zombie Bigfoot (Tree Slam); Zombie Titan (Titan Slam) |
| 4 | Acid Spit | Lobs a glob at a player's spot | Landing circle | Move off it | Lob | Bog Bloater |
| 5 | Bile Breath | Cone in front | Cone on the ground | Go behind or to the side | Cone | Bog Bloater; Bone Dragon (Plague Breath) |
| 6 | Bandage Lash | Long, thin, fast line | Thin line | Sidestep | Line | Pharaoh Mummy |
| 7 | Sandstorm Vortex | Pulls players in for 2 s, then a small slam | Swirling sand ring | Walk against the pull | Force (Pull) + Zone | Pharaoh Mummy |
| 8 | Sarcophagus Rain | A drop on every player at once | Circle under each player | Keep moving | Zone (Targets) | Pharaoh Mummy |
| 9 | Rampage Charge | Dashes through a lane with knockback | Lit lane | Leave the lane | Charge | Zombie Bigfoot; Rotfin (Feeding Frenzy, ×3); Bone Dragon (Dive Bomb) |
| 10 | Boulder Throw | Slow lob with a big circle and heavy knockback | Boulder overhead, circle | Leave the circle | Lob | Zombie Bigfoot |
| 11 | Frost Nova | Ring expanding outward | Ring of frost | Hug the boss or stay out of reach | Ring | Undead Yeti |
| 12 | Icicle Rain | Many small circles scattered at random | Scattered circles | Thread between them | Zone (Scatter) | Undead Yeti |
| 13 | Freezing Breath | Cone that slows 40% for 3 s | Icy cone | Get out of the front | Cone + Slow | Undead Yeti |
| 14 | Magma Fissure | Crack races toward each player | Glowing line | Sidestep | Line (Targets) | Molten Colossus |
| 15 | Meteor Volley | 3 lobs in a row onto one player | A circle each | Keep moving | Lob (Sequence) | Molten Colossus |
| 16 | Eruption | Whole floor except a few safe circles | Floor glows, safe circles stay dark | Reach a safe circle | Zone (Inverse) | Molten Colossus |
| 17 | Burrow Ambush | Burrows, chases a player, bursts up | Fin circle that follows, then stops | Keep running | Burrow | Rotfin |
| 18 | Tidal Wave | A wall sweeps the area with one gap | Wall edge plus the gap | Get to the gap | Line (Moving) | Rotfin |
| 19 | Primal Roar | Pushes away and stuns 1 s, no damage | Head rears back | Stay out of range | Force (Push) | Bone Rex |
| 20 | Tail Swipe | Arc behind and beside it | Arc on the ground | Don't stand behind it | Arc | Bone Rex |
| 21 | Stomp Quake | Row of circles landing one after another | Circles in a row | Move sideways | Zone (Sequence) | Bone Rex |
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
| Lob | Built | Acid Spit, Boulder Throw, Meteor Volley | A projectile drawn in an arc, then a Zone hit |
| Cone | Built | Bile Breath, Freezing Breath, Plague Breath | Optional on-hit status |
| Line | New | Bandage Lash, Magma Fissure, Tidal Wave | Static, per-target and moving-wall variants |
| Charge | New | Rampage Charge, Feeding Frenzy, Dive Bomb | Moves the boss through a Step; repeat count |
| Ring | New | Frost Nova, Radiation Pulse | An expanding band; hits as it passes |
| Arc | New | Tail Swipe, Titan Swipe | A wedge at any angle around the boss |
| Force | New | Sandstorm Vortex, Primal Roar, Wing Gust | Pushes or pulls players over time (KnockbackService or a client-side force) |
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
