# Kill Zombies for Animals

An incremental Roblox simulator built on a copy of the Steal an Egg template. Players kill
zombies in areas, open a reward cage to win an animal, and place animals in their base to earn
Cash. Rojo serves this repo to the Studio place "Kill Zombie for Animals". Simplicity and
satisfying juice come first.

`GDD.md` is the design plan: the 10 areas, 12 bosses and their attacks, and the 20-weapon ladder.
Build new bosses, attacks and weapons from it; this file describes what is already built.

The Steal an Egg systems are gone: eggs, egg guards, the night event (nest reset), bats, the
treadmill and every Speed stat, pass, pack, boost and reward, the UFO event and the egg tutorial.
What remains of the template: bases and base upgrades, animals in the base, selling, gifting, the
Index, trails and auras (cosmetic only), daily/playtime/leave/group rewards, Money2x, money packs,
the shop and the admin panel.

## Working rules

- Leave changes uncommitted unless asked.
- Code is read and written only in this repo, never in script instances in Studio: Rojo syncs
  one way (repo to Studio), so a script edited in Studio is overwritten on the next sync. If the
  repo can't be reached, stop and say so instead of editing Studio. (Studio is still the place for
  UI, models and other assets; see below.)
- Tunables (sounds, shakes, timings, text, sizes) go in `src/shared/Configs`, never as constants in
  controllers or services.
- UI is built in Studio (through the Studio MCP) and lives in StarterGui. Scripts only reference it,
  through `UIRef.Await({ "HUD", ... })` or `UIRef.Await({ "Main", "Frames" })`. A list of variable
  length clones a hidden template that was authored in Studio, e.g. `RowTemplate` or `MemberTemplate`.
- Rojo syncs code only. Studio assets (UI, models in `ReplicatedStorage.Shared.Assets`, parts under
  `Workspace.Functional`) exist only in the place file, which must be saved in Studio.
- Placeholder art and models are fine.

## Code layout

- `init.server.luau` and `init.client.luau` require every ModuleScript under `src/server`,
  `src/client` and `Shared.Modules`, then call `Init` and `Start(Services/Controllers)`. Library code
  that must not be auto-required lives in `src/shared/Combat`.
- `tools/` holds Edit-mode scripts that Rojo doesn't sync, such as `GunPoses.luau`.
- Remotes are declared in `Configs/RemoteConfig.lua` with Type `Event`, `Function` or
  `UnreliableEvent`. `RemotesService` creates them; use `Net:RemoteEvent(name)`, `Net:Connect` and
  `Net:UnreliableRemoteEvent`.
- Toasts: `Notify.Send(player, "info" | "success" | "error", text)` (server only).
- Sounds: names or `"Folder/Name"` paths under `SoundService.SFX`, or `{ Path, StartAt }` to
  start part way in. In combat code use `JuiceDirector.PlaySound(sound)`; elsewhere use
  `SoundController.PlayLocalSound(sound)` (which also takes a Sound instance). A played sound
  runs to its own end, so a looped or long one (`Proximity/WallMoving` loops; `Proximity/Wave`
  is a 3-minute track) must be stopped by whatever it belongs to: keep the Sound `PlaySound`
  returns and `JuiceDirector.StopSound(sound, EnemyAttacksConfig.SOUND_FADE)` it when the
  effect ends (it fades and destroys; `Stop()` alone leaves a looped copy behind), or give a
  one-off a `{ Path, Duration, FadeOut }` spec (`SoundUtils.FadeOut` does the fading).
- Panels in `Main.Frames.<Name>` open and close through
  `PopupController.Register(frame, closeButton, icon)` and `PopupController.Open/Close`. Frame
  attributes `NoBlur`, `KeepHUD` and `NoSound` change that behaviour; `OpenStyle = "Grow"` keeps
  the frame where it was placed and bounces its `UIScale` 0 to 1 and back instead of sliding it
  (the Battle list on its gear).
- `Signal` (Packages) runs each handler with `task.spawn`, so handlers start immediately.
- `workspace.StreamingEnabled` is on: clients may not have far parts. Send the data clients need
  instead of having them read distant parts.

## Combat

### Weapons (`WeaponsConfig`, `WeaponController`, `WeaponService`, `WeaponValidator`)

- **Holding:** every player always holds one weapon, a model welded to the hand (not a Tool). It
  hides, and can't attack, while any Tool is held. Its `EquipAnimation` (e.g. the never-ending
  `KatanaIdle` pose) stops then too; at Action priority it would hold the arm down over the Tool's
  `toolnone` pose and point held animals at the ground. Every hold plays looped, so one that moves
  (the Sword's breathing guard) keeps cycling. A weapon's `HoldGrip` (`WeaponHoldGripController`,
  the Sword's) turns the weapon in the hand with it (an animation can't move the weld): from
  `Guard` to `Inhale` and back in time with the hold's loop, the handle `PalmDrop` lower, faded
  out under any swing; on every character, client-side. It can't share a weapon with `Recoil`
  (both move the weld; checked at load). Swing and shoot animations play at Action2, above
  it; at the same priority the two would blend half and half. The model streams to clients
  atomically, so juice always finds its parts and attachments. A hold started the moment a
  respawned character appears (weapon already in hand) can be dropped by Roblox without
  `Stopped` firing, so `keepEquipAnimation` replays it every frame it isn't playing.
- **The ladder (buying and switching):** see "Weapon ladder" below.
- **Targeting:** auto-attack sticks to the nearest enemy (`Targeter`, which measures to the enemy's
  edge using its `Radius`). Manual input shares the same cooldown.
- **Auto-shoot (`AutoShoot`, `AutoShootButtonController`, `CombatConfig.AUTO_SHOOT`):** auto-attack
  only fires on its own while auto-shoot is on; off, the nearest enemy only aims a press (left
  mouse, R2, a tap). Touch and gamepads always auto-shoot (`AutoShoot.CanToggle` is false,
  by the last input type); there's no touch Attack button (`ATTACK_ACTION` binds R2 only). Only
  keyboard and mouse players see `HUD.AutoShoot`, a raised two-look button reading "[T]  Auto
  Shoot: ON/OFF" (`AUTO_SHOOT.KEY`), placed and shaped in Studio; on until they turn it off, the
  pick saved (the `AutoShoot` setting, `Default = true`).
- **Aim ray (`CombatConfig.AIM_RAY`):** a click, tap or the crosshair aims at what the camera ray
  meets, passing through collidable parts at least `SEE_THROUGH_TRANSPARENCY` transparent, as the
  Roblox camera does, so a see-through wall behind the player (an area's red locked wall)
  never catches the shot.
- **Target reticle (`TargetReticleController`, `CombatConfig.TARGET_RETICLE`):** while auto-shoot is
  on, `Assets.BillBoards.TargetReticle` (a ring, ticks and a dot, all frames) spins on the
  auto-target (`WeaponController.GetAutoTarget`), sized to the enemy's model in studs, popping in
  on each new target.
- **Aim cursor (`AimCursorController`, `CombatConfig.AIM_CURSOR`):** with auto-shoot off, a gun
  (`WeaponController.HoldsAimingGun`: a fire mode with AimsAtClick) and a keyboard and mouse, the
  mouse cursor is a crosshair; otherwise the default. Nothing else sets `MouseIcon`.
- **Aim is read when the shot leaves:** a press records how it was aimed (the mouse, the
  crosshair or a tap, `AimSource`) and turns the character that way through `HitTime`; when the
  shot leaves (`finalAim`) the aim is read again, so the Plasma Cannon fires where the mouse is at
  the end of its charge. An auto-aimed shot whose target died meanwhile takes the current
  auto-target.
- **First person (`FirstPersonView`, `CombatConfig.FIRST_PERSON`):** zooming all the way in
  (within `MAX_CAMERA_DISTANCE` of the head, default camera) shows the arms and the weapon again
  (`VISIBLE_PARTS`; parts a gun's juice hid on purpose stay hidden) and tilts both shoulders with
  the camera's pitch (`MAX_PITCH`, `PITCH_RATE`), so the weapon points where the player looks; the
  hold and swing animations play on top. A Motor6D shoulder is tilted through its C0; an
  AnimationConstraint one (newer avatars) through its `Transform` on `PreSimulation`, after the
  Animator writes it. Meanwhile `WeaponController` lets the camera turn the character, R2
  aim a gun at the crosshair, and auto-target only picks enemies within
  `AUTO_TARGET_CONE` of the camera's look, so it never fires backwards. The check measures the
  camera without this frame's `JuiceDirector` push (`AppliedPush`; it runs at Camera + 2, after
  JuiceDirector's step), so a push doesn't flip first person off. Third person is the default; players zoom in.
- **Tools come first:** a press (left mouse, a touch or R2) that starts while a
  Tool is in hand belongs to the Tool (placing an animal on the base), so it never becomes an
  attack, even once the Tool is gone and the button is still down. Putting a Tool away re-arms the
  weapon after `EQUIP_DELAY`, like a fresh equip.
- **Attack order:**
  1. `CanFire` hook
  2. `AdvanceChain`
  3. `Swing` event and animation
  4. after `HitTime`: `ModifyIntent`
  5. `Fired`
  6. `FireModes/<FireMode>.Fire` finds what the attack touched and reports it
  7. `ContextRouter.ApplyHits`
  8. `HitPredicted` / `HitConfirmed` / `Kill`, and `Landed` once, on the attack's first hits
  9. `SwingEnd` (a gun's hits can still arrive after it)
- **Fire modes** (`Shared.Combat.FireModes`; the header of `Melee` documents the interface):
  - `Melee`: a box in front of the player at the hit moment (`Hitbox`, `HitboxOffset`, `MaxTargets`).
  - `Projectile`, the guns (Pistol, Submachine Gun, Rifle, Shotgun, Minigun, Harpoon Gun):
    - Each shot flies one projectile per `Pellets` from the gun's `Muzzle` attachment at
      `ProjectileSpeed`, strays up to `Spread` degrees, and flies `Range` + its `ExtraDistance`.
    - A gun's `Projectile` entry overrides any of `CombatConfig.PROJECTILE`: `HitRadius`,
      `ExtraDistance`, `Color`, `Width`, `Length` (read through `WeaponsConfig.GetProjectileStat`).
      Its `Part` (no default) names a part of the gun's model that flies instead of the neon
      streak, front (+Y face) first: the Harpoon Gun's harpoon. `ReturnSpeed` (no default) tethers it:
      a rope (a Beam, `RopeColor`/`RopeWidth`/`RopeSag`) from the gun's `RopeStart` attachment
      reels it back once it stops, onto the gun's own copy of the part.
    - Animations: `EquipAnimation` is the hold pose and `SwingAnimations` plays on every shot. A
      hold pose that raises the arm turns the gun with the hand; set the gun's `Grip` to point it
      forward again. Weapon animation names are checked against `AnimationsConfig` at load.
    - The four guns' hold and shoot animations are KeyframeSequences in
      `ServerStorage.GunAnimations` (`<Gun>Hold`, `<Gun>Shoot`), not yet published, so the guns'
      animation fields are still empty. `tools/GunPoses.luau` builds them (see "Gun animations"
      below). They key only the arms, so the legs keep walking, and were built for
      `Grip = CFrame.Angles(-math.pi / 2, 0, 0)` (barrel along the forearm).
    - `Projectiles` sweeps a sphere along its path each frame (paused by hit-stop). On a gun,
      `MaxTargets` is how many enemies one projectile passes through. `Damage` is per pellet.
      A projectile is gone at the first thing that stops it: its last target, an enemy body that
      can't be hit (dying, or still rising), or the world (a thin ray against colliding,
      queryable, visible parts and terrain; characters ignored). It flies on through the body of an
      enemy it already struck, even one that hit killed. A tethered one isn't gone there: it's
      reeled back to the gun, nothing stopping it, striking what it passes on a second pass. The
      weapon's `Tether` event follows it out and back.
    - Aim: at the auto-target's centre. Holding the left mouse, or tapping the screen
      (`TAP_FIRE_TIME`), turns the character to that point and shoots there, ahead of auto-target.
      R2 shoots where the character faces. Melee ignores clicks for aim.
    - `SpinUpTime` (the Minigun): it spins that long before its first shot (`Spin` event,
      `BarrelSpin` juice) and stops `SPIN_DOWN_DELAY` after it stops wanting to fire.
    - Teammates' shots: `ShotService` relays each counted shot (`Combat.ShotFired`) to the
      shooter's party and fellow world boss fighters. `RemoteWeaponsController` draws it from that
      gun's muzzle with the same seed, so the pellets match.
  - `Explosive`, guns whose shells burst (the Grenade Launcher, which lobs; the Rocket Launcher,
    Plasma Cannon and Apocalypse Minigun, which fly straight). Needs `ProjectileSpeed` and
    `BlastRadius`; `Gravity` makes it lob, and `SpinUpTime` works as on the Minigun. A gun's
    `HitTime` delays its shot after the trigger, so the Plasma Cannon's 1.5 is its charge (the
    character keeps facing the target meanwhile; its shoot animation would play at the charge's
    start, so it has none). Tunables in `CombatConfig.EXPLOSIVE`.
    - Aim: a landing point on the ground, never past `Range` + `ExtraDistance`. With an
      auto-target it leads: where the target will be when the shell arrives (its position plus
      `GetVelocity()` times the flight time; area enemies have it, from their last two server
      positions). A click or tap aims at that point; R2 at `Range` ahead.
    - Flight (`Explosives`): a lob takes its distance across the ground over `ProjectileSpeed`
      (at least `MIN_ARC_TIME`), arcing under `Gravity`; without it, it flies straight. It bursts on
      the first enemy it touches, the world, or its landing point. The shell is the gun's
      `Projectile.Part` (the grenade, the rocket) or a neon ball. That part's ParticleEmitters and
      Trails, off on the gun, run while it flies (the rocket's `Exhaust` smoke and flame); after the
      burst they stop and their smoke fades in place. The shooter sees a ring where it will land,
      unless the gun's `LandingRing` is false (the Apocalypse Minigun, at ten rounds a second).
      Blast sounds are at least `BLAST_SOUND_GAP` apart, so rapid bursts don't pile up.
    - Blast: every target within `BlastRadius` of the burst (flat, to a big target's edge),
      nearest first and at most `MaxTargets`, takes `Damage` scaled by `Explosive.Falloff`: full
      within `FULL_DAMAGE_SHARE` of the radius, falling evenly to `EDGE_DAMAGE` at the edge
      (`DamageMath.Scaled`). Contacts and hits carry `Scale` and `Blast`; knockback and the lean
      push away from the blast.
    - `Combat.Shot` carries its `Landing`, which `ShotService` relays so teammates draw the same
      shell (without the ring).
  - `Stream`, the Flamethrower and the Freeze Gun. Needs `ConeAngle`. While the trigger is held
    it ticks every `Cooldown` (each tick is a shot), and each tick hits every target inside a flat
    cone at once: its edge within `Range` of the HumanoidRootPart, and some of it within
    `ConeAngle` degrees of the aim (anything within 3 studs counts at any angle), nearest first
    and at most `MaxTargets`. It aims like a gun (auto-target, click or tap, else ahead) and
    announces each tick (`Combat.Shot`), so the server counts its hits and teammates see the
    spray. Its `Replay` draws nothing: the `FlameStream` juice runs on the `Fired` that comes with
    each tick.
  - `Beam`, the Laser Rifle. Needs `BeamWidth`. Ticks like a Stream, but each tick is a straight,
    level beam along the aim that hits at once the targets within `BeamWidth` of its line (flat,
    to a big target's edge), nearest first. It stops at the first wall (the projectiles' world
    check, `Projectiles.WorldStop`), at `Range`, or against its `MaxTargets`th target where it
    meets its body (a short ray against that model alone; a big target's `Radius` is wider than
    its body, so stopping there fell short), burning through any before it; the Laser Rifle's is
    1, so it stops at the first enemy.
    `Beam.Trace` gives the fire mode and the `LaserBeam` juice the same end, so the beam shows
    exactly what it hits. `SpinUpTime` spins it up first, as on the Minigun (the Laser Rifle's
    Prongs).
  - `Chain`, the Tesla Gun. Needs `JumpRange` and `JumpFalloff`. Each shot is a bolt that strikes
    at once: its first target (the auto-target; a click or tap takes the target nearest that point
    within `CHAIN.CLICK_RADIUS`; R2 the nearest within `CHAIN.AIM_CONE`
    degrees ahead), then the nearest target not yet struck within `JumpRange` of the last (flat,
    edge to edge), up to `MaxTargets` in all. Each jump does `JumpFalloff` of the one before
    (`Chain.HitScale`: 90, 68, 51, 38, 28 on the Tesla Gun); contacts carry that `Scale`. With
    nothing to strike, the bolt crackles out to `Range`. `Lightning` draws it: jagged neon through
    the points, a glow round a white-hot core that flickers once and fades (`CombatConfig.CHAIN`).
    `Combat.Shot` carries its `Path` (the muzzle, then each strike point), which `ShotService`
    relays when every point is within reach, so teammates draw the same bolt. `SpinUpTime` spins
    its Electrodes up first.
  - **Freeze** (any weapon; the Freeze Gun): `Freeze = { Share, Duration, Sound?, MeltSound? }`.
    Its hits chill area enemies; see "Freezing" under Area fights.
- **Chains:** `ChainAttack = true` (the Sword, Katana and Greatsword chain; guns can't).
  `SwingAnimations` sets the chain length, and every stat in `PER_STEP_STATS` may be a per-step
  table. The Sword's is Forehand Slash, Backhand Rise and Lunging Thrust (a narrow, longer
  finisher); the Katana's a diagonal cut, a flat cut and the Rising Moon Cut (a vertical cut up
  from a crouch, with a taller hitbox). The Katana's and Greatsword's holds and swings are built by
  `tools/MeleePoses.luau` (sources in `ServerStorage.MeleeAnimations`, published to the group).
  The Sword's are the hand-made "Rework" set (2026-11-19; sources in
  `ServerStorage.KeyframeSequences.Sword`, published to the group); MeleePoses still holds the
  older sword poses, so rerunning it doesn't rebuild these.
- **Animation speed:** any `SwingAnimations` entry can be `{ Name = key, Speed = n }`
  (`WeaponStats.AnimationOf`); hit-stop resumes the swing at that speed. `HitTime` and `Cooldown`
  are real seconds, so scale them with it (the Greatsword plays at 2 with halved HitTimes).
- **Juice:** components in `Combat/Juice/Components` listen to `WeaponInstance` events.
  `JuiceDirector` owns screen shake, the camera push (`Push`, moving the camera along its look
  direction; field of view belongs to `ZoomController`), hit-stop (`Frozen` signal), slow motion,
  sounds (with an optional pitch) and merged damage numbers. `Juice/Effects` holds the flash,
  death pop, kill fling and particle burst that other code reuses.
  - **Damage numbers** (`JuiceDirector.DamageNumber`, `Juice/NumberPlacement`,
    `DamageNumberConfig`): each new number sits on a ring round the enemy's bounding box in the
    camera's plane (`PLACEMENT`), stepping round it per number, so a boss's body never hides
    them; callers pass the enemy's model. Crit numbers are placed the same way.
  - **Slow motion** (`JuiceDirector.SlowMo`, `TimeScale()`): Roblox can't slow the world, so the
    things worth slowing multiply their dt by `TimeScale()`: enemy movement and reactions, the
    corpse timer, projectiles, death pops, flings, kill orbs and new particle bursts.
  - **Every hit** (`HitReaction` juice, and teammates' hits): the enemy leans away and squashes
    (a uniform `ScaleTo` from its feet), then wobbles back on a spring
    (`EncounterConfig.JUICE.HIT_REACTION`), sized by the hit's share of its health.
  - **Every kill:** orbs burst out and fly to the killer, chiming with a rising pitch for the local
    player (`Juice/KillOrbs`, `JUICE.ORBS`). The flight is `Juice/Homing` (burst, hang, then
    home in faster and faster, following the target), which the cage reveal's animal flies on
    too. `DeathPop`'s `FlingChance` (Greatsword, Shotgun)
    flings a copy of the corpse instead, tumbling, and sinks it where it lands (`JUICE.FLING`;
    bosses always pop).
  - **The clearing kill** (`EncounterContext.FinalKill`, predicted): `ClearCelebrationController`
    slows time, pushes the camera in and flashes `Main.ClearFlash`; when the server's Cleared
    arrives, `Main.ClearedBanner` slams in with confetti (`JUICE.CLEAR`). The cage drop waits
    `CagesConfig.CUTSCENE.START_DELAY` so this plays first.
  - **Tints go through `Juice/Tint`:** hit flashes, wind-up glows, the hurt flash and the world
    boss flashes. Roblox draws only one Highlight per model: the last one added, even while it's
    disabled. So Tint keeps one Highlight per model and mixes two layers into it, a glow the
    caller keeps up to date and a flash that fades on its own over it. Never add another
    Highlight to an enemy or character, or it will hide these.
  - **Slash** (melee, `Juice/Slash`, sizes and timings in `SlashConfig`): at each swing's
    `Fired` its chain step plays in the world: a glowing crescent whose head races through the
    swing and dissolves from its tail (`Arc`, its `Tilt`, `Mirror` for left to right, `Center`;
    flat swings tip `ARC.PITCH` toward the camera) or a spear of light (`Thrust`), plus a `Ring`
    shockwave at a thrust's tip or on the ground under a smash, with shards. Every enemy hit
    gets an impact (local only): a star flare, shards and a streak across it (crossed on a
    thrust or `Finisher`). A Finisher is bigger. The steps live in the weapon's `Slash` juice
    entry. Every texture is from the VFX Studio plugin's library. Arcs are textured Beams
    (`BeamArc`: a row of curved segments, a coloured `GlowBeam` of wispy strands under a white
    `CoreBeam` of thin edge lines) with crescent images from the VFX Studio plugin's library laid over
    them (`ARC.LAYERS`); rings are VFX Studio ring images (`RING.LAYERS`). Both images go on
    `TextureQuad`s (the `ImageQuad` template: a thin part with a glowing SurfaceGui on both
    faces, since a Beam squeezes a whole image and a flat particle's spin can't be aimed).
    Streaks are camera-facing beams (`Streak`, VFX Studio "trail" textures; a thrust tapers to
    `TIP_WIDTH`); shards (VFX Studio "shard" #4) and the hit flashes (`Flare` star over a
    `Burst` of spikes, VFX Studio textures) are particles (`Particles`). The look lives on the templates in
    `Shared.Assets.Effects.Slash` (Studio). A Beam lays its texture's height along its length
    and its width across it (the left edge on the attachments' SecondaryAxis side), so beam
    textures are tall strips (VFX Studio's "trail" results). The beam effects run on the
    juice clock (`Slash/Animate`): hit-stop freezes them once they've opened
    (`FREEZE_AFTER`); particles keep their own speed. Teammates see the arcs:
    `RemoteWeaponsController` reads the step from which swing animation played and fires
    `Fired` at its `HitTime`.
  - Gun juice: `MuzzleFlash`, `Recoil` (moves the hand weld on each client), `ImpactBurst` (at
    `hit.Contact`), `BarrelSpin` (turns a part's `<Part>Weld` about its axis: the Minigun's
    `Barrels`, or the `Part` given, the Laser Rifle's `Prongs`), `HarpoonReel` (on `Tether`: hides
    the gun's harpoon until the flying one docks, and turns the reel with the rope), `DrumTurn`
    (the Grenade Launcher: hides the grenade in the barrel as it flies and turns the drum a
    chamber to the next one) and `ReloadPart` (hides the gun's Projectile Part, the Rocket
    Launcher's rocket, until it reloads). `ChargeGlow`
    swells a part and brightens its light through a charge (`Swing` to `Fired`, the Plasma
    Cannon's Core), then flashes and settles; teammates only see the flash. `MuzzleFlash`
    can flash at another attachment (`Attachment`), like the Rocket Launcher's `Backblast`.
    `FlameStream` draws a Stream gun's spray while its ticks keep coming: from the `Muzzle` to
    the end of its cone, level along the character's facing, with a haze, specks and a
    flickering light. Its `Style` picks the look from its `STYLES`: `Fire` (flames, smoke rising,
    embers) or `Snow` (the Freeze Gun: white snow, frost mist and flakes that sink). Its emitters
    sit on an attachment in Terrain, so what's already out trails behind a moving player. Its
    `Sound` loops meanwhile (`JuiceDirector.PlaySound` returns the playing Sound, for a caller
    that loops or stops it). White particles need `smoke_main.dds`: `fire_main.dds` goes dark
    brown unless it's fully light-emitting, and the explosion smoke textures barely show.
    `LaserBeam` draws a Beam gun's beam while its ticks keep coming: a red `Beam` from the
    `Muzzle` with a white-hot core to where `Beam.Trace` says it stops, flickering, with sparks
    and a light where it lands, and the gun's `Emitter` light burning brighter. Half
    light-emitting, so the red doesn't wash out to pink against the sky.
  - One hit per target per attack (or per frame, for a gun) carries `Count`, the pellets in it.
- **Server checks (`WeaponValidator`):**
  - Every attack is a shot: it checks replays, the equipped weapon, `EQUIP_DELAY`, the chain step and
    a fire budget per player.
  - A melee swing is checked when its hit record arrives (`Accept`). A gun announces each shot as it
    fires (a Stream, each tick) (`Combat.Shot` → `ShotService` → `OpenShot`); its hit records come later, maybe several
    with the same Seq, and `Accept` matches them to the open shot until it expires (flight time,
    out and back if tethered, + `SHOT_HIT_GRACE`).
  - `shot:Claim(target)` caps hits at `Pellets` per target and `Pellets × MaxTargets` in all, both
    times the fire mode's `Passes` (2 for a tethered projectile, which hits again on the way back).
  - Reach is the fire mode's `Reach` plus the fight's `RANGE_TOLERANCE`, measured from where the
    attacker stood when the shot was accepted.
  - An Explosive shot's hit records name the point it burst at (`Blast`). `Explosive.ReadBlast`
    checks it's within the landing reach and, through `shot:PinBlast`, that it's the same point
    as the shot's other hits. Each target must be within `BlastRadius` + `BLAST_TOLERANCE` of it by
    the server's positions, and its damage is scaled by the server's own distance.
  - A Chain bolt's damage falls off by the order its hits are claimed (`fireMode.HitScale`, the
    shot's claim count so far): the first full, then `JumpFalloff`, its square... A client gains
    nothing by reordering them, since the shares per shot are fixed. Its reach is `Range` plus a
    `JumpRange` for every further target.
  - `DamageMath.Compute` (and `Scaled`, for a blast's falloff or a bolt's jumps) is the only
    place damage is calculated, on both client and server.
- **Contexts:** `ContextRouter` has a default context (`EncounterContext`: area fights and the world
  boss's event fight) plus an override that `Set` installs while it's active (none uses it now;
  the world boss's old `SharedContext` is gone). A context
  owns targets and hits, not geometry: `GetTargets`, `GetHittable`, `TargetOf(part)` and
  `ApplyHits(intent, contacts)` (its header documents them).

### Weapon ladder: `WeaponService`, `WeaponLadderClient`, `WeaponShopController`, `WeaponPadsController`, `WeaponRevealController`

Buying better weapons is the main progression.

- **The ladder:** `WeaponsConfig.Order` ranks the weapons, each sold for its `Price`. Any weapon not
  owned sells to a player who can afford it, in any order; only the shop frame sticks to the
  next one in `Order`. The first (`WeaponsConfig.STARTER`, the Sword) is everyone's without being saved.
  `WeaponsConfig.GetNext(owned)` gives the next one; load-time checks make sure `Order` lists every
  weapon once and every weapon has a `Price`.
- **Server (`WeaponService`):** owned weapons are saved in `OwnedWeapons` (`[id] = true`) and the one
  in hand in `EquippedWeapon` (restored on join). `Weapons.Buy` (Function) checks it isn't owned
  and spends the Cash (`CurrencyService.TrySpend`; a failure toasts and offers a cash pack, like
  base upgrades), then equips it. `Weapons.Equip` switches to an owned one. `Weapons.Owned` sends
  the owned list on join and after each purchase (a table never reaches `PlayerData`); the one in
  hand is the `EquippedWeapon` Player attribute. AffordabilityService key `"Weapon"` lists every
  weapon above the best one owned (by `Order`); the best affordable one gets the new-item popup (see "New-item popup"). The
  Studio Q cycle only cycles owned weapons.
- **Balance:** every weapon in `Order` beats the one before on one target over time
  (`WeaponStats.DamagePerSecond`: all chain steps, pellets and a tethered projectile's way back)
  and costs more; WeaponsConfig warns at load when one doesn't. Crowd weapons also beat the one
  before against a group. Damage climbs about x2.5 per biome like zombie health, and each biome's
  `Weapons` (AreasConfig) are made for it. Prices are about 10-20 minutes of a full base's income
  from the biome before; late animal incomes flatten (Cosmic on), so late prices stay in the
  billions.
- **Client:** `WeaponLadderClient` holds the owned list and buys (a successful buy plays the reveal).
  - `Main.Frames.WeaponShop` (`WeaponShopController`), the main way to buy: every weapon as a card
    in a sideways-scrolling strip (copied from Throw Food for Animals' Food Shop), in `Order`:
    its name, its artwork (a StringValue named by weapon id in `Assets.WeaponShopIcons`, Studio)
    or else its model spinning (`ViewportPreview`), its DPS, the card's background gradient and
    DPS pill in its `Rarity`'s colours (`WeaponsConfig` `Rarity`, `WeaponShopConfig.CARD.RARITIES`:
    Common to Secret up the ladder), and a raised button with its price
    (green when affordable, `RaisedButton`) or EQUIP, the one in hand outlined in gold. Opening it
    scrolls to the next one to buy (`GuiScrollUtils`); `ShowWeapon(id)` opens it on that one. It
    opens from the HUD Weapons icon (its `ToggleButton` ObjectValue), or by walking into the stand
    in front of the weapon pads (`Workspace.Functional.OpenFrames.WeaponShop`). The old one-weapon
    frame is backed up in `ServerStorage._OldUI_WeaponShop_2026-11-16`.
  - The pads (`WeaponPadsController`): every weapon floats and spins over its anchor part in
    `Workspace.Functional.WeaponPads` (named by weapon id; the model is Persistent for streaming),
    with a sign and a prompt: Purchase (the price on the sign) on every weapon not owned, Equip on
    owned ones, none on the one in hand. Each is sized to `PADS.DISPLAY_SIZE` studs along its
    longest side, times the weapon's optional `PadScale` (WeaponsConfig), raised so its bottom stays where an
    unscaled one's would be (`Lift`), the sign rising with it; the prompt stays put. Nothing is locked or dimmed. `PADS.ORIENTATION` lays
    them across ("Horizontal") or stands them barrel up ("Vertical").
  - The reveal (`WeaponRevealController`, `WeaponShopConfig.REVEAL`), after a purchase. Movement
    is locked. The weapon shows on the player's +Z side, and the camera looks along world -Z at it
    without turning (only the weapon spins):
    1. Charge: the world dims (a client `ColorCorrectionEffect`), and the weapon appears as a dark
       silhouette (its `Tint` glow). Energy is pulled into it (an inward sphere `ParticleEmitter`),
       and it spins faster to a quickening, rising beat as the camera creeps in (`Push`), then
       freezes for a beat.
    2. Reveal: a soft flash (`WeaponReveal.Flash`), a boom, a camera kick, the weapon punching up
       in size, the gold glow, a shockwave disc, rotating light rays and a beam, over a dark
       backdrop billboard (`LOOK.BACKDROP_*`).
    3. Showcase: the weapon sways (`SHOW_SWAY`, `SHOW_SWAY_SPEED`), leaned `SHOW_TILT`, in the
       middle of the screen with `WeaponReveal.Banner` ("NEW WEAPON!" and its name) at the top.
       After `CONTINUE_DELAY`, `WeaponReveal.Continue` asks for any input (key, click, tap,
       gamepad) at the bottom; the reveal waits for it.

    `StarterGui.WeaponReveal` (Studio, 2026-12-05) is the reveal's own ScreenGui, one DisplayOrder
    above Main and disabled until a reveal plays; Main (and a popup's blur) is switched off
    meanwhile, so nothing from Main shows through.
    4. Finale: the weapon streaks into the hand with a trail. The real one (equipped by the server,
       hidden locally until then) appears, with a ring at the feet and confetti.

    Skipped while another cutscene has the camera. A weapon bought at its pad is revealed at
    `Workspace.Functional.WeaponRevealSpot` (Studio, the middle of the hub, the pads behind
    the camera; `REVEAL.HUB_SPOT`) instead of at the player, away from the floating weapons;
    its finale streaks the weapon from there to the player as the camera flies back
    (`HUB_FLY_TIME`).
- Tunables: `WeaponShopConfig` (texts, the shop's cards, pads, reveal).

### Special attacks: `SpecialAttacksConfig`, `SpecialAttackController`, `SpecialAttackService`, `Combat/SpecialAttacks`

Every weapon has one special, set off by E, gamepad Y or a tap on `HUD.SpecialAttack`, with its
own `Cooldown`. Load-time checks stop the game if a weapon in `Order` has none.

- **A special is a Kind plus Strikes.** The Kind (a client module in
  `Shared.Combat.SpecialAttacks`, its header documents the interface) plays it out. The Strikes
  are the attacks it lands. A strike is checked by the server like any attack: it runs on a copy
  of the weapon's config with the strike's fields laid over it (`Combat/AttackConfig`). Its
  `DamageScale` is that many seconds of the weapon's DPS, so specials stay in step with the
  ladder. `CooldownScale`, `KnockbackForce`, `Pull`, `Freeze` (Share 0 freezes at once; a boss
  only for `BossDuration`) and any weapon field can be overridden too. Records and shots carry
  `Strike` (the strike's name), and every place that reads a weapon config for an attack goes
  through `AttackConfig.Of(weaponId, strike)`.
- **Kinds** (12): Nova (Whirlwind, Flash Freeze), Dash (Phantom Dash), Leap (Earthsplitter),
  Volley (Fan the Hammer, Cluster Barrage, Missile Swarm), Overdrive (Bullet Hose, Lead Wall:
  every ordinary shot becomes the `Rapid` strike through `WeaponController.SetOverride`),
  Railshot, ConeBurst (Dragon's Breath), Zone (Ring of Fire, Storm Field), Haul (Grand Haul),
  Sweep (Sweeping Beam), Singularity, Barrage (Armageddon). Look defaults are in
  `SpecialAttacksConfig.Kinds` (`SpecialAttacksConfig.Get`). Drawing helpers are in
  `SpecialAttacks/Common/Fx`. Over its rings and lines each Kind draws flourishes
  (`Common/Flourish`: turning brush-stroke arcs, splinters, muzzle arcs; `Common/BladeFlourish`:
  the Sword's tornado, `Assets.Effects.Whirlwind`, the Katana's phantom cuts and the
  Greatsword's ground cracks), each a style table in the Kind's defaults that a weapon's special
  overrides, or sets `false` to leave out (the Sword swaps the Nova's shards for the whirlwind).
  Their shared look is `SpecialAttacksConfig.LOOK.FLOURISH`; style angles are degrees.
- **Two new fire modes, for strikes only:**
  - `Burst`: a blast at a point with no shell. The server holds the point within `Offset` of the
    attacker through `ReadBlast`, as for a shell. Strikes sharing a `SamePoint` name (the
    Singularity's pulls and burst) are pinned to one point per use.
  - `Area`: a `Line` or a `Cone`. Hit records carry the shape's `Origin`/`Direction`, which
    `ReadShape` pins per strike. The server checks every target against it with `Area.Covers`,
    the same test the client used, in both EncounterService and WorldBossService.
- **Client:**
  - `SpecialAttackController` handles input and the HUD button. It runs `Plan` (aim), sends
    `Combat.Special` with `show` (what teammates need to draw it), then runs `Run` (strikes
    through `WeaponController.FireStrike`) and `Show` (visuals) together in a `SpecialSession`.
  - The session is cut short on death or a weapon swap, and lets go of busy, movement lock and
    override when it ends.
  - `WeaponController.SetBusy` stops ordinary attacks and facing while a special moves the
    character.
  - Strike hits predict their own knockback (`Knock`), and the Knockback juice skips them.
  - With nothing targeted, a special aims at the nearest enemy within `AIM_RANGE`.
  - E belongs to a ProximityPrompt while one is on screen.
- **Server:**
  - `SpecialAttackService` checks the weapon is in hand and usable and the cooldown is over.
    Cooldowns are per weapon, so swapping never resets one.
  - It opens a window in `WeaponValidator.OpenSpecial` and relays `Combat.SpecialUsed` (the
    trimmed `show`) to whoever sees the player's shots (`ShotService.SeesShotsOf`).
  - Strikes skip the seq order. They count only while the window is open
    (`Duration` + `WINDOW_GRACE`), up to each strike's `Count` and no faster than its
    `Interval`. A strike with neither (Overdrive's `Rapid`) spends the ordinary fire budget at its
    own cooldown.
  - A strike's reach is measured from where the player stood when they used the special, as well
    as from where they stand now, because its points were picked there.
  - A refused use gets `Combat.SpecialRefused`, and the client ends the session. Requests closer
    together than `REQUEST_GAP` are dropped.
  - The cooldown of the weapon in hand is on the Player attributes `SpecialReadyAt` (server time)
    and `SpecialCooldown`.
- **Player animations:** each special's `Animation` (an AnimationsConfig key) plays from the
  moment it's used (`SpecialSession:PlayAnimation`). It plays at Action3, above the weapon's hold
  (Action) and shots (Action2), and replicates to others on its own.
  - A one-shot plays out its recovery after the special ends, unless the special is cut short.
  - One built with `Hold` freezes at its "Hold" marker until the special ends (none uses it
    now: Lead Wall lets the player walk, so it has no animation and the minigun's own hold
    and shoot play).
  - They're built in code by `tools/SpecialPoses.luau` on `tools/PlayerPoses.luau`, a shared R15
    pose library: hand and foot targets solved by two-bone IK (MeleePoses' solver, extended to
    guns the way GunPoses holds them).
  - Each is timed to its special's config, so change both together.
  - To rebuild: join the two files into a temporary ModuleScript under `src/shared/Combat` and
    `loadstring` it in Edit. It builds into `Shared.Assets.KeyframeSequences.Specials`; preview
    with `"kfs:Specials/<Name>"`.
  - Then republish through Open Cloud, as group 423275116, and move the sources to
    `ServerStorage.KeyframeSequences.Specials`, where the published ones' sources are now.
  - `Packages/AnimationIds` resolves AnimationsConfig keys, `kfs:` included, for both
    `AnimationController` and `EnemyAnimations`.
- **Not in the hub:** while the player is home (the `AtHome` attribute) the button is hidden
  (through `HUDGate.SetVisible`) and E or Y does nothing.
- **HUD (Studio):** `HUD.SpecialAttack` is a raised two-look button reading "[E] Special Attack"
  (`SpecialAttacksConfig.LABEL`; `{name}` would put the special's own name back). `Main.ReadyColor` (orange)
  and `NotReadyColor` (red) switch with readiness. `FreePos.CooldownBar` shrinks with the
  cooldown, the label counts it down, and `UIScale` pops when it's ready again.
- **Teammates** see a special through its `Show`. Its shells and shots arrive as ordinary
  `ShotFired` relays drawn on the strike's config. Storm Field's real zaps are local only, so
  teammates see cosmetic bolts.
- **Adding one:** give the weapon a `SpecialAttacksConfig.Items` entry naming an existing Kind
  (its strikes named as the Kind's `Strikes` list), or write a new Kind module with `Strikes`,
  `Run` and optionally `Plan`/`Show`, plus its look defaults under `Kinds`.

### Critical hits: `CritConfig`, `Combat/Crit`, `CritService`, `CritJuice`, `CritButtonController`

Every hit a player lands may crit for `CritConfig.DAMAGE_MULTIPLIER` (2) times its damage
(`DamageMath.Critical`, after a blast's falloff or a chain's jumps).

- **The roll (`Combat/Crit`):** `Random.new(seed + Seq x 7919 + target x 104729)` below the chance,
  the same on both sides. The seed is a random number the server gives each player on join (the
  `CritSeed` Player attribute); the target is the enemy's id. Every
  pellet of one attack on one target shares its roll.
- **Client predicts, server decides:** `EncounterContext.ApplyHits` rolls at once and
  sets `hit.Crit`. The server (`CritService.Decide`, from `EncounterService.onHits`) rolls the same
  and keeps the answer on the shot (`shot.Crits`). Since
  the client knows its rolls and Seqs may skip, a budget (`CritConfig.BUDGET`: each roll adds chance x
  `SLACK`, each crit spends 1, capped at `CAP`) refuses crits beyond that rate; an honest player is
  refused about once in 3,500 crits. `EnemyHealth` changes carry `Crit`, so teammates see crits and
  the server's word settles the number.
- **The chance:** `BASE_CHANCE` (15%), raised by `CritConfig.LADDER` (25%, then 30% to 100% in 5s),
  each step its own pass in `MonetizationConfig.GamePasses.Crit` (a developer product granted by
  `MonetizationService` like every pass here). A step counts only when every step before it is owned
  (the unbroken run), so a prompt bought out of order adds nothing until the gap is filled.
  `CritService` keeps the `CritChance` and `CritStep` Player attributes and refreshes them on a grant
  and on every purchase request (a grant whose save timed out fires no handler);
  `ShopService.SetPurchaseCheck` makes the shop refuse any step but the next. The 16 products were
  created through Open Cloud on 2026-11-19 (8 to 2,500 Robux, thumbnails in
  `Art/KillZombies/export/products/Crit*.png`).
- **The look (`CritJuice`, on every weapon, attached after its own juice so its flash wins):** a
  red-orange flash and a spark burst on the enemy; for your own crit, shake, a haptic and the crit
  sting (`JUICE.SOUNDS`, `SFX.Crit`: a Pro Sound Effects Tonal Impact, two takes, under a sharp anvil ding), at most once per `JUICE.GAP`, and a
  hit-stop at most once per `HIT_STOP_GAP` (a fast gun critting every shot would otherwise stall the
  fight's render clock behind the server's). The
  number is a clone of `Assets.BillBoards.CritDamageNumber` (Studio: `Holder{UIScale, Tag "CRIT!",
  Number}`, yellow-to-red), merged per enemy apart from normal numbers, popping and rocking
  (`CritConfig.NUMBER`). Teammates' crits flash and show the number, without the sting.
- **HUD (`HUD.PlusCritical`, Studio):** `Main.TextLabel` reads the next step's chance, "25% Critical"
  (`HUD.LABEL`), or "100% MAX", `FreePos.PriceLabel` the next step's price ("Only 49"), hidden at max; a click
  asks the server for the next step through `Shop.RequestGamePassPurchase`. A step landing after a
  click pops the label with a shimmer.

### Area fights (Type 1): `EncounterService`, `AreaPresence`, `EncounterContext`, `EncounterHudController`

- **Biomes and stages:** each of the twelve map areas (a biome: Green Fields to Stormpeak
  Highlands, `AreasConfig.Biomes`) is played as `STAGE_COUNT` (3) stages in a row along the path,
  so 36 fights. Each stage has its own box under `Workspace.Functional.Areas`, map folder under
  `Workspace.Map.Areas` and `AreaEndAt` marker, all named `<Biome>_<n>` (`AreasConfig.StageKey`),
  and its own `AreasConfig.Items` entry and place in `Order`, both built from `Biomes`: shown as
  "Green Fields I/II/III", `Biome`, `Stage`, one wave, and `CageRareOdds` on the last stage
  (`LAST_STAGE_RARE_ODDS`, 3). Stage I is a wave of the biome's zombie, II a bigger one, III the
  boss alone (`Enemies = {}`, so it comes straight in); every biome has its boss now. A wave's
  boss appears after the wave's enemies die,
  and the wave ends when the boss dies. Animals, the Index, `BestArea` and the rewards go by the
  biome (`AreasConfig.BiomeOf`); fights, walls and unlocks by the stage. The last four biomes came
  from Climb for Animals Eggs: their animals, Walk animations, Index biome buttons and walk-in
  banners. Two biome names have spaces, matching their UI names.
- **The map (`tools/AreaStages.luau`, run once on 2026-11-16):** shrank every area to half its
  width and 80% of its length, then copied it twice behind itself, the copies' colours shifted
  slightly (`SHADES`). Walls kept their distance from the edge, floor art shrank with the floor,
  props kept their size. Stage boxes are now all 83 wide and 138 long (changed by hand on
  2026-11-17; the last ends near Z -5023). The hub's
  back wall got a module each side to meet the narrower entrance. Its header lists the rules.
- **Area banners:** removed 2026-11-23 (the walk-in biome banner and the recommended-weapon
  popup, `WalkInAreaController`/`RecommendedWeaponController`; their UI is backed up in
  `ServerStorage._OldUI_AreaBanners_2026-11-23`). The `AreaEndAt` markers stay: ZoneController
  and the stage boxes still use them. Each stage's physical `StageSign` still names it and its
  recommended weapon.
- **Locked walls wait for the opening:** `AreaWallsController` keeps them out of Workspace until
  `IntroGate.WhenFinished`.
- **Presence:** "inside" means standing in the box, or having stepped out less than
  `PRESENCE_GRACE` (3s) ago. Dying counts as stepping out. Grace is per area, and adjacent areas
  work. "Inside" scales enemy health and earns the reward; it no longer keeps a fight alive (see
  Lifecycle). The player attribute `CombatArea` drives the HUD. An area that's locked for the
  player on this run never counts as stood in, so a player who gets past its wall starts no fight
  and earns nothing.
- **Runs (`AreaRunService`, `AreasConfig.RUN`):** area progress doesn't persist. A run is one
  trip out from the safe zone, owned by a party: it remembers the stages the party has cleared
  since it set out. It resets when every member is alive and standing in
  `Workspace.Functional.SafeZone` (an invisible box over the hub, Studio) at once: `Reset` fires,
  the party's waiting fights end "Reset", unopened cages are opened for the player (CageService),
  every wall comes back and the next trip starts from Green Fields I, with a toast. A solo death
  respawns the player in the hub, so it resets their run. Party changes: joining merges both runs'
  clears; leaving or disbanding gives each new party a copy. Those handlers connect in `Init`, so
  they run before EncounterService's for the same signals. Nothing about a run is saved.
- **Unlocks (`AreaUnlockService`, `AreaWallsController`, `AreaRunClient`):** areas open in
  `AreasConfig.Order`: the first always, each other one once the run has cleared the one before it
  (`AreasConfig.IsOpen`, the same on server and client). The server sends every area's box on join
  (`Areas.Boxes`) and the run's cleared list whenever it changes (`Areas.Run`, with `justCleared`
  for a fresh clear). `AreaRunClient` holds both; the walls and the Go Home pads `Observe` it. Each
  client clones `Assets.NotUnlockedWall` across the front (+Z) side of every locked area's box, as
  wide as the box; the area a clear just opened sinks its wall after `LOCKED_WALL.SINK_DELAY`
  (no toast), and on a reset every wall comes back. The profile's `UnlockedAreas` is still saved, but
  only as the furthest area ever reached (`GetBestArea`, for rewards and offers); it opens nothing.
  Saves from before stages held biome names; `Data/Migrations` turns the furthest one into every
  stage up to and including that biome.
- **Go Home pads (`GoHomePadsController`, `GoHomeService`, `AreasConfig.GO_HOME`):** a glowing
  platform (`Assets.GoHomePad`, Studio: a neon disc, a force-field glow, sparkles, a light and a
  "Go Home" BillboardGui) rises `APPEAR_DELAY` after a stage is cleared, near its far end
  (`GoHomePadCFrame`: `EDGE_OFFSET`, or the biome's `GoHomeEdgeOffset`, past the -Z edge, in
  the exit corridor by the next stage's sign, and `SIDE_OFFSET` left of the centre line), on
  every party member's client, and stays for the whole run.
  Standing on it locks movement, fades to white (`Main.ClearFlash`) and asks the server
  (`Areas.GoHome`), which checks the stage is cleared on the player's run, they're alive and within
  `MAX_DISTANCE` of the pad, and `COOLDOWN`, then streams the hub in and moves them to
  `Workspace.Functional.GoHomeSpot` (Studio). Only that player goes home; the run resets once the
  rest of the party is home too. A refused trip leaves the pad resting until the player steps off.
  Pads beyond `DRAW_DISTANCE` of the camera stop animating, and a pad placed before the map
  under it streamed in finds the ground once the player is near.
- **Lifecycle:** a fight belongs to a party and an area, at most one per party per area. Walking into
  an area starts one, healing every living party member to full wherever they stand
  (`FULL_HEAL_ON_START`), unless the run has already cleared it. Its first wave spawns at once
  (`START_DELAY` 0, `startEncounter` runs `advance` straight away); a wave that is only its boss
  (stage III) brings the boss in at once, without `BOSS_DELAY`. Walking out doesn't end it: with no member inside it rests (`Paused`): each
  enemy finishes the attack it's in, then walks back to the middle of the area and waits, hurt as
  it was, until someone comes back. Nothing new starts, no wave comes, Persistent attacks wait, and
  snapshots stop once they've settled (`REST_SETTLED_DISTANCE`). It ends "Cleared" when the last wave is beaten (the run marks the stage
  first, then `EncounterService.Cleared(areaName, playersInside)` fires), "Reset" when the run
  resets, or "Removed" when its party is gone or merged into one that already cleared the stage.
- **Server simulation:** enemies are data on the server: position (X/Z only), health and knockback.
  `EnemyBrain.Step` moves them `TICK_RATE` (10) times a second; enemies chase only members standing
  in the area and are clamped to the box. Positions go out on the `EnemySnapshot` unreliable remote
  (`EncounterSnapshot` buffer format), to party members only.
- **Clients:** each client builds its own models and draws them `INTERPOLATION_DELAY` behind,
  finding the ground with a raycast and falling back to the area floor. Hits are decided on the
  client and trusted immediately as pending damage; the server's `EnemyHealth` (with `By` and `Seq`)
  settles them, and `HitsRejected` undoes them. Teammates' hits get flash, numbers and death pop.
  Knockback is predicted locally and fades as the server's version arrives. Hit-stop freezes the
  client's render clock.
- **Late positions (`EncounterConfig.LATE_SNAPSHOTS`, 2026-12-05):** a client whose snapshots
  arrive later than `INTERPOLATION_DELAY` allows (high ping, a slow frame rate; Studio playtests
  measured 230 ms) would run past the newest position and see enemies stop and jump. It measures
  how late they arrive (the latest of the last `WINDOW`) and draws the whole fight (bodies,
  attacks, hazards, `LocalJudge`) up to `MAX_EXTRA` further back, eased at `ADJUST_RATE`
  (`EncounterContext.ExtraDelay`). The server's clear-hit check waits `MAX_EXTRA` longer for
  reports to match. An attack that arrives while another is drawn waits in `enemy.NextAttack`
  until the clock is `INTERPOLATION_DELAY` from its start, so the one before isn't cut short (a
  server `cutOff` swaps at once); `Hazards.AttacksOf` includes it.
- **Freezing (a weapon's `Freeze`, `CombatConfig.FREEZE`):** each hit from a freezing weapon adds
  its damage to the enemy's chill; a gap over `CHILL_GAP` resets it. At `Freeze.Share` of its max
  health it freezes for `Freeze.Duration`: `EnemyBrain` skips it (others still keep their distance),
  it starts no attack and the one it was in the middle of is called off, and it isn't knocked
  back. It can still be hurt. It thaws on time with no chill, so nothing stays frozen for good.
  Bosses freeze too. The server tells viewers once (`EnemyFrozen`, with the thaw time; late
  viewers get `FrozenUntil` with the enemy) and each client puts an `Assets.IceCrystal` around it,
  sized from its bounding box with a square footprint (`CRYSTAL_PADDING`, `CRYSTAL_MIN_SIZE`),
  popping out and fading on the thaw, in `Workspace.EncounterIce` where no hit can find it. Its
  animations hold mid-pose and it takes no predicted knockback or hit lean. A frozen enemy that
  dies shatters (a burst of `SHATTER_COLOR`). The world boss freezes like any boss.
  `EnemyFrozen` names the weapon, whose `Freeze.Sound` plays as the enemy freezes and `MeltSound`
  as its crystal melts (not on a shatter), for a local player within `SOUND_RANGE`.
- **Only from inside:** a player can only hurt a fight's enemies while standing in its area, as
  only they can be hurt by it. The client's `GetTargets`/`TargetOf` skip enemies of a fight whose
  box (sent in the sync as `AreaCFrame`/`AreaSize`) the player isn't standing in, so auto-shoot
  stays quiet outside; the server refuses hits from an attacker further than
  `ATTACKER_AREA_TOLERANCE` outside the box.
- **Hit checks:** the server checks each target is alive, belongs to the attacker's party, is past
  `HittableAt`, is within the weapon's reach plus `RANGE_TOLERANCE` of where the attacker stood
  (measured to its edge), and that the shot still has a hit to claim on it (see Weapons).
- **Enemies hit back (`Combat/EnemyAttacks`, `EnemyAttacksConfig`):** each enemy's `Attacks` (by
  name) name a `Kind`, a module in `Shared.Combat.EnemyAttacks` holding both halves of that attack
  (its header documents the interface). `Common/` holds helpers kinds share and isn't a kind:
  - Server: `Melee` (nearest member within `Range` of the edge, still in `Range` at the hit).
  - Client:
    - `WindupGlow`: red glow through the wind-up, the glow layer of the model's `Tint`.
    - `GroundLift`: every ground telegraph (`GroundCircle`, `GroundSector`, `GroundStrip`,
      Flood's glow) and every reward cage samples its footprint and draws on the highest
      ground under it (at most `EnemyAttacksConfig.GROUND_LIFT.MAX_STEP` up), so the path down
      an area's middle, 0.6 studs above the grass, never covers one. New telegraphs use it.
      Their layers sit clearly apart (`GROUND_LIFT.THICKNESS`, `OUTLINE_LIFT`, `FILL_LIFT`):
      anything closer flickers against floor decals.
    - `GroundCircle` and `GroundSector`: ground telegraphs, a circle and a cone, each with a fill
      that grows by server time.
    - `Impact`: a landing burst, plus shake and sound scaled by distance.
    - `Lean`: a whole-body pose over the feet.
    - `Mouth`: where it spits or breathes from (a `Mouth` Attachment, else the Head).
    - `Arms`: poses the shoulders (forward/out, held over the animations). A `Rig` (an attack's
      `ArmRig`) names the joints and axes: `Arms.R6` by default, `SWAMPJAW_ARMS` in
      `EnemyAttacksConfig` for the Swampjaw.
    - `Jaw`: opens a jaw Motor6D (`JawJoint`, `JawAxis`; the Swampjaw's lifts its upper snout):
      `Set`/`Close` for the code pose, `Hold`/`Release` to hold it over a playing animation (its
      `Transform` on `PreSimulation`). Charge's `AnimatedJawOpen` (the Swampjaw's Gator Lunge)
      uses `Hold`.
    - `PuddleSlow`: the local player's slow while standing in a puddle.
    - `Whirl`: the spin-on-the-spot pose (Spin, StrawBurst).
    - `GroundStrip`: a line telegraph that fills from its start.
    - `AttackAssets`: clones an attack's parts from `Shared.Assets.BossAttacks`.
    - `BoneStrip`: bends a skinned strip of cloth (a MeshPart whose bones B00, B01... are each
      a child of one root bone) by placing every bone's `WorldCFrame` along a path each frame:
      `path(s)` gives the point `s` studs back from the tip and its face direction. The Lash's
      bandage. Strips are built by `RobloxDev/Art/KillZombies/kz_bone_strip.py` and uploaded
      through Open Cloud as a Model (FBX exported with `global_scale=0.01`, or it imports 100x).
    - `Stance`: the raise / strike / settle weights for a kind that poses by hand without an
      animation (Eruption, DropRain), and `Stance.Slam`, the whole raise-then-slam code pose
      (Eruption, Spokes, Volcano, Temple) from the attack's RaisedForward, SlamForward,
      RearLean, SlamLean, SlamDrop and ArmRig.
    - `PhaseShot`: the camera for a phase's moment (Volcano, Enrage, Temple), through
      `CombatCutscene`, for players standing in that area: eases from where the camera was into
      the kind's shot from the attack's start, and back before it ends.
    - `PullZone`: drags the local player toward a point while inside a radius (the whirlpool).
    - `InArea`: whether the local player stands in the area an enemy fights in. Every party
      member draws every party fight, so anything that grabs the player (a phase's camera, the
      whirlpool's pull) checks it first.
    - `Fields`: shared Validate checks (`Fields.Positive`).
    - `AttackAssets.FindOf/CheckOf/CloneOf` take a class, for templates that aren't parts (the
      Captain's `EnrageAura` ParticleEmitter).
    - `EnemyAttacksConfig.LATE_EFFECT_WINDOW`: a one-off effect (a roar, a ship setting off, a
      pillar landing) more than this long past its moment is skipped, so a late viewer doesn't
      hear it all at once. Sounds also play only within the kind's `ImpactRange`.
    - `SolidWhenClear`: turns a part an attack leaves solid once the local player is out of it
      (FenceLine's fences, DropRain's coffins).
    - `HoldStill`: a Step that keeps the enemy on its plan's spot, facing a direction.
    - `Debris`: chunks of an attack's assets thrown up on physics, fading on their own (Quake's
      ring, RollingLog's smash, the volcano, the temple's pillars).
    - Knock directions: `Hazards.Sideways(start, direction)` throws a player sideways out of a
      line (Charge, Blast, Temple), `Hazards.Forward(direction)` along it (RollingLog, Sweep).
    - `EnemyBrain.RandomPoint(bounds)`: a random spot in the area (Volcano, DropRain's scatter).
    - `Spikes`: something bursting up out of the ground (`Raise`, from the attack's
      `SpikeAsset`, `SpikeScale`, `RiseTime`, `SpikeHold`, `SinkTime`...) or a lightning bolt
      striking (`Bolt`, `BoltAsset`); Eruption, Grid, Flood, Mark, Cage, Rotor and Charge's
      trail use it.
    - `AreaFrame`: the area's box as plain numbers in a plan (`FromBounds`, `Point`,
      `ToLocal`) and `Reach(seconds)`, how far a player can run.

  Kinds:
  - `Animation`: Melee, and plays the attack's `Animation`; `Windup` = seconds from the
    animation's start to its impact.
  - `Lunge`: Melee; leans back, then lunges.
  - `JumpSmash`: leaps at a member within `MaxDistance` (and past `MinDistance`, if set) and
    hits everyone within `Radius` of the landing spot; a ground circle fills as it lands; no glow.
  - `Lob`: throws a projectile on an arc at a member between `MinDistance` and `MaxDistance` and
    hits everyone within `Radius` of where it lands; a ground circle shows the spot; it throws at
    `LaunchTime` and the projectile lands at `Windup`.
  - `Cone`: locks onto the nearest member within `Range` of its edge and hits everyone in the
    `Angle`-wide cone toward them; a ground sector fills, then a particle spray. The spray
    starts `HitDelay` before the first hit (which stays at `Windup`), lasts until the last tick,
    and follows the mouth as it lurches. It faces the cone until the attack ends.
  - `Spin`: starts when a member is within `TriggerRange` of its centre, pauses through
    `Windup`, then spins with both arms held out stiff and chases that member at `FollowSpeed`
    until its last tick, hitting everyone within `Radius` of it (each player at most once per
    `RehitDelay`). A ground circle fills through the pause and travels with it.
    `Common/Arms` holds the arms: it turns the shoulders' C0 and zeroes their `Transform` on
    `PreSimulation`, between the Animator writing it and the joints being placed (set from
    Heartbeat, the next animation step overwrites it), so idle and walk can't move them.
    `Step` gets the tick's `context` as a fourth argument, for kinds that follow a target.
  - `FenceLine`: turns to a member between `MinDistance` and `MaxDistance`, raises a pitchfork
    overhead with both hands and stabs it in `StabReach` ahead; then a line of fences bursts up
    toward where they stood, one per tick `SegmentSpacing` apart, each hitting whoever is on its
    stretch (once per attack). A `GroundStrip` shows the line. The fences stand `HoldTime` and fade
    on their own timer, outliving the attack. With `FenceCollides` each turns solid once risen
    and clear of the local player, so it never wedges anyone. The pitchfork is
    welded to the right arm where it sits at the stab pose (`ForkOffset`, `Arms.PosedOffset`).
  - `StrawBurst`: spins on the spot (`Common/Whirl`) throwing a clump every tick on an arc;
    each bursts into straw spikes where it lands, hitting everyone within `Radius`, under a
    ground circle that appears as it's thrown. Each landing spot is picked on the server
    `AimAhead` before its throw (every `AimEvery`-th at where a member is then, the rest
    scattered), so it tracks players who run in a straight line.
  - `Charge` (the Swampjaw's Gator Lunge, the Thornstalker's Antler Rampage): a strip toward a
    member between `MinDistance` and `MaxDistance` (`Overshoot` past them); it crouches with its
    jaws open, charges down it in `DashTime` and snaps them shut at the end; a player it runs
    through (within `HitWidth`) is thrown sideways out of the line. With `Dashes` above 1 it
    skids, turns for `TurnTime` while a new strip fills toward the member nearest it, and charges
    again: each further leg is picked by `Step` `AimAhead` before the last one ends and sent
    through `Update` (server `attack.Legs`, client `attack.State.Legs`). Each leg is its own
    `KnockGroup`, so each charge can throw a player. `TurnAnimation` plays between dashes.
  - `Spokes` (the Thornstalker's Bramble Spokes, the Undead Yeti's Crystal Lanes, the Molten
    Colossus's Explosive Lanes and Magma Fissure): it stomps at `Windup`; lanes from
    `InnerRadius` out light up `TelegraphTime` before, then something races out along every
    lane at `RunSpeed`. `Ticks` waves `TickInterval` apart, each turned `WaveTurn` degrees.
    Three layouts: a wheel (with a member within `TriggerRange`; `Spokes` lanes `Length` long,
    turned at random, `WaveTurn` half a gap by default), a fan (`SpreadAngle`: `Spokes` lanes,
    odd, `SpreadAngle` degrees apart with the middle one on the nearest member between
    `MinDistance` and `MaxDistance`) or `Layout = "Targets"` (one lane at each member in that
    range, up to `MaxTargets`). An aimed lane reaches `Overshoot` past its member, at most
    `Length` and never past the area's edge; the plan carries each lane's `Angle` and `Length`
    (`plan.Lanes`). `SegmentStyle` "Rise" bursts `RootAsset` segments up (emitters on the asset
    run while they stand `RootHold`) with a `TipAsset` clump at the end; "Explode" sets off a
    fireball (`Effects.Fireball`) every `SegmentSpacing` studs and a bigger one at the end.
    `TipAsset = false` leaves the clump out (a dust burst instead). `LavaBlast` puts each
    explosion over a lava blast (`Common/LavaEffects.Blast`: fire jets, flame, ash, cinders, a
    pressure ring), the fireball shrunk by `ExplodeCoreShare`/`ExplodeCoreTimeShare` (the
    Colossus's Explosive Lanes). `SegmentStyle` "Rift" burns the lane open as a crack of lava
    (`LavaEffects.Rift`), `SegmentSpacing`-stud stretches laid flush (its Magma Fissure).
    Their look is `EnemyAttacksConfig.LAVA_EFFECTS`.
    Hazards: a Box per lane per wave that grows outward with the run, one hit per wave; with
    `BurnTime`, another per lane that keeps burning that long after the run (`BurnDamage` every
    `BurnRehit`, `Knock = false`), judged after the attack ends too. `StompAnimation`.
  - `Blast` (the Molten Colossus's Core Blast): plants itself facing a member between
    `MinDistance` and `MaxDistance`; its `CorePart` (the Motor6D moving it) swells and lights up
    while a strip `HitWidth` wide fills down the lane (`InnerRadius` to `Overshoot` past them, at
    most `Length`, never past the edge). At `Windup` a beam tears from the core down the
    lane at `BlastSpeed`; its hazard is a Box growing with the front, held `BlastHold`, throwing
    players sideways out of the line. `BlastAnimation`. The beam is its `BeamTemplate` from
    `Shared.Assets.Effects` (`CoreBeam` by default; `GoldBeam` and `LavaBeam` are spare).
    `BeamStyle` "Laser" makes the template an animated laser model instead, drawn by
    `Common/LaserModel` (its header lists what a template holds: an `Emitter` with a `Tip`,
    `FlashBlade` sparks, `Filament` bolt chains, `Phase` wave nodes, `Pulse*` beams, a
    `MuzzleBloom`, and a `TexturePlane` of scrolling tiles; tunables `LASER_BEAM`). The
    Colossus's is `Effects.GoldenChestLaser`; its tile texture is the group Decal 91676239474969
    (image `rbxassetid://113814952181346`, `Art/KillZombies/export/textures/GoldenChestLaser.png`).
    A template beam has: Beams between its `Start` and `End` attachments (`WidthShare` attributes), emitters
    with a `Loop` attribute running while it fires, the rest bursting (`VFXUtils`), `Tint`
    "Beam"/"Core" taking `BeamColor`/`BeamCoreColor`, and copies of its `Ring` part sent down
    the beam (`Ring*`). Without a template it draws two neon boxes.
  - `SackBurst` (`Common/SackBurst`, `EnemyAttacksConfig.SackBurst`): a feed sack bursting where
    it lands, from `BossAttacks.Cagebreaker.SackBurst`. The Cagebreaker's `SackThrow` plays it.
  - `Volcano` (the Molten Colossus's phase 2; Persistent): slams at `Windup` and a volcano rises
    in the middle of the area (moved off the boss if it stands there) over `RiseTime`, while
    party members standing in the area watch it from their side (`CombatCutscene`). Then,
    until the boss dies, a lava blob arcs out of its crater every `DropInterval`, landing
    `FlightTime` later at a random spot clear of it (every `AimEvery`-th within `AimJitter` of a
    player); a red circle shows the spot `WarnTime` before it lands. The server picks each
    spot as it launches (`Step`, sent as updates); hazards are a circle per blob. The volcano
    is solid once clear of the local player, enemies walk round it (`Obstacles`), and it
    crumbles when the boss dies. `SummonAnimation`.
  - `Sweep` (the Sunken Captain's Pirate Ships and Tidal Wave): raises a hand and at `Windup`
    movers cross the whole area at `Speed`, `HitDepth` deep, drawn on the fight's render
    clock like everything else (hit-stop holds them as it holds their hazards). `Layout = "Lanes"`: `Lanes` ships
    `LaneWidth` wide side by side (`LaneGap` apart) across the area's width (local X), the band
    centred on the nearest member, each `LaneDelay` after the last from a random side; each lane
    lights `TelegraphTime` before its ship sets off. `Layout = "Wall"`: one wave the area's
    width sweeping its length (local Z) from a random end, with a `GapWidth` gap lit green
    (`GapColor`). Movers are `MoverAsset` tiles (front -Z first), each stretched across to cover
    its share of the width exactly, that bob and spray; they outlive
    the attack (their hazards linger). A Box per mover (two for a wall, either side of its gap),
    thrown a short hop forward (a long throw carries players out of the area). `SummonAnimation`.
  - `Enrage` (the Sunken Captain's phase 2; Persistent, Invulnerable): looks up at the sky and
    roars at `Windup` (a red flash, burst and shake) while party members in the area watch from
    low in front (`PhaseShot`); then a red haze (its `AuraAsset`, the `EnrageAura` emitter in
    `BossAttacks.SunkenCaptain`) rises off it until it dies. It
    hurts nobody: the phase's `CooldownScale` is what makes it attack more often.
    `RageAnimation`.
  - `Roar` (the Fossil Warden's Ancient Roar): with a member within `TriggerRange` it rears back
    and roars at `Windup`; a circle hazard of `Radius` throws and stuns (its `Knockback`). With
    `Damage = 0` it doesn't hurt, and `LocalJudge` skips the hurt flash for a 0-damage hit.
    `RoarAnimation`.
  - `Temple` (the Fossil Warden's phase 2; Persistent, Invulnerable): slams at `Windup` and a
    ring of `PillarCount` pillars (`PillarAsset`, scaled to `PillarHeight`) rises one after
    another round the area, `EdgeInset` in from its edge, watched from above (`PhaseShot`).
    Then every `ToppleInterval` the server picks a standing pillar (every `AimEvery`-th at a
    player in reach, no more than `MaxAimAngle` off inward; the rest inward within
    `InwardJitter`) and sends it (`Step` update); its lane lights `WarnTime` before it lands and
    it tips over its last `FallTime`. A Box hazard per topple throws players sideways out of the
    lane. Each pillar is `PillarRadius` x 2 across and `PillarHeight` tall, which is also its
    lane's width and length, its hinge and enemies' clearance. A fallen pillar lies solid
    `LieTime`, crumbles, and `RebuildDelay` later a new one rises in its slot (server
    `SlotBack`, client `afterFall`, the same timing). Enemies walk round the slots
    (`Obstacles`). A late viewer gets every slot still down through its `Recap`.
    `SummonAnimation`.
  - `RollingLog` (the Thornstalker's Rolling Log): turns to a member between `MinDistance` and
    `MaxDistance`, rips a `LogAsset` up (`LiftTime`), holds it overhead (`HoldOffset`), and
    bowls it over `ThrowTime` onto the ground `StartForward` ahead at `Windup`; it rolls at
    `RollSpeed` straight to the area's edge (`EnemyBrain.DistanceToEdge`, at most `MaxRoll`) and
    smashes into `ChunkAssets`. A strip `HitWidth` wide shows the lane until it's gone. Hazard: a
    Box `HitDepth` deep rolling with it, Airborne dodge (jump it). The log belongs to the
    attack, so `Recovery` covers the longest roll and it stands watching. `LiftAnimation`.
  - `MudBomb`: heaves mud overhead and lobs one at each of up to `MaxTargets` members; each splash
    hits within `Radius` and leaves a puddle (`PuddleRadius`, `PuddleTime`) that slows to
    `SlowMultiplier`. The slow is client-side (`Common/PuddleSlow`): it sets the local
    Humanoid's WalkSpeed to `StarterPlayer.CharacterWalkSpeed` times the multiplier, leaves it
    alone while something else holds it at 0, and only puts it back if it's still the slowed value.
    With `PuddleBubbles` (the Swampjaw's) the puddle gurgles: copies of the folder's `MudBubble`
    swell and pop on it (`EnemyAttacksConfig.PUDDLE_BUBBLES`).
  - `Quake` (Swamp Quake): rears up and slams; a ring rolls out from `StartRadius` to `MaxRadius`
    at `RingSpeed`, with debris. It hits members it passes on the ground; jumping as it arrives
    clears it (a Ring hazard with the Airborne dodge). With a `PullRadius` it's a whirlpool (the
    Sunken Captain's): from `PullFrom` until the slam, `SwirlAsset` pieces turn round it and each
    player's own client is dragged toward it at `PullSpeed` (`Common/PullZone`).
  - `Lash` (the Pharaoh Mummy's Bandage Lash): turns to a member between `MinDistance` and
    `MaxDistance`; a `GroundStrip` shows the line from the hand's spot (`HandSide`, `HandForward`
    from its centre, the same on every side) to `Overshoot` past them. At `Windup` the bandage
    (`Common/BoneStrip`, `StripAsset` with `TipAsset` on its end) unrolls down it in
    `ExtendTime`, rippling. Its hazard is a Box that grows with the bandage and catches one
    player (`Victims = 1`); its `Knockback` has `Pull`, so the caught player is pulled to
    `StopShort` studs from the boss and held for the stun, while `WrapLength` studs of the
    bandage spiral round them. The caught player's own client sees the catch at once (its
    judge's hit under the "Lash" group); everyone else hears the UserId from the server
    (`Step` returns it once, from `HazardJudge.VictimsOf`) and the bandage glides onto them.
  - `Eruption` (Sand Eruption): with a member within `TriggerRange` it slams its fists down at
    `Windup`. The ground round it is cut into `Slices` pie slices out to `Radius`, turned to a
    random angle each time and dealt into its `Ticks` waves (slice i in wave (i - 1) % Ticks + 1),
    `TickInterval` apart. Each slice's `GroundSector` lights `TelegraphTime` before its wave;
    then `SpikesPerSlice` copies of `SpikeAsset` burst up across it. Sector hazards, once a
    wave. Dodge by standing in a slice that isn't about to go.
  - `DropRain` (Sarcophagus Rain): arms up, and in each of `Ticks` waves a `DropAsset` falls on
    every member (up to `MaxTargets`), spots picked by the server `AimAhead` before each wave's
    circles show (`Step` updates, like StrawBurst), `FallTime` before it lands. It stands
    `StandTime`, solid once clear of the player (`Common/SolidWhenClear`), then crumbles.
    `ScatterCount` more a wave land anywhere in the area (the Fossil Warden's Ruin Collapse),
    and with a `LandAsset` the drop shatters on landing and that (a rubble pile) stands instead.
    Hazard j of wave w is `(w - 1) * (MaxTargets + ScatterCount) + j` on both sides.
  - `FenceLine` also serves the Fossil Warden's Pillar Row: `ForkAsset = false` strikes
    bare-handed, `ArmRig` names its shoulders, `StabAnimation` replaces the code pose.
  - **Attacks over the whole area** (the last four bosses). Each holds the boss still
    (`HoldStill`), poses it with `Stance.Slam` (or its `SlamAnimation`/`SummonAnimation`) and
    carries the area's box in its plan (`Common/AreaFrame`: flat axes and size, so clients
    without the box streamed in place it the same). Every safe spot is placed within reach of
    every member in the area when it's shown (`AreaFrame.Reach`: walk speed x warning x
    `EnemyAttacksConfig.AREA_ATTACKS.REACH_SHARE`). Their look defaults share `AREA_SLAM`.
    - `Grid`: the area cut into `Columns` x `Rows` tiles; each wave strikes `WaveTimes[w]`
      after `Windup`, its tiles lit red `Warnings` (a number or a list) before, the spared ones
      green (`ShowSafe`). Layouts: `Checker` (the other colour each wave), `Lanes` (strips,
      Columns or Rows 1: all but `SafeCount` strike, the safe ones moving 1 to `MaxSafeShift`
      strips a wave, never further than a player can run), `Path` (all but a winding path
      `PathWidth` tiles wide, shifted each wave; a member it misses keeps their own tile) and
      `All` (every tile: with `Dodge = "Airborne"`, jump each pulse). A struck tile throws up
      `StrikeStyle` "Rise" props (`SpikeAsset`, `Common/Spikes`) about every `AssetSpacing`
      studs (at most `MaxAssetsPerWave`) or "Bolt" (`BoltAsset`). A Box per struck tile per
      wave (index (wave - 1) x tiles + tile), once a wave.
    - `Flood`: the whole area turns on players bar safe circles: it glows red through the
      `Windup`, the circles green; at `Windup` it erupts (`StrikeBursts`, props), hurting
      everyone outside, every `Rehit` for `HoldTime` (0: once), `Knock = false` by default.
      Layouts: `Spots` (`SafeCount` circles of `SafeRadius`, one in reach of each member),
      `Ring` (`SafeInner` to `SafeRadius` round the boss) and `Shrink` (one circle closing in
      from the whole area over `ShrinkTime`). `Decoys` more look safe until `DecoyReveal`
      before the eruption (within `DecoyDistance` of a real one). One `Flood` hazard.
    - `Mark`: up to `MaxTargets` members within `MaxDistance` each get a circle of `Radius`
      that follows them; `LockTime` before `Windup` the server pins it where they stand (a
      `Step` update), and it bursts there, hitting everyone in it once between all marks.
      `StrikeStyle` "Burst" (a fireball) or "Bolt" (lightning with an arc to each player
      caught: the Thunder Colossus's Chain Lightning). Punishes standing together.
    - `Cage`: round up to `MaxTargets` members between `MinDistance` and `MaxDistance`, a
      circle of `CageRadius` fills; at `Windup` a ring of `SpikeAsset` walls (enough to close
      it, `WallOverlap`) bursts up, hitting whoever is on the ring, standing `HoldTime` solid
      once clear (`SolidWhenClear`), trapping anyone inside.
    - `Rotor` (Persistent): `Lines` lines turning round the boss at `Speed` degrees a second
      from `InnerRadius` to `Length`, each leaving `TrailAngle` degrees behind it
      electrified; until the boss dies. One turning `Sector` per line (`LeadAngle` ahead),
      every `Rehit`, no throw. Drawn as `SegmentAsset` copies with `TrailGhosts` fading copies,
      a bolt every `BoltInterval` and a looped hum (`LoopSound`) near it.
    - Extensions of older kinds: Sweep's `Layout = "Walls"` (several walls from `Walls`, each
      `{ Axis = "Length" | "Width", At, GapWidth? }`, each gap at least a gap's width from the
      last on its axis; two at once leave only where the gaps cross) and `LingerTime` (the
      ground a wall passed hurts `LingerDamage` every `LingerRehit` but its gap's lane);
      Charge's `TrailTime` (each charge leaves a burning line `TrailWidth` wide, `TrailAsset`
      props); MudBomb's `PuddleDamage`/`PuddleRehit` (puddles that hurt); DropRain's `Sprout`
      (the drop grows out of the ground, swaps to `PrimeAsset` `PrimeTime` before, blinks and
      pops: mines); Volcano's `PullRadius`/`PullSpeed` (it drags players in: the black hole).
  - **Regular zombies' special attacks** (`Specials` and `DeathBursts` in `EnemiesConfig`, each
    biome's zombie mixing a few; numbers are first guesses for the balance pass):
    - **Stage II is tougher:** every zombie has a `<Type>II` version (same name, model and
      health) with one more special, from `STAGE_TWO_EXTRAS` in `EnemiesConfig`. Stage II waves
      use them through `stageTwo(...)` in `AreasConfig` (`EnemiesConfig.StageTwo(type)`;
      exploders have none and stay as they are).
    - Pounce (`JumpSmash` with a longer crouch, 12-35 studs) and LineLunge (`Charge`, one dash
      down a red line).
    - `Grab`: a red strip of its reach while both arms come up; at `Windup` the first player in it
      (`Victims` 1) is pulled into its arms (`Knockback` with `Pull`) and held: no moving, jumping
      or attacking (`Shared.Combat.GrabHold`, a `Stun` without its bar), squeezed for
      `HoldDamage` every `HoldInterval` (a hazard `Only` on them). `Main.GrabEscape`
      (`GrabEscapeController`, `CombatConfig.GRAB_ESCAPE`: Studio, a clone of the stun bar with a
      Hint) pops in: every press (Space, A, a click or a tap) fills the bar a step
      (`Presses` fill it; it drains `DRAIN_PER_SECOND`); full, the client sends
      `Combat.BreakFree` and pushes the player out, and the kind's `Release` lets go on the
      server (not sooner than `Presses` at `MaxPressRate`, so a client can't skip the mash).
      Otherwise it lets go `HoldTime` after `Windup`, or as soon as the held player dies or leaves
      the area; the zombie dying, freezing or starting a phase lets go at once (`Stop`). The
      server's word on who's caught wins over the client's own judge (a catch the server judged
      itself still holds the player). Held, then `ImmuneTime` after, no other grab can catch the
      player (the Player attribute `GrabImmuneUntil`, the catch hazard's `Immune`).
    - `Howl`: with `MinAllies` other regular enemies within `Radius`, it howls (a
      `Common/Shockwave` ring) and they and it walk `SpeedMultiplier` faster for `BoostTime`
      (`BoostUntil`/`BoostScale` on each server enemy, `SpeedMultiplier` read by `EnemyBrain`),
      a red aura on each (`BossAttacks.Zombies.HowlAura`, a ParticleEmitter). Hurts nobody.
    - `Burrow` (`Invulnerable`): sinks, tunnels toward its member at `TunnelSpeed` with the
      model hidden, locks its spot `LockTime` before `Windup` (a `Step` update) and bursts up
      there, a circle hazard. While it swims a mound of earth (`BossAttacks.Zombies.BurrowMound`,
      a Model, Studio) bobs along over it, leaving `BurrowFurrow` patches that fade
      (`Kinds.Burrow`: `Mound*`, `Furrow*`).
    - **Their animations** (`tools/ZombieAnimations.luau`, one set for the shared R6 rig, sources
      in `ServerStorage.KeyframeSequences.Zombie`, published to the group): Pounce
      (`JumpAnimation`), LineLunge (Charge's three), Grab (`ReachAnimation`, `HoldAnimation`
      looped, `ReleaseAnimation`), Howl (`HowlAnimation`), Burrow (`DiveAnimation`,
      `EmergeAnimation`) and Detonate (`SwellAnimation`). Each kind keeps its code pose for
      when the animation isn't set or didn't load. Timed to the attacks' config.
    - Exploders (`exploder` in `EnemiesConfig`, one per biome, `Assets.Enemies.<Zombie>Exploder`:
      the biome's zombie with a glowing Neon `Belly`, made in Studio): `Detonate` (`KillsSelf`)
      plants it, swells it and blinks it faster and faster over a circle of its blast; at `Windup`
      it dies and its `DeathAttack` goes off at once. Shot first, it bursts where it fell after
      that attack's own short fuse. Every biome's waves have one or two.
    - **Death attacks (`DeathAttack` on an enemy, a `ForDeath` kind: `DeathBurst`):** where an
      enemy dies, its blast (`Radius`, `Damage`, `Knockback`; a fireball or dust) and/or puddle
      (`Common/Puddle`, shared with MudBomb: `PuddleRadius`, `PuddleTime`, `SlowMultiplier`,
      `PuddleDamage`/`PuddleRehit`, `PuddleColor` recolouring the asset) goes off after its
      `Windup`, with the enemy gone. The server keeps the dead enemy in `encounter.Remains` (by
      id in `remains`, so hazard reports still find it) and starts the attack the next tick
      (`tickRemains`, fired as `Combat.EnemyDeathAttack` with the enemy's type); clients keep a
      stand-in with no model in `EncounterContext.Remains`, drawn and judged until it's done.
      A Revenge's wipe (`KillAllIn`) sets none off. A wave whose last enemy is dead waits for its
      death attacks to start and go off (`DEATH_ATTACK_CLEAR_WAIT`) before it ends, so the
      last enemy's blast still lands; puddles end with the fight.
    - **The special-attack limit (`EncounterConfig.SPECIAL_ATTACK_LIMIT`):** at most `SOLO` (+
      `PER_EXTRA_MEMBER` a member past the first) regular enemies of a fight are in the middle of
      an attack not marked `Basic` at once; the rest only punch until a turn frees up. Every
      regular zombie's punch or lunge, and the exploder's Detonate, is `Basic`. Bosses ignore it.
  - **Phase-only attacks:** an attack's `FromPhase` (only once that many of the enemy's
    `Phases` have started) and `UntilPhase` (only before) let a harder version take over in
    phase 2 (`chooseAttack`): Moldmaw's Spore Bloom gains a decoy, the Thunder Colossus's
    Static Floor a fourth, quicker pulse.
  - **Attack gap (`AttackGap` on an enemy):** seconds it chases between one attack ending and the
    next starting (`NextAttackAt` in EncounterService). Without one a boss goes straight into the
    next ready attack, so cooldowns rarely bind with four attacks.
  - **Boss phases (`Phases` on an enemy):** `{ { HealthBelow, Attack, CooldownScale? } }`, in
    order; `CooldownScale` multiplies its cooldowns and `AttackGap` from then on (the Captain's
    rage: a 2s gap becomes 0.7s). When its
    health first drops below a phase's share (`checkPhase` on a hit), the next tick
    (`startPhase`) calls off what it's doing, and what finished attacks left still hurting
    (Background ones carry on), and starts that phase's attack, which has Weight 0 so nothing
    else picks it (checked at load). The `EnemyAttack` remote's last argument (`cutOff`) tells
    clients to drop them too. An attack set `Invulnerable` keeps the enemy
    unhittable until it ends (`HittableAt`, set the same way on clients as it starts).
  - **Attacks that keep going (`Hazards.AttacksOf`):** a `Persistent` kind (Volcano) moves to
    `enemy.Background` when it ends: the server keeps calling its `Step` and judging its
    hazards, its `Obstacles` keep enemies out (`EnemyBrain` bounds), and clients keep calling
    its `Draw` (with `attack.Background` set; its pose is ignored) until the enemy dies. Late
    viewers get it with the enemy, plus the kind's optional `Recap(attack, now)`: the updates
    they still need (the Temple's fallen pillars), replayed through its `Update`. On clients, an ended attack whose hazards still run (a
    burning fissure) is kept in `enemy.Lingering` and judged until they're done; the server's
    `OpenAttacks` already kept it. A hazard with `Knock = false` hurts without throwing.
  - **Mid-fight cutscenes (`Combat/CombatCutscene`):** takes the camera (`ScriptedCamera`),
    holds the character (`MovementLock`) and stops the weapon firing (`WeaponController`) under a
    key, for a phase's moment. `MovementLock` and `ScriptedCamera` (Packages) are also what the
    cage drop and the weapon reveal use.
  - **Hazards (`Combat/Hazards`): how the bosses' attacks hit.** Spin, FenceLine, StrawBurst,
    Charge, MudBomb, Quake, Lash, Eruption, DropRain, Spokes, RollingLog, Blast, Volcano, Sweep,
    Roar and Temple have no `Hits` (Enrage has none either: it hurts nobody); each
    lists `Hazards(attack, follow)`: shapes (Circle, static or moving; Box, whose Center and
    Length can move or grow with time, swept between checks so a moving one can't skip a
    player; expanding Ring; Sector, a pie slice; Flood, the whole area less its `Safe`
    circles, which may shrink or be rings; a Box's or Sector's `Direction` may turn with time,
    swept between checks) with a time window, a dodge rule
    (Outside or Airborne), `Damage`, a `Group` (hit once between them), a `KnockGroup` (thrown
    once between them; default once per attack), `Rehit`, `Only` (a UserId it alone can be hit
    by), `Immune` (a Player attribute holding a server time until which that player is skipped)
    and `Victims`
    (the most players it hits between them all; the server keeps to it, first come, and each
    client holds back while as many party members in the same fight are inside it ahead of it,
    by its `ClaimOrder`, or once the attack names who was caught in `State.CaughtUserId`). They're built
    from the plan the same on every side. **The hit player's own client judges** (the user's
    call: no PvP, so only self-damage is at stake): `LocalJudge` tests the local player every
    frame on the render clock (what you see is what hits), shows the feedback at once
    (`CombatConfig.HURT.PREDICTED_ATTRIBUTE`, so HurtController skips the server's health drop),
    throws the character itself (`LocalKnockback`) and reports `Combat.HazardHit`. The server
    (`Hazards/Judge`, run by EncounterService over `enemy.OpenAttacks`, kept past the attack's
    end for late reports) takes reports that fit the hazard's window, Group and Rehit, and catches
    clear hits nobody reported: the shape shrunk by `CLEAR_MARGIN`, the report given ping plus
    `REPORT_WAIT` (`AIRBORNE_WAIT`), the player re-checked where the server sees them by then,
    then it applies the hit and sends `Combat.Knockback`. A `Knockback` with `Pull` pulls instead
    of throwing (`LocalKnockback.Pull`, toward the hazard's `KnockFrom`, stopping `StopShort`
    short, upright, on the same planar mover as a throw; the remote carries `stopShort` for it). Tunables: `CombatConfig.HAZARDS`. A
    follow hazard (Spin) is placed at the enemy as drawn on the client and from its trail,
    `INTERPOLATION_DELAY` back, on the server. A hazard kind's `Ticks` only time the attack and
    its cooldown. New boss attacks should use hazards; the older kinds (melee, Lunge, JumpSmash,
    Lob, Cone) still hit through `Hits` on the server.
  - **Deciding as it goes:** a kind's `Step` may return a value; the server sends it to the
    party (`Combat.EnemyAttackUpdate`, with the attack's `StartAt`) and the client hands it to
    the kind's optional `Update`. StrawBurst sends its landing spots this way.
  - Their parts come from `Shared.Assets.BossAttacks.<AssetFolder>` (`Common/AttackAssets`,
    checked at load), and what they leave in the world goes in `Workspace.EnemyAttackProps`
    (`Combat/WorldFilter`). A solid part is always queryable, whatever its `CanQuery`, so every
    world raycast (enemy footing, projectiles, shells, corpse flings) excludes that folder and
    the characters through `WorldFilter.Exclude`; use it for any new one. Every boss's attack parts live in
    `Shared.Assets.BossAttacks.<Boss>` (the user's source folders in `Workspace.BossAttackAssets`
    were deleted on 2026-11-23 once copied); a new boss's source parts go straight there.
  - **Shared parts:** `EncounterService.tickAttacks` does everything the kinds share. An enemy picks
    an attack that's off cooldown and whose kind's `Plan` says go (by `Weight`), stops (`Rooted`, so
    `EnemyBrain` doesn't walk it), and the `EnemyAttack` remote sends the name, times and plan to
    the party. Each tick until the attack ends (`Recovery` included), the kind's optional `Step`
    can move or turn it (`Position`, `Facing`); it runs after `EnemyBrain`, so it wins. At `Windup` the kind's `Hits`
    picks the victims, who take `Damage` and `Knockback` (`KnockbackService`).
  - **Damage over time:** an attack with `Ticks` (and `TickInterval`) hits that many times, from
    `Windup` on. `Damage` is per tick, and each tick calls `Hits` again, so someone who walks in late
    is hurt. Knockback lands only on a player's first tick. It walks again after `Recovery` (or its
    last tick, if later) and can reuse the attack `Cooldown` after its last hit.
  - **Client:** `EncounterContext` calls the kind's `Draw` every frame on the render clock.
  - **Config:** gameplay numbers go on the enemy's attack. Look values come from
    `EnemyAttacksConfig.Kinds.<Kind>`, and an attack overrides them by setting the same field
    (`EnemyAttacksConfig.Get`). Unknown kinds, missing fields and unknown animation names stop the
    game from loading.
  - **Rules:** only members standing in the area are attacked, and damage doesn't scale with the
    party. A stunned player can't swing. Dying counts as stepping out; a solo
    death that ends in the hub (Give Up) resets their run.
  - **Stun (`Combat/Stun`, client `Combat/Stun/`, `CombatConfig.STUN`):** every throw, pull or
    grab stuns the local player through `Stun.Apply(seconds, { Bar?, Pose? })`: no walking or
    jumping (`MovementLock` key "Stun") and no attacking until it ends, a later stun pushing the
    end out. Every stun lasts at least `STUN.MIN_SECONDS` (1), whatever the attack's `Stun`
    says (a `Stun` of 0 still stuns nobody). There's no ragdoll (no `PlatformStand`): the character stays under its Humanoid.
    - **Throw** (`LocalKnockback.Apply`): faces the hit, hops `Up` and slides away on its
      backside, a `LinearVelocity` in the ground's plane slowing from `Force` to 0 over
      `PUSH_TIME` (so `Force` x `PUSH_TIME` / 2 studs; a wall stops it). Its stun has `Pose`.
    - **Pull** (`LocalKnockback.Pull`): the same mover at a steady speed toward the point,
      upright, no pose.
    - **Bar** (`StunController`): `Main.StunBar` (Studio: a CanvasGroup with a UIScale, Title,
      Bar{Fill, TimeText}) pops in under the middle of the screen for every stun, however
      short, and fills to the moment they can move. `Bar = false` hides it (the grab's hold,
      which shows its own escape bar); whichever stun ends last decides.
    - **Pose** (`StunPoseController`): while a stun with `Pose` runs, `PlayerStunned` loops at
      Action4 (sitting, knees up, hands on knees, swaying in a dizzy circle), blended in and
      out (`ANIMATION_FADE_IN/OUT`). Built by `tools/StunPoses.luau` on `PlayerPoses`
      (which gained empty hands, `Neck`, `Knees` and `Loop` for it), published to the group;
      source in `ServerStorage.KeyframeSequences.Player`.
    - **Stars** (`StunStarsController`, `STARS`): `Assets.Effects.StunStars` (Studio: three
      neon yellow copies of the CosmicStar mesh) circle the head of anyone playing the stun
      animation, found through `Animator.AnimationPlayed` like `RemoteWeaponsController`'s
      swings, so teammates see them with no remote. They pop in, orbit, bob and spin, and pop
      away when it stops.
    - `KnockbackService.Throw` (the world boss and the `Hits` kinds) moves no character on the
      server: it sends `Combat.Thrown` and the client throws itself, like a hazard hit.
- **Death popup (`RespawnService`, `DeathOfferController`, `ReviveConfig`):** Roblox's respawn
  is held off (`Players.RespawnTime` set out of reach) and the service loads every character. A
  death outside any area respawns after the place's own RespawnTime. A death in an area (standing
  in it, or thrown out within its grace: `CombatArea`) opens `Main.Frames.DeathOffer` (a clone of PartyInvite) for `OFFER_TIME` (10s): Revive (a
  developer product: back where they fell, full health), Revenge (the same, then
  `EncounterService.KillAllIn` kills every enemy left in that fight once they stand in it again,
  which moves the fight on: next wave, boss or clear; hidden with nothing left to kill) or Give
  Up (home). Only products that exist are offered (in Studio one at 0 is free); with none, a death
  is a plain one. The countdown waits while a purchase prompt is open (at most `PROMPT_MAX_WAIT`;
  Give Up still works); the receipt revives (`MonetizationService.RegisterConsumable`,
  save-confirmed). A paid one that can't be used when it lands (the offer ended, a rejoin, or a
  Revenge with nothing left to kill, which still revives) is saved as a credit (`ReviveCredits` /
  `RevengeCredits` in the profile) and offered free next time. While the revived character passes through the hub
  it's held away from home (`AreaRunService.HoldAway`) until the server sees it back near where it
  fell (`HOLD_NEAR`, `HOLD_TIMEOUT`), so the run doesn't reset under it. The
  products are `MonetizationConfig.DevProducts.Revive`/`Revenge` (a product set to 0 is free in
  Studio, for testing the flow).
- **Enemy animations (`EnemyAnimations`):** `IdleAnimation` and `WalkAnimation` (AnimationsConfig
  keys) play on the client: walk while the enemy moves forward faster than
  `JUICE.WALK_ANIMATION_MIN_SPEED`, idle otherwise. Being shoved doesn't count as walking. Attack
  animations are loaded with the model so the first one isn't late. Rigs need an `Animator` under an
  `AnimationController` (no Humanoid). Enemies stand on the model's lowest point, not the root's.
- **Overhead health bars (`EnemyHealthBarController`, `JUICE.HEALTH_BAR`):** every area enemy
  this player can see gets a clone of `Assets.BillBoards.EnemyHealthGui` (a BillboardGui sized in
  studs: `Holder{UIScale, Bar{Trail, Fill, HealthText}}`, the world boss bar's look) in PlayerGui,
  adorned to its root, so the hit squash never resizes it. It reads `Enemy:GetHealth()` every
  frame (the server's health minus pending hits), pops in once the enemy is hittable, drops and
  pops on a hit while the trail holds then slides, shifts green to yellow to red, and pops away
  on death. Bosses keep the HUD boss bar (`SHOW_ON_BOSSES`). `screen_capture` doesn't draw
  BillboardGuis, so check it by eye or through its properties.
- **Hurt feedback (`HurtController`, `CombatConfig.HURT`):** any health drop, whatever the source,
  flashes that character red on every client; for the local player, `Main.HurtCorners` flash too,
  the camera shakes and a sound plays. Health regenerates through Roblox's default Health script.
- **Party scaling:** health × (1 + `PARTY_HEALTH_PER_EXTRA_MEMBER` × (members inside − 1)), with
  0.5 per extra member. It updates live and each enemy keeps its health percentage. Enemy count and
  enemy damage don't scale.
- **Visibility:** every party member sees every one of the party's fights, from anywhere, but
  only members standing in a fight's area can hurt its enemies (see "Only from inside"), and only
  members inside get rewards.

### Parties: `PartyService`, `PartyController`, `PartyConfig`

- **Membership:** every player is always in exactly one party, a party of one on join. Clients read
  it from the Player attributes `PartyId` and `PartyLeader`. `MAX_SIZE` is 4.
- **Actions:** only the leader can invite, kick or disband. Anyone can leave. A leader who leaves
  hands leadership to the next member. Accepting an invite leaves your current party first.
  Invites expire after `INVITE_TIMEOUT`.
- **Signals:** `MemberJoined(player, party, oldParty)`, `MemberLeft(player, oldParty, newParty?)` and
  `Disbanded(oldParty, members, newParties)`. `EncounterService` applies the fight rules on them:
  - **Join:** your fights come with you; one in an area where the party already has a fight merges
    into theirs.
  - **Leave or kick:** a fight where you're the only member inside comes with you; you stop seeing
    the rest, and a fresh fight starts if you're standing in an area.
  - **Disband:** each fight goes to the first member inside it, and every other member inside gets
    a copy with new enemy ids.
- **Client sync:** `reconcile(player)` keeps each client in line with its party's fights. It sends
  every sync before any `EncounterEnded`, so enemies that move between fights keep their models.

### World boss (Type 2): `WorldBossService`, `WorldBossController`, `WorldBossHudController`, `WorldBossConfig`

Rebuilt 2026-11-21 on the area-fight engine: the boss and its minions are enemies of an **event
fight** in `EncounterService`, so every `EnemyAttacks` kind, hazard, freeze, crit and juice works
on it unchanged.

- **The pool:** `WorldBossConfig.Pool` lists `Bosses` keys; the next fight's boss is picked as the
  wait starts (the countdown names it, `BossKey`/`BossName`). A boss entry names its `Enemy`
  (EnemiesConfig), `Arena`, `HealthPerExtraMember`, `FightTime`, `EntranceAttack`, `Intro`
  (cutscene shots and title), `Objective` and look. Only the Cagebreaker so far.
- **Arenas (`ServerStorage.ServerAssets.BossArenas.<Arena>`, Studio):** cloned into Workspace,
  where they were built, as `Workspace.WorldBossArena` when the join window opens, destroyed when
  the fight ends. Each holds `Bounds` (the fight's box: invisible, its bottom is the floor;
  enemies stay in it and players must stand in it to fight, so it must reach the walls),
  `BossSpawn` (faces the players), `PlayerSpawn`, and what its objective needs (`CageSpots`). The
  Cagebreaker's is the user's "Cagebreaker arena" (moved to 0, 2.14, 2500 on 2026-11-21, far
  from the map; Persistent): players spawn on the front fence's side (`PlayerSpawn` at Z 2454,
  2026-11-25) facing the gate, the boss in the middle (`BossSpawn` at Z 2500), cages on the four
  `SpawnPad`s and at the front middle, and an invisible `Colliders.Seal` closes the gap in the
  front fence. A new arena goes away from the map too, so its fight never shows from the hub.
- **Event fights (`EncounterService.StartEvent`, `SpawnIn`, `ForceAttack`, `SetHittable`,
  `KillAll`, `EndEvent`, `RefreshEvent`, `GetEnemyHealth`):** an encounter owned by a member
  list (`EventSpec.Members`) instead of a party, in its own box, with no waves. Hooks `OnHit`
  (damage for the results) and `OnKilled(enemyId, killer?)` (kills for the results; the boss
  dying ends the fight). `isMember`/`isInside`
  replace the party checks everywhere; party changes never touch an event fight. `SetHittable`
  shields an enemy (`HittableAt` 1e15, `Combat.EnemyHittable` tells viewers); attacks wait for
  `RisenAt`, not `HittableAt`, so a shielded boss still fights.
- **Phases:** `ReplicatedStorage.WorldBossState` attributes `Phase` (Idle, Warning, Intro, Fighting,
  Defeated, Escaped), `PhaseEndsAt`, `BossKey`, `BossName`, `BossHealth`/`BossMaxHealth` (copied
  every `HEALTH_INTERVAL`), `Shielded`, `ObjectiveDone`/`ObjectiveTotal`, `EncounterId`,
  `BossEnemyId`. Intro: the boss spawns at `BossSpawn` and plays its `EntranceAttack` (kind
  `Entrance`: drops from the sky, shockwave, rubble, then its slam animation as a roar) while
  each participant's client plays `WorldBoss/IntroCutscene` (shots in studs from BossSpawn, black
  bars, HUD held, `Main.BossIntroTitle`). Defeated kills the minions (`KillAll`); Escaped ends the
  event at once. After `END_TIME` everyone goes home and the arena is removed.
- **Objectives (`server/Combat/WorldBossObjectives/<name>`, `Begin(fight)` returning a stop
  function):** the boss is shielded until it completes. **Rescue** (the Cagebreaker's): a
  `RescueCage` (BossAttacks.Cagebreaker, tag `LockedCage`) at every `CageSpots` part, facing the
  middle, each holding a random `Rescue.Animals` animal at `Size` (Small), shrunk to `FitSize`.
  Each is a `LockpickService` lock (kind `RescueCage`) only participants can pick; opening it
  grants the animal quietly to the picker (their client flies it in once the door is open,
  `WorldBoss/RescueFlights` after `TrapConfig.OPEN.FLY_DELAY`, and pops the claim card), toasts
  everyone, and counts at once (`OnRescued`, `OnProgress`); the cage is removed after
  `Rescue.CleanupTime`, once it has faded. Each shut cage's `DrainBeam` (with a thin `DrainCore`
  Beam inside it, both styled on the template) runs into
  the boss's `PowerIn` attachment (on its chest cage) and the boss sits in a
  `Assets.Effects.BossShield` bubble (`WorldBoss/BossShield`); all open, the shield shatters.
  `HUD.WorldBoss.Objective` reads "Free the animals... 2/5", then "ATTACK!".
- **Joining:** Join button only, and only in the join window: the Warning phase, `WARNING_TIME`
  (10s) before the intro. Players are teleported into the sealed
  `Workspace.WorldBossArena` at once (`CharacterMover.Move`): in a row across the middle of its
  `PlayerSpawn` (`WorldBossConfig.PLAYER_SPACING` apart: middle, right, left...), facing the
  `BossSpawn`, the camera recentred behind them; when the intro's shots end, the camera eases
  to behind the character looking at the boss (`IntroCutscene` `fightView`), not back to where
  it was. They wait there, and leave only through the Leave
  button or by giving up after dying. With nobody joined the window ends straight back in Idle (no fight), and a fight whose
  participants have all left or given up ends at once.
- **Dying in it (`RespawnService.RegisterDeathSite`):** a participant who dies stays in the fight
  and gets the death popup with Revive only (back where they fell, while the fight is on). Give
  Up, the timer, or nothing to buy respawns them on `Workspace.Functional.GoHomeSpot` (+
  `HUB_LIFT`) and takes them out of the fight; a fight that ends sends anyone still on the popup
  home the same way (`RespawnService.GiveUp`). Any feature can claim deaths like this: its finder
  returns a `DeathSite` (`CanRevive`, `OnGaveUp`). A trip home must land before that player can
  join again, and Join/Leave are rate limited (`REQUEST_COOLDOWN`).
  Studio's B key opens the window (pressed again, skips it).
- **Phases:** `ReplicatedStorage.WorldBossState` attributes `Phase` (Idle, Warning, Intro, Fighting,
  Defeated, Escaped) and `PhaseEndsAt`.
- **Top middle (`HUD.TopCenter`, Studio):** a full-screen transparent Frame with a UIListLayout
  stacking `WorldBossTimer` (`WorldBossCountdownController`: a row, `Line{Countdown, Skip}` over
  `BossName`; `COUNTDOWN_TEXT`: "Next BOSS FIGHT in: 4:35" counting to the window, "BOSS FIGHT in
  progress!", the words in `BOSS_FIGHT_COLOR` as rich text), `Invite` (moved out of `HUD.WorldBoss`) and `Encounter`
  (moved out of `HUD`), then `OfflineMoney`. A hidden piece takes no room, so the Invite showing during the window
  pushes the area fight's HUD down under it, at any screen shape. The timer hides while the
  player is in an area fight (Encounter visible), in the world boss fight, or during the window
  (the Invite shows instead, whatever the player is doing). The old bottom-right
  `HUD.BossAriveTimer` is backed up in `ServerStorage._OldUI_BossAriveTimer_2026-11-19`.
- **Skip the wait (`WorldBossConfig.SKIP`):** the row's green Skip button (shown only in Idle, with
  the product's Robux price) sends `WorldBoss.RequestSkip`; the server prompts the developer product
  `MonetizationConfig.DevProducts.SkipBossWait` (24 Robux, free in Studio at 0), and its receipt opens
  the join window for the whole server with a toast to everyone. Bought while a fight is already
  coming or running, it skips a later wait instead, one per purchase in order (`queuedSkips`, with
  the buyer's name for the toast; in memory only, so a server shutdown loses them).
- **The Cagebreaker (`EnemiesConfig.Cagebreaker`, `Assets.Enemies.Cagebreaker`, converted from
  `Workspace.Bosses.Cagebreaker`):** Cage Smash (a `Quake` with `SlamsByHealth`: 2 slams above
  75% health, 3/4/5 below 75/50/25%, `SlamInterval` apart, each its own ring to jump with
  `Rubble_A/B/C` debris; the plan's `ExtraTime` lengthens the attack, `EnemiesConfig.AttackEnd`),
  Ground Smash (a `Roar` with the slam animation: throws and stuns up close, no ring), Feeding
  Frenzy (`SackThrow`: the `FeedSack` appears in `Hand_R` at the animation's Grab, leaves at
  Release, bursts (`Common/SackBurst`) and leaves a `TornSack`; the kind's `Summon` spawns
  `SummonCount` `CagebreakerMinion`s round it, none while `MaxAlive` are up) and Cage Shower
  (`DropRain` with `Trap`: `FallingCage`s rain in three waves; one landing on a player traps
  them). Minions are `areaZombie` R6s (punch, pounce, the Zombie animations). The minion template
  must sit at model scale 1 (`GetScale()`): a Model's scale also multiplies animation offsets, so
  the first copy (at 6.02) flung its legs about. The user's source rigs
  (`Workspace.Bosses`, `Workspace.Enemies`) were deleted on 2026-11-23; `Assets.Enemies` holds them all.
- **Results and Boss Tokens (`WorldBossRewards`, `WorldBossResultsController`,
  `WorldBossConfig.REWARDS`/`RESULTS`):** no damage board during the fight. The server counts each
  participant's damage to the boss (`OnHit`), animals freed (`OnRescued`) and enemies killed
  (`OnKilled`'s killer). When the fight ends, everyone who fought is paid Boss Tokens:
  `PARTICIPATION + DAMAGE_SHARE x their share of the damage + PER_RESCUE x freed + PER_KILL x
  kills` (kills capped at `MAX_KILL_TOKENS`), times `ESCAPED_SHARE` if the boss got away,
  rounded. A fight everyone gave up on pays as Escaped; one whose boss never spawned pays
  nothing; a player who left having done nothing isn't paid. `WorldBoss.Results(result, rows,
  earned)` goes to each of them, and `RESULTS_DELAY` later `Main.Frames.BossResults` (Studio, a
  clone of the Boss Shop's shell: `Columns`, `List.RowTemplate{PlayerName, Damage, Rescued,
  Kills, Tokens}`, `Earned`, `Continue`) opens with a row per player (theirs highlighted) and
  "You earned +N" counting up, after the death popup if one is open.
- **Boss Tokens (`BossTokenService`, `BossShopConfig.DATA_KEY` "BossTokens" in the profile):**
  `Get`, `Add`, `TrySpend`. `HUD.Stats.BossTokens` (a clone of the Cash row,
  `BossTokensDisplayController`) shows them and pops when they rise.
- **Boss Shop (`BossShopService`, `BossShopController`, `BossShopConfig`):** `Main.Frames.BossShop`
  (from the hub stand `Workspace.Functional.OpenFrames.BossShop`) builds a section per
  `BossShopConfig.Sections` entry and a card per item from the hidden `BossShopSection` and
  `BossShopEntry` templates (four cards a row, each a quarter of the row: the grid's cell is
  scale-wide with a `UIAspectRatioConstraint` under the `UIGridLayout`): name, the animal's
  `AnimalsConfig` Image (a `Pet` reward) or its `Image`, its info line, and a raised Buy button with its price (green when affordable; `Featured` outlines it in
  gold). Buying calls `BossShop.Buy` (Function): the server checks the item and `BUY_COOLDOWN`,
  rolls a mystery animal first (`RewardsService.RollReward`, so a failed roll takes nothing),
  takes the tokens and pays the `Reward` through `RewardsService.Grant` (items are checked with
  `IsValid` at load): animals (`Pet` with a Size, or `AreaPet` from the best area), x2 boosts
  (`MoneyBoost`), x2 Power (`PowerBoost`: `PowerBoostService` keeps the `PowerBoostEndsAt` Player
  attribute, and `Combat/PowerBoost` doubles the player's damage through `DamageMath.Boosted` on
  both sides, before a crit) and cash (`CashMinutes`, 30 min to 24 h of income). A new item is one config
  entry.
- **Traps (`TrapService`, `Shared.Combat.Trap`, `TrapController`, `TrapConfig`):** a hazard with a
  `Trap` (`{ AssetFolder, Asset, Lock }`) locks the hit player in that cage (`PlayerCage`), stood
  on the ground, root anchored, Player attribute `Trapped`. Trapped: no moving or attacking, and no
  throws, pulls or stuns (`Stun.Apply`, `LocalKnockback`, the server's knockback all skip them),
  only damage. Its lock (kind `PlayerCage`) can be picked by anyone, the trapped player too;
  opened, the player is free and immune (`TrapImmuneUntil`, the hazard's `Immune`) for
  `IMMUNE_TIME`. Dying, leaving or the fight ending lets go.
- **Lockpicking (`LockpickService`, `Shared.Combat.Lockpick`, `LockpickController`,
  `LockpickConfig`, `StarterGui.Lockpick`):** a feature registers a lock on a ProximityPrompt
  (`LockpickService.Register(prompt, { Kind, Anchor, CanPick, OnUnlocked })`, `Remove`). The
  minigame: an arrow runs round a ring of segments (`SegmentTemplate`, cloned 64 times); Space,
  click/tap or gamepad A stops it; yellow zone GOOD, green middle PERFECT, else MISS; the bar
  moves by the kind's gains; each round runs the other way, faster with progress. Rounds follow
  from a seed both sides share; the server judges each press from the client's reported server
  time, clamped to the round's start and `MAX_LATENCY`. Progress stays on the lock. A session ends
  on cancel (X, Backspace, B), straying `MAX_DISTANCE`, `IDLE_TIMEOUT`, death or the lock going.
  Movement and attacks are held while picking.
- **Opening cages (`LockedCageController`):** any `LockedCage`-tagged Model (rescue or trap) whose
  `Opened` attribute is set plays, on every client (`TrapConfig.OPEN`): the lock snapping (`Lock`
  hidden, `LockBroken` shown) with sparks, the `Door` swinging out on its hinge (its -X edge,
  `DOOR_ANGLE` over `DOOR_TIME`, Back easing), then after `FADE_DELAY` every part but the
  `Animal` fading out over `FADE_TIME`. The server removes the cage after `CLEANUP_TIME`.

### Animals and sizes (`AnimalsConfig`, `AnimalsService`, `InventoryService`)

- **Animals:** each `AnimalsConfig.Pets` entry has its `Area` (the area whose cages drop it, also
  its Index biome), `Rarity`, `DropChance` (a weight among its area's animals; Eternal ones use
  `ETERNAL_DROP_CHANCE`, below every other rarity), `MoneyPerSecond` and an optional `NormalScale`.
- **Sizes:** every animal is Small, Normal, Big or Huge (`AnimalsConfig.SIZES`: model scale ×0.5 /
  1 / 1.5 / 2 of its Normal size, chance 30/45/18/7, income and sell value ×0.5 / 1 / 2 / 4, and
  the name prefix). Normal is the model as authored in `Assets.Animals` times `NormalScale`, so a
  model that's too big or small is fixed in config. Saved animals are `{ AnimalName, Size }` in
  `InventoryAnimals` (backpack Tools carry `AnimalName`/`Size`/`AnimalId`) and `BaseAnimals`.
- **Helpers:** `GetModelScale`, `GetDisplayName` ("Huge Chicken"), `GetIncomeMultiplier`,
  `RollSize`, `GetAreaAnimals`, `RollAnimal(area, rareOdds?)`. Income is
  `AnimalsService.GetAnimalMoneyPerSecond(player, name, size)`.

### New-item popup (`AffordabilityService`, `NewItemPopupController`, `NewItemPopupItems`)

Ported from Throw Food for Animals. A feature registers a key and the list of what it could sell
the player (`AffordabilityService.Register(key, getCandidates)`, each `{ Id, Cost }`): every
weapon or trail/aura not owned, or the next base level. The best one the player's Cash covers is
the `Affordable<key>` Player attribute (the "!" marks read it), and when a Cash gain moves it up to
something pricier, `Affordability.NewAffordable` slides `Main.Frames.NewItemPopup` down ("New
Weapon!", "You can now buy", name, price, stat, picture), queued in `NewItemPopupConfig.ORDER`,
waiting while the HUD is hidden or the intro is on. Its button: the weapon shop on that weapon,
the base upgrade itself, or the Aura & Trail panel. Not after joining, and not after a purchase.

### Cages (`CageService`, `CagesController`, `CagesConfig`)

- **Server:** on `EncounterService.Cleared`, every member inside gets `CAGE_COUNT` (3) cages, each
  a rolled animal and size from that stage's biome, with the stage's `CageRareOdds` (the last
  stage's cages favour the biome's `RARE_ODDS_COUNT` rarest animals). They're saved as `PendingCages` until the pick
  (`Cages.Pick(id, index)`), which grants the animal. A new clear, the run ending
  (`AreaRunService.Reset`: the party all back in the safe zone) with them unopened, or joining
  with cages still saved, opens one of them at random (its claim card shows it; no toast), so nothing is lost; on the
  run ending, `Cages.Removed` takes that client's cages down. A cage already picked finishes its
  own reveal.
- **Client, all local:** `Cages.Dropped` builds each cage from `Assets.Cage` scaled to fit its
  animal (`FIT_MARGIN`), with the animal inside and the `StatsGui` label over it. It lines them up
  across the middle of the area, facing the player. The server sends the middle of the area's
  floor, because a player at the edge looking out would otherwise get cages behind the wall. After
  `CUTSCENE.START_DELAY` (the clear celebration plays first) it plays the cutscene: the camera
  sits on the player's side of the cages and looks up, the cages fall and bounce, the camera
  follows, then returns. Its distance is measured from the cages (`cameraSpot`): at least
  `CAMERA_MIN_DISTANCE`, further for big cages so it stays `CAMERA_CLEARANCE` in front of the
  nearest one and fits the row and the tallest cage in view (`FRAME_MARGIN`), rising to keep its
  angle and stopping short of walls. Movement is locked throughout. From the start (`CUTSCENE.SKIP_DELAY`, 0),
  `Main.CageSkip` (a `PressPrompt`, like the weapon reveal's continue) takes any press to skip:
  the cages land at once and the camera eases back over `SKIP_RETURN_TIME`. With the
  `CageCutscene` setting off there's no camera or lock: the cages fall `QUICK_DROP_HEIGHT` in front
  of the player. Each cage's
  `OpenPrompt` (on `Assets.Cage.Bottom.PromptPoint`, authored in Studio) opens it: the others
  shrink away, the picked one builds up to the reveal, pops up bigger and its parts burst on arcs,
  the animal glows its rarity's color, spins, then pops up and homes into the player like the
  kill orbs (`Juice/Homing`, `OPEN.FLIGHT`), shrinking as it closes in and following them if
  they move, then a toast.
- **The rest: "Open all" (`CagesConfig.REST`, 2026-11-24):** the cages not picked no longer
  vanish at once. They wait in place until the server says what becomes of them (`Cages.Rest`,
  sent at the pick: `CageService.startRest`, which saves them as the profile's `CageRest`).
  - **"Offer"** (the default): they lock: a pulsing gold glow (`Tint`), a padlock over each and
    `Assets.BillBoards.RestCagesOffer` (Studio: a copy of `Main.Frames.NewItemPopup`'s look with
    a gold header, `Holder{UIScale, Header.Main{Icon, Title}, Body{Subtitle, Animals,
    Timer.Fill}}`) naming what's inside and running a countdown bar. Their prompts read "Open
    the rest" and sell them all at once (`Cages.BuyRest` → the developer product
    `MonetizationConfig.DevProducts.OpenRestCages`, refused once `OFFER_TIME` + `BUY_GRACE` is
    past or while one is pending). Unbought, they shrink away when the bar runs out.
  - **"Open"** (bought; it's bought each time, there's no pass): once the picked cage's reveal is over they open
    one after another (`STAGGER`), each with a shorter build-up (`BUILD_UP_SCALE`, no camera
    push). The server grants each quietly as its reveal lands (`GetRestOpenTime`); paid ones
    left when the player leaves are granted on the next join. A receipt with no
    unpaid rest to pay (a newer pick replaced it) pays `FALLBACK_COUNT` animals from the best
    biome, so a purchase is never lost.
  - **"None"**: the guided first run's cage step, or no product in a live game. Also the
    client's own answer after `ANSWER_TIMEOUT` with none from the server.
  - A locked cage never counts as openable (`GetOpenable`), and its prompt never re-picks.
  The product is "Open The Rest" (3736208372, 29 Robux, created 2026-11-25, thumbnail
  `Art/KillZombies/export/products/OpenRestCages.png`).
- **Three Huge cages fit any area:** the row of `CAGE_COUNT` cages must fit
  `CagesConfig.ROW_MAX_WIDTH` (74 studs: the narrowest stage box, 80, less 3 each side), so every
  animal's `NormalScale` (AnimalsConfig) keeps its Huge cage at most 22 studs
  (`CageScaleFor`, `RowWidth`). In Studio, CagesController warns about any animal that doesn't
  fit, with the NormalScale that would.
- **The reveal (`CagesConfig.REVEAL`, by rarity):** the rarer the animal, the longer the build-up
  (`BuildUp` seconds; Common has none). The cage glows its rarity's color (its `Tint`) and shakes
  harder to a quickening, rising beat; from Epic the camera pushes in, from Legendary a beam of
  light rises. The burst plays the rarity's `Sound` and extra shake.
- **The label** (`AnimalStatsGui`, a 5-stud BillboardGui on the animal's top): `placeLabel` lifts
  it `LABEL.GAP` clear of the head, or above the roof when it wouldn't fit under it, and drops it
  back over the head as the cage bursts. It grows with the animal's size (`LABEL.SIZE_SCALES`:
  Big 1.25, Huge 1.5), and comes off before the animal flies to the player.
- The pick is saved at once; the server grants the animal `CagesConfig.GetOpenTime(animal)` later
  (it includes the build-up), as it reaches the player (a picked cage left unopened by leaving is
  granted on rejoin).
- The camera is driven through a render step at camera priority, so `JuiceDirector.Shake` and
  `Push` still land on top.

### Rewards and progress

- `PlayerProgress`: `IncomePerSecond` and `BestArea` (the furthest area ever reached, which
  outlasts runs: `AreaUnlockService.GetBestArea`) size the scaled rewards and money packs.
- Reward types (`DailyRewardsConfig`): `Cash`, `CashMinutes`, `MoneyBoost`, `Pet` (optional
  `Size`), `AreaPet` (rolled from the best area, `RareOdds` boosts its rarest animals). Shared by
  daily, playtime and leave rewards.
- Reward card pictures for non-animal rewards are shared in `RewardImages` (`MONEY_BOOST`, the
  2x Money pass icon), so an x2 Money reward looks the same everywhere.
- The Index pays Cash only. The group reward pays Cash. `EventsConfig.Events` holds Golden Hour
  (see Quality of life).

### Quality of life (ported from Throw Food for Animals, 2026-11-19)

Each came from Throw Food's newer copy of the shared template and was adapted to this game.

- **Income multipliers:** `AnimalsService.GetAnimalMoneyPerSecond` multiplies by Money2x, the
  timed x2 (`MoneyBoostService`), `FriendBoostService` (each friend in the server adds
  `FriendBoostConfig.PercentPerFriend`%, shown on `HUD.FriendBoost` with an Invite button),
  `GoldenHourEvent` and `ServerBoostService`. The last four are "transient":
  `CurrencyService.TransientMultiplier` divides them back out of the base income that sizes
  rewards and packs. Income is summed by each animal's `Size` (it once read a nonexistent
  `Scale`, so sizes paid nothing extra). A ridden base animal earns nothing.
- **Server Boosts** (`ServerBoostService`, `ServerBoostConfig.Kinds`): two kinds, Cash (the
  Shop's `ServerBoost` tile, income) and Power (`ServerPowerBoost` tile, damage through
  `Combat/PowerBoost`). Anyone buys a kind's next tier (x2..x10) for the whole server for
  `DURATION`; each kind has its own Workspace attributes, `HUD.ActiveEvents` icon and products
  (`DevProducts.ServerBoost` / `ServerPowerBoost`; a 0 tier is free in Studio and refused live,
  and a kind with every tier at 0 hides its tile live). `Shop.RequestServerBoost` sends the kind.
- **Damage multipliers** (`Combat/PowerBoost`, `PowerBoostConfig`, `PowerBoostService`): the
  timed x2 Power (Boss Shop), the 2x Power pass (`BoostPassesConfig.Power2x`, the
  `Power2xPass` Player attribute) and the Server Power Boost multiply together, applied by
  `DamageMath.Boosted` on both sides before a crit. The Shop's Passes section
  (`PassesFrame`, once the Gamepasses section; backup in
  `ServerStorage._OldUI_ShopGamepasses_2026-11-23`) holds the 2x Money and 2x Power pass tiles;
  the side buttons are Daily Deal, Passes, Boosts (the two Server Boost tiles) and Money.
  A pass whose product is 0 is granted free in Studio (`ShopService`).
- **Golden Hour** (`GoldenHourEvent`, `GoldenHourEventController`, `GoldenHourEventConfig`): an
  `EventsService` event (natural rotation every `SECONDS_BETWEEN_NATURAL_EVENTS`, or the admin
  panel's Events tab) doubling income under `Assets.EventSkies.GoldenHour`, with a gold flash and
  coins falling through the air (`Camera/CameraIconRain`, template `Assets.VFX.CameraIconRainIcon`).
- **Claim showcase** (`shared/Modules/ClaimShowcase`, `ClaimShowcaseController`,
  `StarterGui.ClaimShowcase.Row`, card templates `Assets.ClaimShowcase.Cash/Animal`): a card pops
  over the hotbar for every one-off Cash payout (`CurrencyService.Add`) and every animal gained
  (`InventoryService.GrantAnimal`, `GiveSavedAnimalTool`, a received gift), named with its size.
  A cage the player opened passes `quiet` to `GrantAnimal`: its reveal pops the card itself
  the moment the animal lands on the player (`ClaimShowcaseController.Show`).
- **Number badges** (`UI/NoticeCount`, template `Assets.NoticeCount`): `NoticeCount.Set(notice,
  count)` turns a tile's "!" into a count (Index rewards, playtime rewards, free gift spins).
- **Offline earnings** (`OfflineEarningsService`, `OfflineEarningsController`,
  `OfflineMoneyHUDController`, `OfflineEarningsConfig`): base income paid for the time away (at
  most `MAX_OFFLINE_SECONDS`, measured from `LastOnlineAt`, stamped every `HEARTBEAT_SECONDS` and
  in the last save through `DataManager.OnBeforeRelease`), held in `PendingOfflineCash` until `Main.Frames.OfflineEarnings` is
  closed; it waits for the intro and the tutorial. `HUD.TopCenter.OfflineMoney` shows a day's worth while
  standing in your base (`PlotController.InBaseChanged`). The popup's `BoostButton` (x5 CLAIM,
  `OfflineEarningsConfig.BOOST`) is the developer product
  `MonetizationConfig.DevProducts.OfflineEarningsBoost`: its receipt pays the waiting cash x5;
  bought after the popup already paid it plainly, it tops that up; with nothing to boost, it saves
  `OfflineBoostCredits` and boosts the next claim. Free in Studio while the product is 0; hidden
  in a live game until it exists.
- **Feedback mailbox** (`FeedbackService`, `FeedbackController`, `FeedbackConfig`): the mailbox in
  the hub (`Workspace.Functional.FeedbackMailbox`, Persistent, Studio; its
  `PromptPoint.FeedbackPrompt` says "Submit Feedback!") opens `Main.Frames.Feedback` (a clone of
  the Settings shell: `Body.Box`, `Body.Counter`, `Body.Send`). Each message is saved as its own
  key (`<unix time>_<UserId>`, with the player's best area and the place version) in the
  `PlayerFeedback_v1` DataStore, read from Creator Hub > Data Stores. Limits: `MIN_LENGTH`,
  `MAX_LENGTH`, `COOLDOWN`, `MAX_PER_SESSION`.
- **Shop gifting** (`ShopGiftService`, `ShopGiftMailbox`, `ShopGiftController`, `ShopGiftConfig`):
  every Robux shop item (Money2x and the five cash packs) has a purple `Gift` button on its tile
  that opens `Main.Frames.GiftShop`, a list of everyone else in the server (`List.PlayerTemplate`
  with `Avatar`, `PlayerName`, `Send`). Each gift is its own developer product
  (`MonetizationConfig.DevProducts.Gifts[giftId]`, priced like the item); the recipient rides on
  the buyer's profile (`PendingShopGift`) to the receipt. A pass goes to someone who doesn't own
  it (or back to the buyer if they got it meanwhile); a cash pack pays at the recipient's own
  income. A recipient who left first gets it on their next join (the `ShopGiftMailbox_v1`
  DataStore, plus a MessagingService ping to whatever server they're in). Ported from the
  Keyboard Escape template's gifting. Products at 0 are free in Studio and their buttons are
  hidden in a live game. A new giftable item: a `ShopGiftConfig.Items` entry, its product and a
  `Gift` button on its tile.
- **Favourite prompt** (`FavoritePromptController`): once a session, on finishing the guided
  first run or `SessionMinutes` in, never over a panel, a held camera or a fight.
- **Free gifts** (`FreeGiftsService`, `FreeGiftsController`, `FreeGiftsConfig`): three tiers of
  free spins every 5/15/60 minutes of session time, from the purple `HUD.LeftIcons.Spin` tile
  (countdown and ready count). The server picks the prize (x2 boosts, `CashMinutes`, an area
  animal whose size is rolled at the spin) and saves it in `FreeGiftPending` until the strip
  (`Main.Frames.GiftSpin`) lands.
- **Fuse** (`FuseService`, `FuseController`, `FuseRevealController`, `FuseConfig`): at the fuse
  machine in the hub (`Workspace.Map.Hub.FuseStation`, zone `Workspace.Functional.OpenFrames.Fuse`),
  three backpack animals of the same species and size become one of the next size
  (`AnimalsConfig.NextSize`: Small, Normal, Big, Huge; Huge can't fuse). Saved at once
  (`InventoryService.GrantAnimalAfter`), the Tool handed over as the reveal ends: the animals
  orbit into a flash, the result spins under `Assets.BillBoards.FuseResult` as its size flickers
  and lands, framed by black bars.
- **Mounts** (`MountService`, `MountController`, `MountSeatController`, `MountConfig`): R or
  `HUD.RideButton` rides the animal in hand, a Ride prompt on your base animals, or each
  EquipAnimals card's Ride button. The animal (at its size) is welded under the rider, seated on
  its `MountPoint` attachment (every template has one). Stepping into a fight or the world boss
  arena (`MountConfig.BLOCKING_ATTRIBUTES`) takes the player off. The mount's Humanoid is
  swapped for an AnimationController; its `<Animal>Walk` plays while the rider moves (the
  client `AnimationController` finds an Animator under a Humanoid or an AnimationController).
- **Speed upgrade** (`SpeedUpgradeService`, `SpeedUpgradeController`, `SpeedUpgradeConfig`,
  2026-11-24): a developer product in the Shop (`Shop.ScrollingFrame.SpeedUpgrade`, Studio, a
  cyan clone of the Server Power Boost tile: `left` "+4", `NextTierLabel` "+6" and a big
  Buy button) adding `PER_PURCHASE` (2) walk speed for good, at most
  `MAX_PURCHASES` (30) times. The count is the profile's `SpeedUpgrades` and the Player attribute
  of the same name; `Shared.Modules.PlayerWalkSpeed.Base(player)` is the player's normal speed
  (the default plus upgrades, or the admin speed) and is what anything restoring WalkSpeed reads
  (PuddleSlow, the admin reset). The server sets it on every spawn and purchase; the client
  raises WalkSpeed whenever it lands on a stale normal speed (the default, or one before an
  upgrade: a lock that saved it), leaving 0 (locks) and slows alone. Refused at the cap or while
  a purchase is pending. `MonetizationConfig.DevProducts.SpeedUpgrade` is "+2 Walk Speed"
  (3736239015, 19 Robux, created 2026-11-26, thumbnail `Art/KillZombies/export/products/SpeedUpgrade.png`). Kept by the admin data reset.
- **Sell booth** (`SellService`, `SellAnimalsController`, `SellConfig`, ported from Throw Food
  2026-11-22): walking up to `Workspace.Functional.SellPets` opens `Main.Frames.SellAnimals`, a
  grid of the backpack's animals (`Assets.SellAnimalSlot` cards, sorted by weight or value), tick
  any and Sell. `Inventory.SellSelected` (Function) sends the ids; the server re-prices each from
  the profile (`GetAnimalValue`, the `SellValue` attribute on each Tool). The old two-button
  billboard is backed up in `ServerStorage._OldUI_SellAnimalsGui_2026-11-22`.
- **Base icon and outline** (`PlotController`): the `PenGui` icon over the player's base and its
  white `PlotHighlight` show only while they're home in the hub (`AtHome`) and away from the
  base, never out in a fight.
- **Placement preview** (`PlacementPreviewController`): with an animal in hand and the mouse over
  your base, a see-through copy shows where it would land, green or red (base full: the
  `BaseAnimalCount` Player attribute `AnimalsService` keeps up to date).
- **Pen doors** (`PenDoorController`, `PenDoorConfig`, tag `PenDoor`): each base door in
  `ServerStorage.ServerAssets.Plots.PlotLevel1..7` is two leaves (`Left`, `Right`) pivoted on
  their hinges, swinging open client-side as anyone walks up. Owned bases keep theirs now.
- **Teleports** (`server/World/CharacterMover`): the one way the server moves a character far:
  streams the spot in, rechecks the character after the yield, places it (optionally anchored
  for a moment) and fires `Camera.Recenter`, which swings the camera behind the character
  (`CameraRecenter`). Go Home, the stage warp, admin teleports and the fall rescue use it.
- **Spawning at home** (`BaseSpawnService`, `PlotConfig.SPAWN`): every character spawned at
  home lands in the player's own base, `TOWARD_DOOR` of the way from its middle to its pen door,
  facing the door (`Workspace.SpawnLocation` is only where Roblox drops it first). While a
  tutorial step has a `SpawnAt`, `TutorialService.SpawnDestination` names that spot instead, so
  only one service ever moves a new character. A paid revive (held away from home) is left alone.
- **Fall rescue** (`FallRescueService`, `FallRescueConfig`): a player who sinks `FALL_OUT_DEPTH`
  below the ground is put back on the last ground they stood on, behind a black circle
  (`UIEffects/CircleTransition`), so a slip off an edge doesn't end a fight or a solo run.
- **Image preload** (`ImagePreloadController`, `AnimalsConfig.KEEP_PICTURES_LOADED`, off since
  2026-11-24: 66 of the 72 pictures are 1024x1024, about 359 MB uncompressed, and on a phone the Index's
  pictures were in by the time it opened without it): on,
  every animal picture stays loaded for the session
  (each drawn as a 1x1, 0.99-transparent label). Widening it to every UI and effect picture was tried
  and dropped on 2026-11-24: 17 UI images are 1024x1024 (shown as small icons), and the ~50 that
  could be measured came to about 109 MB uncompressed, too much for phones. Menu images are
  downloaded before the game opens instead (the intro's Images stage).
- **UI effects** added to `UIEffects`: `UIGrow` (tag a GuiObject `UIGrow` for a "press me" pulse),
  `CircleTransition` (`StarterGui.CircleTransition`), `BlackBars` (`StarterGui.BlackBars`).
- **Admin panel** (P): only `AdminConfig.IsAdmin` players: the `Whitelist` in a live game,
  everyone in a Studio test while `WHITELIST_ACTIVE` is off. `AdminService` routes to `server/Admin/AdminCommands`: Broadcast (every
  server: Announce, Shutdown, Spawn/End Event, Kick, Freeze, Unfreeze, Respawn, Kill), Player
  (queued for one player, even offline: cash, base level, Grant Animal with a size, passes,
  trails, auras, Clear Inventory, Reset Data keeping Robux purchases), Self (speed, jump,
  invisible, Teleport to Home / your base / any stage's entrance, Go To, Bring, Spectate focus,
  Ban, Unban) and Info cards (Inspect, Server Info). Client tools in `client/Admin` (Fly, Noclip,
  Freecam, Spectate with `StarterGui.AdminSpectateGui`). Tabs Player, Give, Mod, Me, Server,
  Events; rows are self-describing (`Picker`, `Kind`, `OpensFrame` attributes). The panel before
  this is backed up in `ServerStorage._OldUI_AdminPanel_2026-11-19`.

### UI in Studio

The UI is Steal an Egg's raised-button style, taken from Build Ladder (its
`docs/ui-migration-plan.md`). What that means for code:
- A raised button or header keeps its contents in a `Main` frame: `Header.Main{Icon, Title, X}`,
  `<Button>.Main.TextLabel`. It also has `Shade`/`Shadow` frames and a `Hovered` folder.
- A two-look button (Ready / NotReady) carries both looks: `Main.ReadyColor` and
  `Main.NotReadyColor` gradients, and `ReadyShade` and `NotReadyShade` frames. Exactly one of each
  pair is on. Code switches them; it never sets `BackgroundColor3`.
- New frames are built from clones of existing ones: the Settings shell (raised Header, `Body`),
  AcceptGift's Yes (green) and No (red) buttons, and Daily Rewards' two-look `ClaimButton`.
- The pre-restyle UI is backed up in `ServerStorage._OldUI_2026-10-19`.

Pieces:
- `HUD.LeftIcons`: a grid of raised tiles (Store, Weapons, Index, Pets, Playtime, Spin), each a
  TextButton with `Main{ImageLabel, TextLabel, Notice}`. Weapons has a blank icon
  (placeholder). Playtime's and Spin's labels count down to their next reward. `HUD.Stats.Money.Amount` shows Cash.
- `HUD.FriendBoost` (beside the party bar), `HUD.RideButton` (bottom middle, shown with an
  animal in hand or while riding), `HUD.TopCenter.OfflineMoney` (top middle, last in the stack, in your base). The top
  middle belongs to `HUD.TopCenter`'s stack, so a new piece there goes in it. `HUD.ActiveEvents`
  sits at the bottom right.
- `StarterGui.HideGui.Button` (`HideGuiButtonController`, `HideGuiConfig`): a slate-blue raised
  "Hide GUI" button above `HUD.AutoShoot` (a clone of it), its eye `Icon` crossed by a red
  `Slash`. It toggles the HUD like Tab (`HideHUDController.ToggleHUD`) and, being its own
  ScreenGui, stays on screen reading "Show GUI"; it steps aside while a hold has the HUD away
  (`HideHUDController.Changed`, `IsHeld`). The old unwired round `HUD.HideUI` is still there.
- `HUD.PartyBar` (above LeftIcons): `Count` ("1/4") and a hidden round `SlotTemplate{Avatar, Plus}`
  that `PartyController` clones `MAX_SIZE` times: each member's headshot (you first), a + for a
  free place. Any slot toggles `Main.Frames.Party` (one shared signal, since PopupController
  takes one toggle per frame). The old Party tile is in `ServerStorage._OldUI_PartyIcon_2026-11-17`.
- `HUD.TopCenter.Encounter`: AreaName, Status (has a UIScale), and BossBar with BossName and
  Bar{Fill, HealthText}.
- `Main.Frames.Party`: Header.Main{Title, Count, X}, Members.List.MemberTemplate,
  Members.List.OpenSlotTemplate (a TextLabel tagged `HoverButton`, with a `Hovered` overlay and a
  see-through `Invite` button over it), Players.List.PlayerTemplate, Players.Empty,
  Players.InviteFriendsFrame.InviteFriends ("Invite your friends"), LeaveFrame.Leave,
  DisbandFrame.Disband. Rows are rebuilt only when the party changes or an outgoing invite runs
  out (rebuilding on a timer reset the rows' hover).
- `Main.Frames.PartyInvite`: cloned from AcceptGift, with `NoBlur` and `KeepHUD` set.
- `HUD.WorldBoss` (a Folder): BossBar (at the very top), Objective under it, Leave (raised),
  Result. Its Invite (raised
  Join) and the `WorldBossTimer` label are in `HUD.TopCenter`.
- `Main.Frames.WeaponShop`: Header.Main{Icon, Title, X}, List (a ScrollingFrame with a
  UIListLayout and UIPadding) holding the hidden `WeaponCard` template: Content{WeaponName,
  Preview, Icon, PowerPill.Power, Buy, EquippedLabel, Stroke, EquippedStroke}. ObjectValues
  CloseButton and ToggleButton.
- `Main.Frames.NewItemPopup` (copied from Throw Food): Header.Main{Title, X}, Body{Subtitle,
  ItemName, Price, StatPill.Stat, IconCard{Icon, Preview}, Buy, Timer.Fill}.
  `StarterGui.WeaponReveal` (its own ScreenGui): `Banner`, a hidden CanvasGroup at the top with a
  UIScale, Title and WeaponName; `Continue`, a hidden TextLabel at the bottom, with a UIScale;
  `Flash`, a copy of `Main.ClearFlash`.
- Daily and playtime reward cards each hold a hidden `ClaimedOverlay` (a dark Frame with
  `Checkmark` and `Caption` "Claimed"), shown in place of `Claim` once claimed
  (`UI/RewardClaimedOverlay`).
- `Main.ClearFlash`: a full-screen white Frame, hidden. `Main.ClearedBanner`: a CanvasGroup,
  hidden, with a UIScale and Title and Subtitle TextLabels (texts come from `JUICE.CLEAR`).
- `Main.HurtCorners`: four red corner ImageLabels, hidden, cloned from the user's
  `Main_Backup.DangerCorners`.
- `Main.StunBar` and `Main.GrabEscape` (a clone of it, a little higher, with a Hint TextLabel
  under a green bar): hidden CanvasGroups with a UIScale, Title and Bar{Fill, TimeText}.
- `Main.CageSkip`: hidden TextLabel at the bottom with a UIScale, cloned from
  the weapon reveal's `Continue`. `HUD.AutoShoot`: a raised two-look TextButton (a clone of the Settings
  toggle) with a UIAspectRatioConstraint, at the bottom right.
- `Main.Frames.Settings.Content`: a vertical ScrollingFrame (AutomaticCanvasSize Y), rows SFX
  (slider), HiderPlayerPets, HideOthersPets and CageCutscene (each `ToggleFrame.Toggle`), each
  held to its shape by a `RowAspect` UIAspectRatioConstraint (so the canvas can grow), 10 px apart.
  A new row needs one too.

### Text sizes (mobile flicker): `TextRenderConfig`, `TextSizeSnapper`, `BillboardTextScaler`

Phones flicker text when the font atlas (every letter at every pixel size in use, in one texture)
overflows, so text sizes and fonts are kept few:
- **Two fonts only:** FredokaOne and DenkOne, both Regular (Satchel's hotbar keeps Roblox's BuilderSans,
  which Roblox's own UI already draws). Every label in Studio was set to one of
  them on 2026-11-23 (DenkOne stays DenkOne, everything else became FredokaOne); new UI uses them too.
- **Screen UI (`TextSizeSnapper`):** every ScreenGui label with TextScaled gets a fixed TextSize, the
  biggest of `SNAP.SIZES` that fits (each word must fit a line), measured without UIScale and again
  when its text, font, wrapping or size changes. Managed labels carry the `TextSnap` attribute;
  `KeepTextScaled` opts one out. A label's TextScaled reads false once it's been measured.
  Roblox draws a fixed TextSize bigger for players who raised their Text Size setting (TextScaled
  is never enlarged), so each size is measured as drawn (`TextService:GetTextSizeOffsetAsync`)
  and everything is refitted when `GuiService.PreferredTextSize` changes. Studio is always at the
  default size, so check snapped UI on a phone with a larger Text Size. A label nothing on the list
  fits as drawn (a small box at a large Text Size: "Larger" adds 10) goes back to TextScaled.
- **World text (`BillboardTextScaler`):** every BillboardGui sized in studs that holds text is
  redrawn in pixels, in steps of `BILLBOARD.STEP_RATIO` (capped at `MAX_PIXELS_PER_STUD`), so it
  still grows as you approach but has few sizes. Its size comes from an invisible twin in studs
  (`PlayerGui.BillboardTextTwins`; a respawn empties PlayerGui of it, so the folder and any
  destroyed twin are made again, and a billboard that errors is dropped with one warning instead
  of erroring every frame) that Roblox sizes as it would the original, so it matches on
  every device (working it out from the camera came out several times too big on a phone). A Size
  its owner sets in studs is taken as the new size. `KeepStudSize` on the BillboardGui opts it out.
  Its letters are held under `MAX_TEXT_PIXELS` (40): the tallest line is measured after each
  resize, and up close the sign stops growing there.
- **SurfaceGui text** is drawn at the canvas's pixels, whatever the distance, so text SurfaceGuis keep
  `PixelsPerStud` low (2026-11-23: stage signs 8 with `MaxDistance` 300, Boss Shop 20, leaderboards
  20/15, upgrade sign 25, locked walls 4), which keeps their letters around 40-50 px. A new one
  should too, rather than a high PixelsPerStud with TextScaled (that drew stage signs at 100 px).
- Animal labels (`StatsGui`) and the "+$X" popups (`GeneratedMoneyGui`) draw within 70 studs.

**How the flicker was fixed (2026-11-23), and what to check if it comes back:**
- The cause was the font atlas overflowing on phones. It filled by area: a letter's room grows with
  its pixel size squared, so a few huge letters cost more than hundreds of small ones. The biggest
  share (about 85%) was SurfaceGui signs (stage signs at 100 px, each with its own words, drawn at
  any distance), then studs-sized billboards whose letters reached 65-100 px up close. The screen UI
  was only a few percent. Fixing the sizes of everything cut the estimate below by 71% and the
  flicker stopped on the test phone (an iPhone, Text Size "Larger").
- Scripts can't read the atlas (`TextService:GetFontMemoryData` needs RobloxScript), so measure it
  from a Client execute in a playtest: for every visible text object (ScreenGui, BillboardGui and
  SurfaceGui), its unique characters per (font, drawn pixel size, has a UIStroke) set; area = chars
  x size squared (x2 with a stroke); sum it and rank the sets. A TextScaled label's drawn size is its
  `TextBounds.Y` per line. Before: 39 sets, 3.4M in the hub; after: 0.97M. Any new text drawing at
  60+ px shows straight away.
- Studio can't reproduce phone text: it's at the default Text Size and a DPI of 1. Fixed TextSize
  text is enlarged by the player's Text Size setting ("Larger" adds 10 px at any size), TextScaled
  never is. `Camera.ViewportSize` and a full-screen ScreenGui agreed on the test phone (750x390 vs
  844x390, the width less the safe area), but projecting billboard sizes from the camera still came
  out several times too big there, hence the twins. To see a phone's numbers, a temporary client
  module (`src/client/UI/TextDiagnostics.luau`, a `[TextDiag]` line in the console 15 s after
  joining, read on the phone with /console in chat) printed its Text Size offset, screen sizes and
  sample labels; its VERSION also showed when a phone was still on an old server after publishing.
  Delete that module once it's no longer needed.
- Tried and set aside on the user's call: removing UIScale pops on text and the per-animal "+$X"
  popups. Plenty of games keep both without flicker; the sizes above were the real problem.

### Performance and memory (2026-11-23)

A test iPhone showed 952 MB of client memory. What was done, and the rules that keep it down:
- **Nothing unused is sent to players.** Deleted at the user's word (each had its in-game copy):
  `StarterGui.Main_Backup` (2,768 instances copied into every PlayerGui),
  `Assets.AnimationsToReupload` (3,408), `Workspace.Bosses`, `Workspace.BossAttackAssets`,
  `Workspace.Enemies` (source rigs, 13 Humanoids between them) and a stray `Workspace.Rig` running
  its Animate script.
- **Streaming:** `Workspace.StreamingTargetRadius` 1024 (was 3000, which kept nearly all 36 stages
  on every phone). Send clients data instead of having them read far parts (see Working rules).
- **Map:** the walls' 70%-transparent stud Textures had one on all six faces; the 828 Bottom ones
  (never seen) were removed. `Workspace.Map` parts have CanTouch off (nothing uses Touched; queries
  go by CanQuery), and loose decoration parts were anchored. SunRays is off (its intensity was 0.01).
- **Per-frame costs:** `Lighting.PopupBlur` is only Enabled while its Size is above 0
  (PopupController), since an enabled blur at 0 still costs a full-screen pass; weapon pads past
  `WeaponShopConfig.PADS.DRAW_DISTANCE` (200) stop spinning.
- **Shadows are off** (`Lighting.GlobalShadows` false, 2026-11-24, the user's call for low-end
  devices); no Light casts shadows either. `Assets.Bosses.Kraken`, an unused copy of the Kraken animal
  that the loading screen preloaded, was deleted; `Assets.Bosses` holds only the cutscene's ZombieKing.
- **What isn't worth it (measured 2026-11-24):** models sitting in ReplicatedStorage cost almost
  nothing until shown (dropping the client's `Assets.Animals`, 5,120 instances, freed about 1 MB), so
  moving them to ServerStorage would only speed up joining. Preloaded late-biome enemies, boss
  attack parts and the long sounds were each 2 MB or less. Destroying 3,250 hidden UI instances
  (StageWarp's rows, the admin panel, the weapon and boss shops' cards, the battle list) changed no
  memory figure measurably. Pictures are what cost: most animal pictures and 18 UI icons are
  1024x1024 shown at 26-88 px (about 5 MB each on screen); re-uploading them at 256 is the open lever.
- **Measuring:** in Studio Play Solo, `Stats:GetMemoryUsageMbForTag` mixes server, client and
  Studio, so compare before/after counts (client instances, parts, textures) rather than its MB;
  the real numbers come from a phone's Developer Console (/console in chat, Memory tab).

## Settings (`SettingsConfig`, `SettingsService`, `SettingsClient`, `SettingsController`)

Every setting is saved in the profile's `Settings` table, only once the player changes it (the
rest are `SettingsConfig.Items` defaults). The server sends them on join (`Settings.Sync`) and
saves one per `Settings.Set`, checked by `SettingsConfig.IsValid` and a rate limit. The client
holds them in `SettingsClient` (Get, Set, Changed, IsChosen), which sends a change
`SEND_DELAY` after the last one (a slider drag is one save). Keys: `SFXVolume`, `HideOwnPets`,
`HideOthersPets`, `CageCutscene`, `AutoShoot` (Default true: on until a keyboard and mouse player turns it off).
Add one by adding its Items entry and a row in Studio, and listening to `SettingsClient.Changed`.

## Developer products (Open Cloud)

Every product in `MonetizationConfig` is a developer product of this game (universe 10768753677),
created through `open_cloud_invoke` on 2026-11-19 with a thumbnail from
`RobloxDev/Art/KillZombies/export/products` (drawn by a Pillow script). To add one:
`POST /developer-products/v2/universes/10768753677/developer-products`, scope
`developer-product:write`, body `{ name, description, isForSale, price }`, with the PNG attached
as the `imageFile` form field (the endpoint only takes multipart, and the tool only sends
multipart when a file is attached). Files uploaded through Open Cloud (`open_cloud_invoke`) must sit
under `C:/Users/GhaithMain/RobloxDev/Art/KillZombies/export`, the only directory the Studio MCP
may upload from (product thumbnails go in its `products` folder). Names must be unique. A create that returns 500 can still
reserve its name without the product ever showing up in the list ("Server Boost x4" did; tier 2 is
"Server Boost 4x" because of it), so check the list before retrying. Prices are first picks,
set on the Creator Dashboard. Ownership of one-time unlocks is saved by item name, not product
id, so swapping an id never takes anything away from players.

## How to add things

- **Area (a biome):** build its three stages in the map after the last one, each with a box part
  in `Workspace.Functional.Areas` named `<Biome>_<n>` (bottom at ground level, `CanCollide`,
  `CanQuery` and `CanTouch` off, transparent, its front (+Z) side at the entrance) and an
  `AreaEndAt` marker of the same name at its far edge; add a `Biomes` entry with its three
  stages, a banner in `Main.Notifications.AreasIndicator` named by the biome, and its animals'
  `Area`. A stage with no box gets a warning at start.
- **A zombie's special attack:** give its `areaZombie(...)` entry `Attacks = { Name =
  Specials.X() }` (add a factory to `Specials` for a new one) and, for something left where it
  dies, `Death = DeathBursts.Y`. Its stage II extra goes in `STAGE_TWO_EXTRAS`.
- **Enemy or boss:** add a model to `Assets.Enemies` (anchored `PrimaryPart`, the body welded or
  jointed to it, `CanCollide` off; a rig gets an `AnimationController` with an `Animator`, not a
  Humanoid) and an `EnemiesConfig.Items` entry with its `IdleAnimation`/`WalkAnimation` and
  `Attacks`. A melee attack's `Range` must reach past its `StopDistance`. Bosses usually set
  `Radius`, a low `KnockbackTaken` and attack `Knockback`.
- **Enemy attack kind:** add a module under `Combat/EnemyAttacks` with `Plan` and `Hits` (server),
  `Draw` (client) and optionally `Step`, `Stop` and `Validate`, and its look values under
  `EnemyAttacksConfig.Kinds`. Reuse `Common/` helpers rather than copying them.
- **Weapon:** add a model to `Assets.Weapons` and a `WeaponsConfig.Items` entry with its `Price`,
  add it to `WeaponsConfig.Order` (its place on the ladder), and add an anchor part named by its id
  in `Workspace.Functional.WeaponPads` on a free pad (pads 8-18 of `Workspace.Weapons.Upgrades`). Models are built along the `Handle`'s +Y with their top toward +Z (that's
  forward and up in the hand). A gun needs a `Muzzle` attachment at the barrel tip; a spinning gun
  needs a `Barrels` part held by a Weld named `BarrelsWeld`.
- **Fire mode:** add a module under `Combat/FireModes` with `Fire(shot)` (find what was touched,
  call `shot.Report(contacts)`), `Reach(config, step)` and the `AnnouncesShots` / `AimsAtClick`
  flags. Set `AnnouncesShots` when hits arrive after the attack (and give it a `FlightTime`), or
  when teammates should see each attack (and give it a `Replay`). List its required fields in
  `WeaponsConfig`'s `REQUIRED_BY_FIRE_MODE`.
- **Juice:** add a component in `Juice/Components` and list it in the weapon's `Juice` table.

## Gun animations (`tools/GunPoses.luau`)

The guns' hold and shoot animations are generated, not hand-animated. `tools/` isn't synced by
Rojo; the script runs in Edit mode (the command bar, or an MCP `execute_luau` in the Edit
DataModel) and rebuilds `ServerStorage.GunAnimations`. Its header documents the details.

- **Poses say where the gun is,** not how the joints bend. Each spec gives the Handle's
  position and tilt in UpperTorso space (+X right, +Y up, -Z forward), and the point on the gun
  the left hand holds. A two-bone IK solver turns that into shoulder, elbow and wrist rotations
  from the R15 joint offsets in its `RIG` table, measured on one avatar in a play session.
- **Only the arms are keyed:** the HumanoidRootPart, LowerTorso and UpperTorso poses have Weight
  0. A hold is one keyframe; a shoot animation goes hold, kick, back to hold. A keyframe's easing
  shapes the move to the next one (CubicV2 Out for a snap that settles).
- **To change a pose or fit a new gun model:** edit its spec, rerun the script, and check the
  printed "worst hand miss" (studs a hand falls short, usually from an out-of-reach target).
  Preview it in play without publishing (see Testing), then publish the changed
  KeyframeSequences (right-click > Save to Roblox) and update their ids in `AnimationsConfig`.
- **Limitation:** the placeholder guns are long next to the arms, so the left hand can't reach
  their front and holds the gun just ahead of the right hand. Real models can do better.

## Enemy animations built in code (`tools/PoseAnimations.luau`)

The Swampjaw's 7 animations (Idle, Walk, LungeWindup, LungeCharge, LungeSnap, MudThrow, Quake),
the Pharaoh Mummy's 6 (Idle, Walk, LashThrow, LashReel, EruptionSlam, RainSummon) and the
Thornstalker's 8 (Idle, Walk, Stomp, RampageWindup, RampageCharge, RampageTurn, RampageStop,
LogThrow), the Undead Yeti's 5 (Idle, Walk, BoulderThrow, FrostStomp, CrystalSlam), the
Molten Colossus's 7 (Idle, Walk, QuakeSlam, LanesSlam, CoreBlast, FissureStrike, VolcanoSummon),
the Sunken Captain's 8 (Idle, Walk, AnchorThrow, AnchorReel, ShipsSummon, WaveSummon,
WhirlpoolSlam, Enrage) and the Fossil Warden's 7 (Idle, Walk, Roar, PillarStrike, RuinSummon,
SpokesStomp, TempleSummon) are KeyframeSequences built in Edit mode from pose data: per Motor6D, degrees about the model's
axes (X swings a hanging limb forward and tips an upright part back; the jaw opens on +X),
plus `Pos` for a hips crouch. `tools/PoseAnimations.luau` is the builder; each boss's file
(`SwampjawAnimations.luau`, `PharaohAnimations.luau`, `ThornstalkerAnimations.luau`,
`YetiAnimations.luau`, `ColossusAnimations.luau`, `CaptainAnimations.luau`,
`WardenAnimations.luau`) is only its poses. The command bar can't require a file, so run a boss's file with the builder pasted in
front of it, as one chunk. From the MCP, a quick way is to copy both files joined into a
temporary ModuleScript under `src/shared/Combat` (Rojo syncs it; nothing requires it), run
`loadstring(that.Source)()` in the Edit DataModel, then delete the file.
Rerun it after changing a pose; it rebuilds `ServerStorage.KeyframeSequences.<Boss>` (save the
place).

- **Published:** all of them are Animation assets owned by the game's group (423275116; an
  animation only plays in a game its owner owns), and `AnimationsConfig` holds their ids.
- **Publishing from here:** the Studio MCP can't save files and can't reach localhost, so a
  sequence is serialized (`SerializationService`) inside a `task.spawn` (it times out
  otherwise), returned as base64 with its length and a checksum from one `execute_luau`, pulled
  out of the session transcript by a small Python script, decoded to `.rbxm` in
  `RobloxDev/Art/KillZombies/export/animations`, and uploaded with `open_cloud_invoke`
  (`POST /assets/v1/assets`, `assetType` Animation, `creator.groupId`, `model/x-rbxm`).
  A rebuilt animation needs a new upload and id.
- **Unpublished preview:** an AnimationsConfig value `"kfs:Swampjaw/<Name>"` makes
  `EnemyAnimations` register that KeyframeSequence from `Shared.Assets.KeyframeSequences`
  (`KeyframeSequenceProvider`), so it plays in Studio playtests (set the tool's `ROOT` to
  `Shared.Assets` to build there). A live game warns once and plays nothing for it.
- **Attack animations:** an attack kind plays its animations through
  `Common/AttackAnimations` when its fields are set (Charge: `WindupAnimation`,
  `ChargeAnimation` looped, `TurnAnimation` between dashes, `SnapAnimation`; MudBomb:
  `ThrowAnimation`; Quake and Eruption: `SlamAnimation`; Lash: `ThrowAnimation`, then
  `ReelAnimation` on a catch; DropRain and Volcano: `SummonAnimation`; Spokes:
  `StompAnimation`; RollingLog: `LiftAnimation`; Blast: `BlastAnimation`)
  and then skips its code pose, but only when the animation actually loaded
  (`AttackAnimations.Available`): unset, or `"kfs:"` in a live game, and the code pose (Lean,
  Arms, Jaw) acts it out. A one-shot is started at the attack's own time and kept in step with
  it (`EnemyAttacksConfig.AttackAnimations.SYNC_TOLERANCE`), so it lines up with the effects
  on a laggy client and after hit-stop.
  Their timings match the attacks' config (lunge crouch fills `Windup`, mud leaves the hands at
  `LaunchTime`, quake fists land at `Windup`), so change both together.
- `EnemyAnimations` preloads every attack field ending in `Animation`.

## Growth features (home recommendation signals, 2026-11-22)

Built from GDD.md's "Growth plan". Products and badges are at 0 until created (free in Studio,
hidden live); the Starter Pack product exists (3735118666, 49 Robux, created 2026-11-23,
thumbnail `Art/KillZombies/export/products/StarterPack.png`), as does the Daily Deal
(3735125598, 49 Robux, `DailyDeal.png`).

- **Biome checkpoints (`BattleService`, `BattleController`, `BattleConfig`, `Combat/StageEntry`):**
  a biome is open for a player once they've ever reached its first stage (their best area's biome
  or before it, `AreasConfig.IsCheckpointOpen`). `HUD.BattleBar` (Studio, bottom middle, shown only
  while the player is home: the `AtHome` Player attribute AreaRunService keeps) holds `Battle`, a
  wide red button that starts a run at the player's best biome in one press, and `BattleBiomes`, a
  gear opening `Main.Frames.Battle` (a list above the gear, `NoBlur`/`KeepHUD`/`OpenStyle` Grow, built from the
  stage warp panel): a row per biome with its boss and GO, or "Beat <boss> to unlock" and LOCKED.
  Leaving the hub closes it. A start (`Battle.Start`) works only for the party leader with every
  member alive and home in the safe zone, every member having reached the biome; it streams each
  member's spot in, starts the run there (`AreaRunService.SetClearedQuietly` with replace) and
  lands them side by side inside its entrance, free to move at once (`BattleConfig.LAND_ANCHOR_TIME`
  0; the spots are streamed in first). `StageEntry` (`ArrivalOf`, `StagesBefore`,
  `AreasConfig.STAGE_ENTRY`) is shared with the stage warp and the admin Teleport.
  - **What a reset keeps (2026-11-24):** the Battle button's second line (`Battle.Main.Biome`)
    names the biome one press starts at. A new checkpoint (the `BestStage` Player attribute,
    the furthest stage ever opened, `AreasConfig.RUN.BEST_STAGE_ATTRIBUTE`, AreaUnlockService,
    moving into a later biome) lights the button's Notice and its line reads "NEW: <biome>!"
    until it's pressed (`BattleConfig.NEW_CHECKPOINT_SOUND`). The best-stage pill and the
    "CHECKPOINT SAVED!" moment were removed on 2026-11-25.
    The reset toast now says "Back home! Your checkpoint is saved".
- **Kill Cash (`KillCashConfig`, `server/Combat/KillCash`, `KillCashController`):** every kill by a
  hit pays every member standing in the fight the stage's amount (a boss 20x;
  `EncounterService.kill`). Amounts are computed per stage so a clear pays about a minute of a
  typical income there (`KillCashConfig` header), `Overrides` for the balance pass. World boss
  minions pay an ordinary kill on each receiver's best stage. Paid with
  `CurrencyService.AddQuietly` (no showcase card); `Combat.KillCash` sends gold coins to the player
  (`KillOrbs` with a `Style`) and a "+720" (`KillCashPopup`, `KillCashConfig.POPUP`; Studio
  `HUD.CashPopups.Template{UIScale, Icon, Amount}`) that pops over the kill, hangs (later kills
  add to it), then arcs into the Cash counter. The counter holds the Cash back
  (`CashDisplayController.Hold/Release`) and shows it as the popup lands, with a `Kick`: the amount
  jolts (Stats is a UIListLayout, so the icon can't move), the icon punches (its UIScale), sparks
  burst from its hidden `Spark` (`GuiBurst`), a sound and a buzz (`CurrencyConfig.CASH_KICK`). With
  the HUD hidden a popup lands at once; `COINS.MAX_HOLD` shows the Cash anyway if one never lands.
- **Daily rewards:** day 2 is a Huge animal from the best area (`Tease`). `HUD.DailyRewards.text`
  reads "Day N!" or the countdown (`TILE_TEXT`). `TomorrowRewardController`: when the Roblox menu
  opens while a `Tease` day is next, `Main.Frames.TomorrowBanner` (a line at the top, which the
  menu doesn't cover) and the `Main.Frames.TomorrowReward` popup show (`DailyRewardsConfig.TOMORROW`),
  never over the leave reward.
- **Experience Notifications (`NotificationsConfig`, `NotificationOptInController`,
  `DailyReminderService`):** Roblox's opt-in prompt right after the tutorial ends; on leaving, the
  daily-reward reminder is booked in a MemoryStore sorted map for when the next reward is ready,
  and any running server sends it through Open Cloud (an API key in the game's Secrets). Needs the
  setup in `NotificationsConfig`'s header (template id, secret, HTTP on, 100+ visits).
- **Party:** every slot on the party bar ("+" included) opens the Party panel; an "Open slot" row
  in it, or its "Invite your friends" button, opens Roblox's invite-friends prompt (`GameInvite`, also
  the friend boost's Invite), or
  toasts `PartyConfig.CANT_INVITE_TEXT`. Party luck: each extra member inside a fight multiplies its cages' rare
  odds (`PartyConfig.LUCK_PER_MEMBER`), shown on `HUD.PartyBar.Luck` and toasted with the drop.
- **Offers (`OffersConfig`, `StarterPackService`, `DailyDealService`, `OfferPopup`):** the starter
  pack (one-time product, offered for 48h from the tutorial's end: a popup, then `HUD.StarterPack`
  with a countdown; its popup is `Main.Frames.StarterPack`, the leave reward's shell:
  `Rewards.RowTemplate`, `Timer`, `BuyButton`) and the daily deal (one product, one animal a UTC
  day, one buy a day). The deal's pool is generated: every animal of `DAILY_DEAL.MIN_RARITY`
  (Cosmic) or rarer (`AnimalsConfig.RARITY_ORDER`/`RarityRank`) at `SIZE`, in name order. It's
  sold in the Shop's top section, `Shop.ScrollingFrame.DailyDealFrame` (Studio, cloned from the
  Server Boost section: `Background{AnimalImage, AnimalName, Rarity, Income, Timer, BuyButton}`)
  with a `ShopButtons.ListLayout.DailyDeal` side button (`DailyDealController`); the old HUD tile
  and popup are in `ServerStorage._OldUI_DailyDeal_2026-11-23`. The deal's day is saved before
  the prompt (`DailyDealPendingDay`), so a late receipt pays the deal the player saw.
- **Badges (`BadgesConfig`, `BadgesService`):** each biome's boss cleared, and a world boss defeated
  (`WorldBossService.Defeated`).

## Intro: loading screen and logo (`src/first`, `IntroGate`)

The one exception to "UI lives in StarterGui" and "tunables go in `Shared.Configs`": it has to show
before anything else has replicated, so everything is in ReplicatedFirst. The script is
`ReplicatedFirst.Intro` (Rojo, `src/first`); the UI is `ReplicatedFirst.IntroScreen` (Studio).
The loading screen's `Loading.RescueArtwork.RescueScene` (a ViewportFrame of Green Fields) gets
its camera from code (`IntroConfig.Loading.RescueCamera`): Roblox never sends Camera objects from
the server to clients, so one placed in Studio is missing on the client (a wait for it hung the
loading screen).

- **Config (`src/first/IntroConfig.luau`):** the studio logo is `Logo.Image`. Also the texts, tips,
  timings, sounds, the stages and `ShowInStudio`.
- **Flow:** loading screen until every stage is done, then it fades straight into the game
  (2026-11-22: no logo screen and no Press to Start, `Presents.Enabled` off, since every second
  before playing costs players). With `Presents.Enabled` on, the logo, "Presents" and Press to
  Start come back.
- **Skip** appears after `Skip.Delay` (0: from the first frame). Map and assets keep loading behind it, but the game waits
  for the `Essential` stages (game, data, controllers, UI), showing "Getting ready...".
- **Stages (`LoadTracker`):** run at once, each adding its `Weight` to the bar. One that hits its
  `Timeout` counts as done, so nothing can hold a player at the door forever.
- **Images stage (2026-11-24):** once Main and HUD are in PlayerGui, every image in them is
  downloaded first, as an essential stage (`Timeout` 15), so no panel opens with a blank X or icon
  (the X was blank on its first open each session). The Assets stage waits for it, skips what it
  fetched, and also preloads `Assets.Effects`, `BillBoards` and `BossAttacks` so the first hits'
  and boss attacks' effects aren't late.
- **Bootstrap:** `src/client/init.client.luau` reports through the LocalPlayer attributes in
  `IntroConfig.Attributes`. Init yields every `YIELD_EVERY` so the screen keeps animating.
- **During the intro:** movement is locked (WalkSpeed and jump at 0, like the cutscenes) and the core UI in `HiddenCoreGui` is hidden. Backpack
  isn't in that list because Satchel owns it. If the intro errors, `finish()` hands the game back.
- **`IntroGate` (`IsActive`, `WhenFinished`):** anything that would pop up or attack on join must
  check it. Used by the daily, playtime and leave rewards and `WeaponController`.

## Cutscene: The First Rescue (`src/client/Cutscene`, `CutsceneConfig`)

Plays once the intro hands over. It plays on a tutorial session only: `TutorialCompleted` false in the profile, so a
new player (profiles from before it existed saved true), and only until it has been seen (`CutsceneSeen`). Finishing
or skipping it fires `Tutorial.CutsceneFinished`, which sets `CutsceneSeen` and logs the onboarding funnel; the guided
first run follows (`CutsceneConfig.FinishesTutorial` is off). Leaving part way plays it again next time. About 73s. It's set in
`Workspace.Map.CutsceneStage.CherryBlossom`, a full-size copy of Cherry Blossom 1200 studs to the
side of the map, made before the areas shrank (the shots use its whole width); it stars the `Sakura Red Panda`, and the story is cosmetic:
nothing it shows is granted, and the losing phase explains why the player starts from zero. The
last scene is in Green Fields (`Stage.CrashOrigin`), where a tutorial would pick up.

- **`CutsceneDirector`:** takes the camera, HUD, core UI, backpack and movement; plays shots, fades,
  sounds and Skip; gives it all back in `Close`. Scenes run in order and yield, and Skip cancels
  their thread, so anything a scene makes goes in `director.Trove` or through `director:Spawn`.
- **Shots** are data in `CutsceneConfig.Scenes`: `Duration`, `From`/`To` (`Eye`, `Look`, `Fov`, in
  studs from `Stage.Origin`), optional `Easing`, `Direction` and `Orbit`. `ReviewSpeed` stretches
  them in Studio, to study a shot (screenshots time out while a scene moves quickly).
- **`FirstRescueScenes`** is the script, one function per scene. Each places everyone it needs
  when it starts, so `StartAt` (Studio only) can begin at any scene. Timings go through
  `director:T`/`Wait`, so action stays in step with the shots at any `ReviewSpeed`.
- **`FirstRescueSet`** builds the cast as local copies. Wandering zombies each keep to a box in
  `Cast.Wanderers.Zones`, so none crosses in front of the camera. The two middle front bars of the
  cage are hidden for the close-up (`SetCloseUpBars`).
- **The hero (`CutsceneActors`)** is a copy of the player's own character. `Hero.Poses` set joint
  angles and are reapplied every frame, so arms hold while the walk animation plays. A rig's
  joints can be `AnimationConstraint`s (driven by `Transform`) or `Motor6D`s (`C0`); both work.
  Props and the carried panda must be parented inside the hero's Model: `PivotTo` only moves what's
  in the Model, and a part welded from outside drags the hand away with it.
- **The giant (`FirstRescueGiant`)** is `Bosses.ZombieKing` scaled up. It has no joints, so it
  anchors every part and places them itself; its leg swings from the hip to kick. Its shadow is one
  flat block per body part (`ShadowPieces`), so it has the giant's shape.
- **Screen:** `StarterGui.Cutscene` (TopBar, BottomBar, Fader, Dust, SkipFrame), DisplayOrder 500.
- **Sounds** all live in `SoundService.SFX` (Studio), so the intro preloads them. `CutsceneConfig.Sounds`
  names each by its `Sfx` path; the director clones it into SoundService on first use.
- **`IntroGate.IsActive`** covers the intro and the cutscene. The attribute goes up in
  `FirstRescueController.Start`, before the intro can end, so there's no gap between them.

## Guided first run (`TutorialConfig`, `TutorialService`, `src/client/Tutorial`)

After the opening cutscene a new player (`TutorialCompleted` false) is walked through
`TutorialConfig.Steps`: clear Green Fields I, open a cage, place the animal at home, buy the Katana,
beat the Undead Scarecrow. The last step sets `TutorialCompleted` (confetti and a toast); the offer,
new-item popup and reward auto-open gates read it, so they come in after the boss.
`TutorialService.Completed` fires then (the starter pack's offer starts, the client asks for
notifications).

- **The first minute:** a step's `SpawnAt` places every character the player spawns, while it's
  the current step (through `BaseSpawnService`, which otherwise spawns them in their base), to that part under `Workspace.Functional` (the first step's `TutorialSpawn`, Studio:
  an invisible part 14 studs outside Green Fields I's entrance, facing in; `TutorialConfig.SPAWN`),
  through `CharacterMover`, behind the loading screen. `PointAt = "Center"` points the arrow and
  beam at the stage's middle instead of its entrance. `GuaranteedCrits` (the first step's,
  `CritConfig.FIRST_FIGHT_CRITS`, 5) makes the player's next hits crit as the step starts
  (`CritService.Guarantee`, the `CritGuaranteed` Player attribute; the server spends one per
  target decided, skipping the roll and the budget; `Crit.ForLocal` counts the ones it showed but
  the server hasn't spent yet).

- **Kinds:** every step has a `Kind` (`Stage`, `Cage`, `Place`, `Buy`): a server module in
  `server/Tutorial/Kinds` (`Connect`: the event that finishes it; `IsDone`: already satisfied;
  `Activate`: runs as it starts) and a client one in `client/Tutorial/Kinds` (`Guide`: the banner's
  hint and what to point at). Each folder's `Kind.luau` documents the interface. A new step of an
  existing kind is one config entry.
- **Server owns progress:** saved per step in the profile's `TutorialSteps`, so a rejoin carries on.
  Only server events finish steps (`EncounterService.Cleared`, `CageService.Opened`,
  `AnimalsService.Placed`, `WeaponService.Bought`). Run changes (`AreaRunService.Cleared`/`Merged`) and
  `InventoryService.AnimalRemoved` recheck `IsDone`, so a teammate's clear or a sold animal can't
  stall it. `Tutorial.GetProgress` (once a session) and `Tutorial.Progress` carry it to the client.
- **Help along the way:** the first cage drop is lucky (`Luck`: no Commons, all Big, read by
  CageService through `TutorialService.CageLuck`); the Buy step tops Cash up to the Katana's price
  once (`Granted:BuyWeapon`); arriving at the base takes the animal out of the backpack, once per
  arrival.
- **Client:** `TutorialController` refreshes every `POINTER.REFRESH_INTERVAL` and steps aside while
  `ScriptedCamera` is held, the intro runs or the character is dead. `TutorialPointer` draws the
  ObjectiveIndicator arrow (with its box only round a real thing: a cage, a pad; never a bare
  point like a stage's middle) and a trail of chevrons from the root to the target, sliding
  toward it (`POINTER.TRAIL`; each a copy of `Shared.Assets.Tutorial.GuideChevron`, a Studio
  BillboardGui of four frames, turned every frame to point along the line on screen), and
  spotlights buttons (UIHighlight). `Shared.Assets.Tutorial.TutorialBeam`, the beam it drew
  before 2026-12-05, is still used by `RescuePointerController`.
  `TutorialBanner` is `StarterGui.Tutorial.Banner` (its own ScreenGui at DisplayOrder 170, above the
  spotlight; a clone of `Main.RecommendedWeapon`), hidden while a `Main.Frames` popup or (outside a
  fight) anything in `BANNER.YIELD_TO` shows. In a fight it slides to the right side and shrinks
  (`BANNER.FIGHT_LAYOUT`), and back as the fight ends. Its `StepBadge.Counter` reads "STEP 2/5"
  (`BANNER.STEP_TEXT`) and `StepIcon` shows the step's Kind (`BANNER.KIND_ICONS`), or a kind's own
  `Icon` (Buy: the weapon's shop artwork, `WeaponShopController.ArtworkOf`).
- **Cut-down HUD (`TutorialHUD`, `TutorialConfig.HUD.HIDE`):** until the last step, every listed
  piece is held hidden, leaving the cash, the Weapons icon, the special attack and the fight's bar;
  a step's `ShowHUD` brings pieces back (the boss step's Battle button). It holds them through
  `UI/HUDGate`, a keyed per-element hide that remembers what the element's owner wants: any
  script that shows or hides a piece that can be held uses `HUDGate.SetVisible`/`IsVisible`
  (a direct hide can't be seen while it's held). List the piece, not a parent some script
  shows and hides (`BattleBar`'s buttons, not `BattleBar`).
- **The boss step** (`LeadTo = "Goal"`, `HomeButton`, `HomeHints`): at home in the hub the Battle
  button is spotlit; anywhere else the arrow and beam point at Green Fields III's middle, through
  the fights before it too.
- **Analytics:** the Onboarding funnel (Creator Hub > Analytics > Funnels) logs reaching the
  tutorial, the cutscene's end and every step (`FunnelAnalytics`), so drop-off shows per step.
  Every step is also logged to `Onboarding_<Device>` (Phone, Tablet, Desktop, Console, VR;
  `AnalyticsConfig`), recurring funnels keyed by UserId, so a drop can be split by device. The
  client reports its device once (`DeviceReportController`, `Analytics.Device`, kept in the
  `Device` Player attribute); steps logged before it arrives wait for it, and go to
  `Onboarding_Unknown` after `REPORT_TIMEOUT` or on leaving.
- Gamepad players place a held animal with R2 (`PlotConfig.GAMEPAD_PLACE_*`), on the ground in
  front of them.

## Hooks waiting for future features

- **More waves and spawning:** count could scale per wave by members inside when the wave spawns.
- **Still out of scope:** ammo and reloading, boss health scaling.
- **World boss rewards:** the rescued animals and Boss Tokens (see "Results and Boss Tokens");
  the Boss Shop's items and prices are first picks.

## Known issues and gotchas

- **Animal sizes:** every animal's `NormalScale` is set so three Huge cages fit an area (see
  "Three Huge cages fit any area" under Cages), measured on 2026-11-19; most big animals are
  now 0.2-0.6, so a Normal animal is at most about 8 studs across.
- **Walk speed** is `StarterPlayer.CharacterWalkSpeed` (25). Area zombies walk faster (28,
  small ones 30) and bosses a little slower (22), so bosses' attacks
  can be run from; the constants are at the top of `EnemiesConfig`, with `WalkAnimationSpeed`
  speeding the Zombie's walk cycle up to match. `EnemyBrain` never steps an enemy past its stop
  point, and pushes crowded enemies apart at a fixed `EncounterConfig.SEPARATION_RATE` (it once
  grew with walk speed, which made fast groups shake).
- **Leftovers:** the egg/bat backups in `ServerStorage` are the user's and untouched. Anything that
  isn't used in play goes in ServerStorage or is deleted, never in StarterGui, ReplicatedStorage or
  Workspace, where every player downloads it (see Performance).
- **`MoveTo` gets cancelled:** while a weapon faces a target, `WeaponController` sets the root
  CFrame every frame, which cancels `Humanoid:MoveTo`. Keyboard and gamepad input are fine;
  click-to-move would break.
- **Balance is placeholder:** the boss takes about a minute solo. The world boss comes every
  `MIN/MAX_INTERVAL` (5-10 minutes).
- **Bosses built so far:** Undead Scarecrow (Green Fields, GDD boss 1; Straw Spin up close,
  Pitchfork Fence further out, Straw Burst at any range), Swampjaw (Wet Lands; Swamp Quake up
  close, Gator Lunge mid range, Mud Bomb far out), Pharaoh Mummy (Sand Lands, GDD boss 3;
  Sand Eruption up close, Bandage Lash mid range, Sarcophagus Rain at any range),
  Thornstalker (Wild Woods, GDD boss 4; Bramble Spokes up close, Antler Rampage mid range,
  Rolling Log far out) and Undead Yeti (Frozen Lands, GDD boss 5; Frost Stomp up close, a Quake
  in ice; Crystal Lanes mid range, Spokes as a three-lane fan; Ice Boulder far out, a
  RollingLog). `Assets.Enemies.UndeadYeti` was converted from `Workspace.Bosses.UndeadYeti`
  like the Thornstalker (same joint names, so `EnemyAttacksConfig.ArmRigs.UpperArms`; its Quake
  overrides the kind's Swampjaw `ArmRig` with it). Its `IceBoulder`, `IceShard` and
  `LandedIceObstacle` came from `Workspace.BossAttackAssets.UndeadYeti_Attacks`; the crystal
  lane segment, the lane-end cluster and two ice chunks are built by
  `RobloxDev/Art/KillZombies/kz_yeti_ice.py` (headless; `export/<Name>.fbx`, `YetiIce.blend`),
  on palette v3 (v2 plus four ice colours; texture `rbxassetid://74265773778793`, from a Decal
  upload: an Open Cloud "Image" asset draws untextured), uploaded as Models owned by the group.
  Palette meshes' `Color` is set near their main colour, which shows until the texture loads.
  Molten Colossus (Lava Lands, GDD boss 6): Magma Quake up close (a Quake in lava), Explosive
  Lanes mid range (Spokes fan, Explode), Core Blast far out (Blast), Magma Fissure at any range
  (Spokes Targets with BurnTime), and below half health its Volcano phase. 
  `Assets.Enemies.MoltenColossus` was converted from `Workspace.Bosses.MoltenColossus` like the
  Thornstalker; its chest `Core` (a Neon part on a Motor6D) is what Core Blast charges. Its
  `LavaFissureSegment` (now unused: the Magma Fissure draws its crack in code), `LavaSpikeCluster` and `EruptionRock` came from
  `Workspace.BossAttackAssets.MoltenColossus_Attacks` (the fissure segment got a `Flames`
  emitter, off on the template). The volcano, its lava, the lava blob and the splash are built by
  `RobloxDev/Art/KillZombies/kz_colossus_volcano.py` (`ColossusVolcano.blend`): in
  `BossAttacks.MoltenColossus`, `Volcano` is the palette-textured body with `Lava` (Neon) on a
  classic `Weld` (a WeldConstraint doesn't follow when the anchored body's CFrame is set), a
  `Crater` Attachment with smoke and fire, and a light; `LavaBlob` (Neon, smoke trail) and
  `LavaSplash` (Neon). `Assets.Enemies.Thornstalker` was converted from the user's Humanoid
  rig in `Workspace.Bosses` (same joint names as the Pharaoh, so its arms use the same
  `ArmRig`); its parts came from `Workspace.BossAttackAssets.Thornstalker_Attacks`. The
  `RollingLog` mesh is built by `RobloxDev/Art/KillZombies/kz_thornstalker_log.py` (run
  headless; it writes `export/ThornstalkerLog.fbx` and `ThornstalkerLog.blend`), coloured by
  palette v2 like the area zombies, uploaded as a Model owned by the group.
  `Assets.Enemies.PharaohMummy` was converted the same way from `Workspace.Bosses.PharaohMummy`,
  with a placeholder staff (a union, `BossAttacks.PharaohMummy.Staff`) welded to `Hand_R`; the
  sarcophagus is a placeholder union too. `Assets.Enemies.Swampjaw` was converted from
  the user's Humanoid rig in `Workspace.Bosses` (AnimationController instead, root anchored). Its
  idle, walk and attack animations are built in code (see "Enemy animations built in code"). The Bog Bloater (GDD boss 2) and the Zombie Brute
  (`ZombieBoss`) are in no wave now.
  `Assets.Enemies.BogBloater` is a placeholder: a recolored copy of `ZombieBoss` with a belly,
  frogs and a `Mouth` Attachment.
  Sunken Captain (Ocean Depths, GDD boss 7 in Rotfin's place): Whirlpool up close (a Quake that
  drags players in first, then a water ring to jump), Anchor Hook mid range (a Lash: an iron
  `AnchorChain`, a recoloured copy of the Pharaoh's bandage strip, with an `Anchor` tip),
  Pirate Ships (Sweep, three lanes) and Tidal Wave (Sweep, a wall with a gap) at any range,
  and below half health its Enrage phase (`AttackGap` 2s, `CooldownScale` 0.35).
  Fossil Warden (Ancient Lands, GDD boss 8): Ancient Roar up close (a push and 1s stun, no
  damage), Pillar Row mid range (FenceLine with the user's `RisingPillar`, solid for 5s), Ruin
  Collapse at any range (DropRain with scattered drops: `FallingRuinChunk` shattering into a
  solid `RubblePile`), Bone Spokes up close (a Spokes wheel), and below half health its
  Crumbling Temple phase (`Temple`). Both were converted from the user's Humanoid rigs in
  `Workspace.Bosses` like the Thornstalker (same joint names, so `ArmRigs.UpperArms`), and
  their attack parts copied from `Workspace.BossAttackAssets.<Boss>_Attacks`. The `PirateShip`
  (a placeholder galleon), `Anchor`, `BoneSpikeSegment` and `BoneSpikeCluster` are built by
  `RobloxDev/Art/KillZombies/kz_ocean_ancient.py` (`OceanAncient.blend`) on palette v4 (v3 plus
  three colours; Decal 93671998020500, texture `rbxassetid://104099059876162`; v3 is kept as
  `export/KZ_Palette_v3.*`). A mesh over 2048 units at import (20 studs, as these export 100x)
  is shrunk to fit: the ship came in at 0.79 and its Size was set back by hand.
  The last four (GDD bosses 9 to 12, the user's rigs in `Workspace.Bosses`, converted like the
  Thornstalker into `Assets.Enemies`, same joint names, so they play the Thornstalker's idle
  and walk and act every attack out with code poses: none has animations of its own yet; their
  parts copied from `Workspace.BossAttackAssets.<Boss>_Attacks`). They share `lateBoss` in
  `EnemiesConfig` (pace, `AttackGap` 1.2) and each mixes close, mid and far attacks with
  attacks over the whole area. Cosmic Behemoth (Cosmic Lands): Meteor Shower (DropRain),
  Orbit Ring (DropRain with the 22-stud ring), Crystal Slam (Quake), Gravity Pull (Quake with
  a pull), Void Beam (Blast from its `Chest`), Supernova (Flood Spots), Gravity Grid (Grid
  Checker), Meteor Wall (Sweep Walls), phase 2 Black Hole (a Volcano with a pull:
  `BossAttacks.CosmicBehemoth.BlackHole`, a neon ball made in Studio). Blossom Colossus
  (Cherry Blossom): Root Eruption (Spokes), Root Cage (Cage), Petal Storm (StrawBurst with
  petals), Blossom Mark (Mark), Petal Tide (three Sweep walls, `PetalWave`, a pink copy of the
  Captain's `TidalWave`), Root Lattice (Grid Lanes), Canopy Shelter (Flood Ring), phase 2
  Full Bloom (Enrage with `PetalAura`, `CooldownScale` 0.5). Moldmaw (Enchanted Mushroom
  Forest): Spore Lob (MudBomb with damaging `SporeCloud` puddles, a green copy of the
  Swampjaw's `MudPuddle`), Mushroom Mines (DropRain Sprout), Spore Roar (Quake), Fungal
  Charge (Charge with a trail), Spore Bloom (Flood Shrink; a decoy from phase 2), Minefield
  (Grid Path), Spore Wave (Sweep with LingerTime, `SporeWave`), phase 2 Overgrowth (a
  Volcano: `GiantMushroom`, the `ExplodingMushroom` scaled up with a `Crater`). Thunder
  Colossus (Stormpeak Highlands): Lightning Strikes (DropRain: a spark falls, a
  `LightningStrike` lands), Static Charge (three charges with live trails), Thunder Clap
  (Quake), Chain Lightning (Mark Bolt), Static Floor (Grid All, Airborne; four quicker
  pulses from phase 2), Storm Lanes (Grid Lanes, bolts), Crossfire (two Sweep walls at once,
  one each way), phase 2 Eye of the Storm (Rotor). Health climbs x2.5 per biome from the
  Fossil Warden; damage and timings are first guesses.
- **Sounds (`SoundService.SFX`, Studio):** the weapon, combat, cage and Go Home sounds are in the
  folders `Weapons`, `Combat`, `Cage` and `GoHome`, all from Roblox's licensed "Pro Sound Effects"
  library (found with `AssetService:SearchAudio`, artist "Pro Sound Effects"), not Creator Store
  uploads, which are mostly rips from other games. Each weapon's `SwingSounds`/`ImpactSounds` and
  stream/beam loops use them (`FLESH_HITS`, `BULLET_IMPACTS` are shared lists in
  `WeaponsConfig`); the `Sound` juice component plays one on any weapon event (the Plasma
  Cannon's shot on `Fired`). Every enemy death near the player squelches
  (`JUICE.DEATH_SOUNDS`, at most every `DEATH_SOUND_GAP`), and the cage reveal has a sound per
  beat (`CagesConfig`: rattle, unlock, burst and break, shimmer, fly, arrive). `EggExplosion`
  never existed, so its old users now name `Explosion`.
- **Undead Scarecrow (GDD boss 1):** `Assets.Enemies.UndeadScarecrow` is modelled
  in the same .blend (collection `UndeadScarecrow`) and merged the same way, but rigged from
  scratch: about 18 studs tall, its shoulder joints at the real shoulders because its arms hang
  at an angle (60 degrees up is straight out: Spin's `ArmRaise`). It plays the Zombie's idle and
  walk animations. Its
  colours are on palette v2 (`rbxassetid://129661267207000`), which keeps v1's swatches in place
  and adds ten; the area zombies still use v1. Export one model with
  `blender -b AreaZombies.blend --python kz_merge_all.py -- UndeadScarecrow`.
- **Area zombies:** each area has its own regular zombie in `Assets.Enemies`, modelled in
  Blender (`RobloxDev/Art/KillZombies/AreaZombies.blend`, exports in `export/`) and rigged as R6
  like the Zombie, so the Zombie's animations play on them. Each R6 limb (`Torso`, `Head`,
  `Left Arm`...) is one MeshPart: every piece of that limb merged in Blender, coloured by a shared
  palette texture (`TextureID` `rbxassetid://138812056318243`, `export/KZ_Palette.png`: one
  16-pixel swatch per colour, each face's UVs on its swatch). Glowing pieces are kept apart as
  Neon parts (`<Limb>_Neon<n>`) welded to their limb. An invisible anchored `HumanoidRootPart`
  holds the joints. So a zombie is 7-13 parts and its hit squash costs about what the Zombie's
  does. To change one, edit the source pieces in the .blend, rerun the merge (headless:
  `blender -b AreaZombies.blend --python kz_merge_all.py`, both in `Art/KillZombies`; it writes
  `<Name>_merged.fbx` with three `KZMarker` cubes that line the import up with the rig), upload,
  and swap the limbs in place, keeping the root and rebuilding the joints where they were.
  Templates are 0.85 scale (bodies about 5 studs), drawn at 1.5x that in fights (`Scale` in
  `EnemiesConfig`, applied by each client as it builds the model; their stop distance, spacing and
  reach are scaled to match);
  `SmallFieldZombie`/`SmallMarshZombie` are 0.68. In waves: Green Fields (Field), Wet Lands
  (Marsh), Sand Lands (Mummy), Wild Woods (Feral Vine), Frozen Lands (Frozen Walker), Lava Lands
  (Magma Ghoul), Ocean Depths (Drowned Sailor), Ancient Lands (Skeleton), Cosmic Lands (Cosmic),
  Cherry Blossom (Blossom), Enchanted Mushroom Forest (Mushroom), Stormpeak Highlands (Storm).
  Health climbs x2.5 per area, a placeholder for the balance pass.
- **Guns are placeholders:** the gun models are simple parts. Guns have no animations; the arm
  hangs and the gun points forward.
- **Projectiles** aim at where an enemy is drawn now, with no lead, so a fast enemy far away can be
  missed. A prop between the player and the target stops the shot. Explosive shells lead, but
  only in a straight line: an enemy that turns mid-flight can step out of the blast.

## Testing in Studio (MCP)

- The intro waits for a press. While `IntroConfig.ShowInStudio` is true, send one with
  `user_keyboard_input` (e.g. Space) before testing anything else.
- The cutscene only plays on a tutorial session, so an account that has played won't see it. Set
  `CutsceneConfig.ForceInStudio` to watch it, or set `Player.PlayerData.TutorialCompleted.Value` to
  false from the Server window before pressing start (the saved profile isn't touched).
- **Playing as a new player:** Studio API access is on, so tests load the saved Studio profile
  (`Studio_Store_49`). `DataConfig.FRESH_PROFILE_IN_STUDIO = true` plays on a brand-new in-memory
  profile (ProfileStore's Mock, never saved): the cutscene and the whole guided first run play.
  Turn it back off after.
- To review a cutscene shot: set `ReviewSpeed` and `StartAt`, poll the player's `CutsceneShot`
  attribute, then `screen_capture`. A capture can land a few seconds late, so send the polls and
  captures for a scene in one batch.
- For 2 players: Test tab, Clients and Servers set to 2, Start. `list_roblox_studios` then shows a
  server window and one window per player, each controllable with `execute_luau` (Client or Server)
  and `user_mouse_input` using `instance_path`.
- Move characters with `character:PivotTo(...)` on their own client. Far from the hub the map
  may not have streamed in yet: anchor the HumanoidRootPart, move it, wait a few seconds, then
  unanchor, or the character falls through and respawns home (which resets the run).
- Studio test keys (`CombatDevController`; the server ignores them outside Studio): Q cycles
  weapons, B opens the world boss join window (again: closes it early), U opens every boss fight on your run (every stage before
  each boss counts as cleared; press it away from the hub, where the run would reset at once)
  and H drops the bosses in your fights to 45% health, starting their phase 2. J throws you as
  if hit (Studio only, `CombatConfig.DEV_STUN`), to see the stun without a fight; pressed while
  stunned, it adds another stun's length.
- **Stage warp** (`StageWarpService`, `StageWarpController`, `StageWarpConfig`): the admin panel
  (P) > Global tab > Warp to Stage > OPEN shows `Main.Frames.StageWarp`, every stage in
  `AreasConfig.Order` with a GO button (a hidden `Content.RowTemplate` cloned per stage). GO
  starts a new run for the whole party (`AreaRunService.SetClearedQuietly` with replace: the
  old run ends like a reset without its toast, ending its fights and opening unopened cages,
  then exactly the stages before the pick count as cleared), streams the stage in and moves the
  player into its box near the entrance, root anchored for `ANCHOR_TIME`; the fight starts as
  if they walked in. Works from the hub, and warping to the same stage again restarts its fight. Honoured only in Studio or for a player on
  `AdminConfig.Whitelist` (`StageWarpConfig.IsAllowed`; the panel's "everyone while the
  whitelist is off" doesn't count), otherwise the row is hidden. An admin panel row with an
  `OpensFrame` attribute opens that `Main.Frames` popup instead of running a command.
- Free gifts: the Player attributes `FreeGiftsDebugReady` (every tier ready) and
  `FreeGiftsDebugEntry` (force the pool entry) work in Studio, set from the Server window before
  the client first asks for its status (it doesn't re-ask until a spin).
- Typing into the admin panel from the MCP: `user_keyboard_input` `textInput` needs the
  TextBox's `instance_path`, after clicking the box; click elsewhere to fire its FocusLost.
- Equip a Tool from the Backpack to stop a player attacking while you watch health, or turn
  auto-shoot off with T.
- MCP key presses reach the game late (a second or more) and at about four a second, too slow
  to mash out of a grab at the real `Presses`; to test breaking free, lower the attack's
  `Presses` to 3 for the test (it then breaks in about a second).
- To test new zombie attacks without playing through the run, put a test wave in Green Fields
  I's `Stages` (any `EnemiesConfig` types) and revert it after.
- To test the death popup, set the character's Health to 0 from the Server window while it
  stands in an area, then press a button with `user_mouse_input` (`moveTo` the button's
  `instance_path` first) within the 10 seconds.
- MCP code can't `require` the game's modules (blocked by Capabilities, in every DataModel) and
  `_G` is nil there. Observe by listening to remotes in each window instead, keeping logs as
  attributes on a Folder. To test a module's logic, paste a copy of it into the snippet.
- MCP code can't fire the game's remotes from the client either; trigger them through real input
  (`user_keyboard_input`, e.g. Q to cycle weapons, or a UI button via `instance_path`).
- The virtual mouse can't click the 3D world (it reports hitting CoreGUI) and VirtualInputManager is
  locked, so clicks and taps that aim at the world have to be tested by hand.
- `screen_capture` sometimes shows only the UI over a black world; it renders after a moment, and
  `camera_position` / `look_at_position` give a side view.
- The enemies hit back: give the test character a huge `MaxHealth` from the Server window, or it
  dies and the fight resets. Use about 1e6: at 1e9 a hit is lost to rounding, so damage can't
  be counted.
- A change to `default.project.json` needs a `rojo serve` restart and a plugin reconnect; a running
  server doesn't pick up new mappings.
- If Rojo stops syncing (it quit once when whole folders were deleted), restart `rojo serve` and
  have the user press Connect in the Rojo plugin; Studio keeps running the stale scripts until then.
- A timed-out `start_stop_play` can leave the MCP plugin stuck ("Start play hasn't finished yet");
  have the user press Play themselves.
- `ProximityPrompt:InputHoldBegin()` / `InputHoldEnd()` trigger a prompt from a client execute,
  but only while it's shown. Never move a trapped (server-anchored) character from its client:
  the server keeps it in the cage, and prompts and picks measure from there.
- MCP key presses land too late to time a lockpick press. To test a lock, set
  `LockpickConfig.DEFAULT.GoodWidth` to 359 for the test and put it back after. To see a cage
  open without picking, set its `Opened` attribute from the Server window (no animal flight).
- `screen_capture` with `camera_position` during a playtest can leave the camera Scriptable
  afterwards; capture without it, or set `CameraType` back to Custom.
- Studio API access is on (checked 2026-11-18): Studio tests load and save the Studio profile
  (`Studio_Store_49`, separate from live's), so what a test does to it sticks. Use
  `DataConfig.FRESH_PROFILE_IN_STUDIO` to test as a new player without touching it.
- Animations can be built in code as KeyframeSequences. To preview one unpublished, a Client
  execute can pass it to `KeyframeSequenceProvider:RegisterKeyframeSequence` and load the returned
  id on the character's Animator. Publishing needs the user (right-click > Save to Roblox).
- Rojo can lag behind an edit; a play session started too soon runs the old code. Before testing a
  change, check the running script's `Source` has it (e.g. `PlayerScripts` for client code).
- The admin panel queues commands through a DataStore, so Add/Set Cash do nothing in Studio without
  API access. Test Cash comes from the daily reward ($3K, top-bar calendar icon) and the 5-minute
  playtime reward ($5K, enough for the Katana).
- A client-made Tool gets removed; to test something with a Tool in hand, create it in the
  player's Backpack from the Server window and equip it from the Client.
- MCP code can't fire the game's remotes from the Server window either (Capabilities), so a
  client-only effect has to be reached by playing it through, e.g. clearing an area for the cage
  reveal.
- A `ProximityPrompt` with `Exclusivity` OnePerButton only responds to `InputHoldBegin` while it's
  the nearest one; stand closest to the prompt you want.
