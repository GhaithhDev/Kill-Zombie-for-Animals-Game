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
  attributes `NoBlur`, `KeepHUD` and `NoSound` change that behaviour.
- `Signal` (Packages) runs each handler with `task.spawn`, so handlers start immediately.
- `workspace.StreamingEnabled` is on: clients may not have far parts. Send the data clients need
  instead of having them read distant parts.

## Combat

### Weapons (`WeaponsConfig`, `WeaponController`, `WeaponService`, `WeaponValidator`)

- **Holding:** every player always holds one weapon, a model welded to the hand (not a Tool). It
  hides, and can't attack, while any Tool is held. Its `EquipAnimation` (e.g. the never-ending
  `KatanaIdle` pose) stops then too; at Action priority it would hold the arm down over the Tool's
  `toolnone` pose and point held animals at the ground. A single-keyframe animation holds its pose
  until stopped, so a hold pose needs no looping. Swing and shoot animations play at Action2, above
  it; at the same priority the two would blend half and half. The model streams to clients
  atomically, so juice always finds its parts and attachments.
- **The ladder (buying and switching):** see "Weapon ladder" below.
- **Targeting:** auto-attack sticks to the nearest enemy (`Targeter`, which measures to the enemy's
  edge using its `Radius`). Manual input shares the same cooldown.
- **Auto-shoot (`AutoShoot`, `AutoShootButtonController`, `CombatConfig.AUTO_SHOOT`):** auto-attack
  only fires on its own while auto-shoot is on; off, the nearest enemy only aims a press (left
  mouse, R2, the Attack button, a tap). `HUD.AutoShoot` is a raised two-look button reading
  "Auto Shoot: ON/OFF", with "[T]  " in front on a keyboard and mouse (only they have the key,
  `AUTO_SHOOT.KEY`), and wider then (`KEY_ASPECT`). Until the player picks, it follows the last
  input type: on for touch and gamepads, off for keyboard and mouse; the pick is saved (the
  `AutoShoot` setting). On touch it moves over the ContextActionService Attack button
  (`CombatConfig.ATTACK_ACTION`), sized from it.
- **Target reticle (`TargetReticleController`, `CombatConfig.TARGET_RETICLE`):** while auto-shoot is
  on, `Assets.BillBoards.TargetReticle` (a ring, ticks and a dot, all frames) spins on the
  auto-target (`WeaponController.GetAutoTarget`), sized to the enemy's model in studs, popping in
  on each new target.
- **Aim cursor (`AimCursorController`, `CombatConfig.AIM_CURSOR`):** with auto-shoot off, a gun
  (`WeaponController.HoldsAimingGun`: a fire mode with AimsAtClick) and a keyboard and mouse, the
  mouse cursor is a crosshair; otherwise the default. Nothing else sets `MouseIcon`.
- **Tools come first:** a press (left mouse, a touch, R2 or the Attack button) that starts while a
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
      R2 and the mobile Attack button shoot where the character faces. Melee ignores clicks for aim.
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
      positions). A click or tap aims at that point; R2 and the Attack button at `Range` ahead.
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
    within `CHAIN.CLICK_RADIUS`; R2 and the Attack button the nearest within `CHAIN.AIM_CONE`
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
- **Chains:** `ChainAttack = true` (the Katana and Greatsword chain; guns can't). `SwingAnimations`
  sets the chain length, and every stat in `PER_STEP_STATS` may be a per-step table.
- **Animation speed:** any `SwingAnimations` entry can be `{ Name = key, Speed = n }`
  (`WeaponStats.AnimationOf`); hit-stop resumes the swing at that speed. `HitTime` and `Cooldown`
  are real seconds, so scale them with it (the Greatsword plays at 2 with halved HitTimes).
- **Juice:** components in `Combat/Juice/Components` listen to `WeaponInstance` events.
  `JuiceDirector` owns screen shake, the camera push (`Push`, moving the camera along its look
  direction; field of view belongs to `ZoomController`), hit-stop (`Frozen` signal), slow motion,
  sounds (with an optional pitch) and merged damage numbers. `Juice/Effects` holds the flash,
  death pop, kill fling and particle burst that other code reuses.
  - **Slow motion** (`JuiceDirector.SlowMo`, `TimeScale()`): Roblox can't slow the world, so the
    things worth slowing multiply their dt by `TimeScale()`: enemy movement and reactions, the
    corpse timer, projectiles, death pops, flings, kill orbs and new particle bursts.
  - **Every hit** (`HitReaction` juice, and teammates' hits): the enemy leans away and squashes
    (a uniform `ScaleTo` from its feet), then wobbles back on a spring
    (`EncounterConfig.JUICE.HIT_REACTION`), sized by the hit's share of its health.
  - **Every kill:** orbs burst out and fly to the killer, chiming with a rising pitch for the local
    player (`Juice/KillOrbs`, `JUICE.ORBS`). `DeathPop`'s `FlingChance` (Greatsword, Shotgun)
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
- **Contexts:** `ContextRouter` has a default context (`EncounterContext`, area fights) plus an
  override that `Set` installs while it's active (`SharedContext`, the world boss). A context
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
  weapon not owned; the best affordable one gets the new-item popup (see "New-item popup"). The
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
    its name, its model spinning (`ViewportPreview`), its DPS, and a raised button with its price
    (green when affordable, `RaisedButton`) or EQUIP, the one in hand outlined in gold. Opening it
    scrolls to the next one to buy (`GuiScrollUtils`); `ShowWeapon(id)` opens it on that one. It
    opens from the HUD Weapons icon (its `ToggleButton` ObjectValue), or by walking into the stand
    in front of the weapon pads (`Workspace.Functional.OpenFrames.WeaponShop`). The old one-weapon
    frame is backed up in `ServerStorage._OldUI_WeaponShop_2026-11-16`.
  - The recommended weapon (`RecommendedWeaponController`, `WeaponShopConfig.RECOMMEND`): as a
    fight starts in the stage the player stands in, `Main.RecommendedWeapon` pops in under the
    fight's HUD: "{weapon} recommended" (the stage's `RecommendedWeapon`: its biome's first
    weapon for stage I, its last for II and III) and whether they're ready, own it or must buy it.
  - The pads (`WeaponPadsController`): every weapon floats and spins over its anchor part in
    `Workspace.Functional.WeaponPads` (named by weapon id; the model is Persistent for streaming),
    with a sign and a prompt: Purchase (the price on the sign) on every weapon not owned, Equip on
    owned ones, none on the one in hand. Nothing is locked or dimmed.
  - The reveal (`WeaponRevealController`, `WeaponShopConfig.REVEAL`), after a purchase. Movement
    is locked. The weapon shows on the player's +Z side, and the camera looks along world -Z at it
    without turning (only the weapon spins):
    1. Charge: the world dims (a client `ColorCorrectionEffect`), and the weapon appears as a dark
       silhouette (its `Tint` glow). Energy is pulled into it (an inward sphere `ParticleEmitter`),
       and it spins faster to a quickening, rising beat as the camera creeps in (`Push`), then
       freezes for a beat.
    2. Reveal: a white flash (`Main.ClearFlash`), a boom, a camera kick, the weapon punching up in
       size, the gold glow, a shockwave disc, rotating light rays and a beam.
    3. Showcase: the weapon spins in the middle of the screen with `Main.WeaponReveal` ("NEW
       WEAPON!" and its name) at the top. After `CONTINUE_DELAY`, `Main.WeaponRevealContinue` asks
       for any input (key, click, tap, gamepad) at the bottom; the reveal waits for it.
    4. Finale: the weapon streaks into the hand with a trail. The real one (equipped by the server,
       hidden locally until then) appears, with a ring at the feet.

    Skipped while another cutscene has the camera.
- Tunables: `WeaponShopConfig` (texts, the shop's cards, the recommended-weapon banner, pads,
  reveal).

### Area fights (Type 1): `EncounterService`, `AreaPresence`, `EncounterContext`, `EncounterHudController`

- **Biomes and stages:** each of the twelve map areas (a biome: Green Fields to Stormpeak
  Highlands, `AreasConfig.Biomes`) is played as `STAGE_COUNT` (3) stages in a row along the path,
  so 36 fights. Each stage has its own box under `Workspace.Functional.Areas`, map folder under
  `Workspace.Map.Areas` and `AreaEndAt` marker, all named `<Biome>_<n>` (`AreasConfig.StageKey`),
  and its own `AreasConfig.Items` entry and place in `Order`, both built from `Biomes`: shown as
  "Green Fields I/II/III", `Biome`, `Stage`, one wave, and `CageRareOdds` on the last stage
  (`LAST_STAGE_RARE_ODDS`, 3). Stage I is a wave of the biome's zombie, II a bigger one, III the
  boss alone (`Enemies = {}`, so it comes straight in); a biome with no boss yet (Cosmic Lands
  on) has its biggest wave as III instead. A wave's boss appears after the wave's enemies die,
  and the wave ends when the boss dies. Animals, the Index, `BestArea` and the rewards go by the
  biome (`AreasConfig.BiomeOf`); fights, walls and unlocks by the stage. The last four biomes came
  from Climb for Animals Eggs: their animals, Walk animations, Index biome buttons and walk-in
  banners. Two biome names have spaces, matching their UI names.
- **The map (`tools/AreaStages.luau`, run once on 2026-11-16):** shrank every area to half its
  width and 80% of its length, then copied it twice behind itself, the copies' colours shifted
  slightly (`SHADES`). Walls kept their distance from the edge, floor art shrank with the floor,
  props kept their size. Stage boxes are 80-83 wide; the path now ends near Z -8150. The hub's
  back wall got a module each side to meet the narrower entrance. Its header lists the rules.
- **Area banners (`WalkInAreaController`):** each stage's marker in `Workspace.Functional.AreaEndAt`
  (a Persistent Model, so far markers never stream out) sits at its box's far (-Z) edge; the
  player is in the stage whose band (previous marker to its own) they stand in, and the banner
  (`Main.Notifications.AreasIndicator.<Biome>`) shows only when the biome changes. Move the
  marker when a stage's box changes.
- **Locked walls wait for the opening:** `AreaWallsController` keeps them out of Workspace until
  `IntroGate.WhenFinished`.
- **Presence:** "inside" means standing in the box, or having stepped out less than
  `PRESENCE_GRACE` (3s) ago. Dying counts as stepping out. Grace is per area, and adjacent areas
  work. The player attribute `CombatArea` drives the HUD. An area the player hasn't unlocked never
  counts as stood in, so a player who gets past its wall starts no fight and earns nothing.
- **Unlocks (`AreaUnlockService`, `AreaWallsController`):** areas open in `AreasConfig.Order`. The
  first is always open; clearing an area unlocks the next for every party member inside at the clear
  (not on claiming a cage). Saved in the profile as `UnlockedAreas` (a table, so it never reaches
  `PlayerData`; the `Areas` remotes carry it). Each client clones `Assets.NotUnlockedWall` across
  the front (+Z) side of every locked area's box, as wide as the box. The server sends the boxes on
  join, so the walls go up before data loads. Saved unlocks remove their walls instantly; a new
  unlock sinks its wall after `LOCKED_WALL.SINK_DELAY`, with a toast. Saves from before stages
  held biome names; `Data/Migrations` (run as the profile loads, before any service reads it)
  turns the furthest one into every stage up to and including that biome.
- **Lifecycle:** a fight belongs to a party and an area, at most one per party per area. Walking into
  an area starts one, healing every living member inside to full (`FULL_HEAL_ON_START`); after a clear you must walk out and back in. It lives while at least one party
  member is inside, and ends "Abandoned" at zero. While nobody stands in the area, the member who
  stepped out last gets a `LEAVE_WARNING` toast as they leave and every second, then one when it
  resets. When the last wave is beaten it ends "Cleared" and
  fires `EncounterService.Cleared(areaName, playersInside)`.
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
  dies shatters (a burst of `SHATTER_COLOR`). The world boss doesn't freeze.
  `EnemyFrozen` names the weapon, whose `Freeze.Sound` plays as the enemy freezes and `MeltSound`
  as its crystal melts (not on a shatter), for a local player within `SOUND_RANGE`.
- **Hit checks:** the server checks each target is alive, belongs to the attacker's party, is past
  `HittableAt`, is within the weapon's reach plus `RANGE_TOLERANCE` of where the attacker stood
  (measured to its edge), and that the shot still has a hit to claim on it (see Weapons).
- **Enemies hit back (`Combat/EnemyAttacks`, `EnemyAttacksConfig`):** each enemy's `Attacks` (by
  name) name a `Kind`, a module in `Shared.Combat.EnemyAttacks` holding both halves of that attack
  (its header documents the interface). `Common/` holds helpers kinds share and isn't a kind:
  - Server: `Melee` (nearest member within `Range` of the edge, still in `Range` at the hit).
  - Client:
    - `WindupGlow`: red glow through the wind-up, the glow layer of the model's `Tint`.
    - `GroundCircle` and `GroundSector`: ground telegraphs, a circle and a cone, each with a fill
      that grows by server time.
    - `Impact`: a landing burst, plus shake and sound scaled by distance.
    - `Lean`: a whole-body pose over the feet.
    - `Mouth`: where it spits or breathes from (a `Mouth` Attachment, else the Head).
    - `Arms`: poses the shoulders (forward/out, held over the animations). A `Rig` (an attack's
      `ArmRig`) names the joints and axes: `Arms.R6` by default, `SWAMPJAW_ARMS` in
      `EnemyAttacksConfig` for the Swampjaw.
    - `Jaw`: opens a jaw Motor6D (`JawJoint`, `JawAxis`; the Swampjaw's lifts its upper snout).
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

  Kinds:
  - `Animation`: Melee, and plays the attack's `Animation`; `Windup` = seconds from the
    animation's start to its impact.
  - `Lunge`: Melee; leans back, then lunges.
  - `JumpSmash`: leaps at a member within `MaxDistance` and hits everyone within `Radius` of the
    landing spot; a ground circle fills as it lands; no glow.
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
    Hazards: a Box per lane per wave that grows outward with the run, one hit per wave; with
    `BurnTime`, another per lane that keeps burning that long after the run (`BurnDamage` every
    `BurnRehit`, `Knock = false`), judged after the attack ends too. `StompAnimation`.
  - `Blast` (the Molten Colossus's Core Blast): plants itself facing a member between
    `MinDistance` and `MaxDistance`; its `CorePart` (the Motor6D moving it) swells and lights up
    while a strip `HitWidth` wide fills down the lane (`InnerRadius` to `Overshoot` past them, at
    most `Length`, never past the edge). At `Windup` a neon beam tears from the core down the
    lane at `BlastSpeed`; its hazard is a Box growing with the front, held `BlastHold`, throwing
    players sideways out of the line. `BlastAnimation`.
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
    player; expanding Ring; Sector, a pie slice) with a time window, a dodge rule
    (Outside or Airborne), `Damage`, a `Group` (hit once between them), a `KnockGroup` (thrown
    once between them; default once per attack), `Rehit` and `Victims`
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
    short, held upright by an AlignOrientation; the remote carries `stopShort` for it). Tunables: `CombatConfig.HAZARDS`. A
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
    the characters through `WorldFilter.Exclude`; use it for any new one. `Workspace.BossAttackAssets` holds the user's source parts for every boss;
    copy a boss's folder there into `Shared.Assets.BossAttacks` when building its attacks.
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
    party. A knocked-down player can't swing (`PlatformStand`). Dying counts as stepping out, so a
    solo death resets the fight.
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
- **Visibility:** every party member sees every one of the party's fights, from anywhere. Players
  outside the area can hit those enemies, but only members inside get rewards.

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

### World boss (Type 2): `WorldBossService`, `WorldBossController`, `WorldBossHudController`, `SharedContext`

- **Joining:** Join button only. Players are teleported into the sealed `Workspace.Functional.WorldBossArena`
  and leave only through the Leave button or by dying.
- **Phases:** `ReplicatedStorage.WorldBossState` attributes `Phase` (Idle, Warning, Intro, Fighting,
  Defeated, Escaped) and `PhaseEndsAt`. `HUD.BossAriveTimer.TextLabel` uses `COUNTDOWN_TEXT`.
- **Attacks:** telegraph parts are the damage area; the server tests the telegraph's geometry minus
  `TELEGRAPH_EDGE_GRACE`.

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
  with cages still saved, opens one of them at random with a toast, so nothing is lost; on the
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
  the animal glows its rarity's color, spins and flies into the player, then a toast.
- **The reveal (`CagesConfig.REVEAL`, by rarity):** the rarer the animal, the longer the build-up
  (`BuildUp` seconds; Common has none). The cage glows its rarity's color (its `Tint`) and shakes
  harder to a quickening, rising beat; from Epic the camera pushes in, from Legendary a beam of
  light rises. The burst plays the rarity's `Sound` and extra shake.
- **The label** (`AnimalStatsGui`, a 5-stud BillboardGui on the animal's top): `placeLabel` lifts
  it `LABEL.GAP` clear of the head, or above the roof when it wouldn't fit under it, and drops it
  back over the head as the cage bursts.
- The pick is saved at once; the server grants the animal `CagesConfig.GetOpenTime(animal)` later
  (it includes the build-up), as it reaches the player (a picked cage left unopened by leaving is
  granted on rejoin).
- The camera is driven through a render step at camera priority, so `JuiceDirector.Shake` and
  `Push` still land on top.

### Rewards and progress

- `PlayerProgress`: `IncomePerSecond` and `BestArea` (furthest unlocked area,
  `AreaUnlockService.GetBestArea`) size the scaled rewards and money packs.
- Reward types (`DailyRewardsConfig`): `Cash`, `CashMinutes`, `MoneyBoost`, `Pet` (optional
  `Size`), `AreaPet` (rolled from the best area, `RareOdds` boosts its rarest animals). Shared by
  daily, playtime and leave rewards.
- The Index pays Cash only. The group reward pays Cash. `EventsConfig.Events` is empty (the
  framework stays for future events).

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
- `HUD.LeftIcons`: a grid of raised tiles (Store, Weapons, Index, Pets, Party, Playtime), each a
  TextButton with `Main{ImageLabel, TextLabel, Notice}`. Weapons and Party have blank icons
  (placeholder). Playtime's label counts down to the next reward. `HUD.Stats.Money.Amount` shows Cash.
- `HUD.Encounter`: AreaName, Status (has a UIScale), and BossBar with BossName and
  Bar{Fill, HealthText}.
- `Main.Frames.Party`: Header.Main{Title, Count, X}, Members.List.MemberTemplate,
  Players.List.PlayerTemplate, Players.Empty, LeaveFrame.Leave, DisbandFrame.Disband.
- `Main.Frames.PartyInvite`: cloned from AcceptGift, with `NoBlur` and `KeepHUD` set.
- `HUD.WorldBoss`: Invite (raised Join), BossBar, Leaderboard, Leave (raised), Result.
- `Main.Frames.WeaponShop`: Header.Main{Icon, Title, X}, List (a ScrollingFrame with a
  UIListLayout and UIPadding) holding the hidden `WeaponCard` template: Content{WeaponName,
  Preview, Icon, PowerPill.Power, Buy, EquippedLabel, Stroke, EquippedStroke}. ObjectValues
  CloseButton and ToggleButton.
- `Main.Frames.NewItemPopup` (copied from Throw Food): Header.Main{Title, X}, Body{Subtitle,
  ItemName, Price, StatPill.Stat, IconCard{Icon, Preview}, Buy, Timer.Fill}.
- `Main.RecommendedWeapon`: a hidden CanvasGroup with a UIScale, Title and Subtitle (a clone of
  ClearedBanner).
  `Main.WeaponReveal`: hidden CanvasGroup at the top with a UIScale,
  Title and WeaponName. `Main.WeaponRevealContinue`: hidden TextLabel at the bottom, with a UIScale.
- `Main.ClearFlash`: a full-screen white Frame, hidden. `Main.ClearedBanner`: a CanvasGroup,
  hidden, with a UIScale and Title and Subtitle TextLabels (texts come from `JUICE.CLEAR`).
- `Main.HurtCorners`: four red corner ImageLabels, hidden, cloned from the user's
  `Main_Backup.DangerCorners`.
- `Main.CageSkip`: hidden TextLabel at the bottom with a UIScale, cloned from
  `WeaponRevealContinue`. `HUD.AutoShoot`: a raised two-look TextButton (a clone of the Settings
  toggle) with a UIAspectRatioConstraint, at the right above the world boss timer.
- `Main.Frames.Settings.Content`: SFX (slider), HiderPlayerPets, HideOthersPets and CageCutscene
  (each `ToggleFrame.Toggle`).

## Settings (`SettingsConfig`, `SettingsService`, `SettingsClient`, `SettingsController`)

Every setting is saved in the profile's `Settings` table, only once the player changes it (the
rest are `SettingsConfig.Items` defaults). The server sends them on join (`Settings.Sync`) and
saves one per `Settings.Set`, checked by `SettingsConfig.IsValid` and a rate limit. The client
holds them in `SettingsClient` (Get, Set, Changed, IsChosen), which sends a change
`SEND_DELAY` after the last one (a slider drag is one save). Keys: `SFXVolume`, `HideOwnPets`,
`HideOthersPets`, `CageCutscene`, `AutoShoot` (Default nil: the device decides until picked).
Add one by adding its Items entry and a row in Studio, and listening to `SettingsClient.Changed`.

## How to add things

- **Area (a biome):** build its three stages in the map after the last one, each with a box part
  in `Workspace.Functional.Areas` named `<Biome>_<n>` (bottom at ground level, `CanCollide`,
  `CanQuery` and `CanTouch` off, transparent, its front (+Z) side at the entrance) and an
  `AreaEndAt` marker of the same name at its far edge; add a `Biomes` entry with its three
  stages, a banner in `Main.Notifications.AreasIndicator` named by the biome, and its animals'
  `Area`. A stage with no box gets a warning at start.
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

## Intro: loading screen and logo (`src/first`, `IntroGate`)

The one exception to "UI lives in StarterGui" and "tunables go in `Shared.Configs`": it has to show
before anything else has replicated, so everything is in ReplicatedFirst. The script is
`ReplicatedFirst.Intro` (Rojo, `src/first`); the UI is `ReplicatedFirst.IntroScreen` (Studio).

- **Config (`src/first/IntroConfig.luau`):** the studio logo is `Logo.Image`. Also the texts, tips,
  timings, sounds, the stages and `ShowInStudio`.
- **Flow:** loading screen until every stage is done, then the logo, "Presents" and Press to Start
  (any key, click, tap or gamepad button). Then it fades into the game.
- **Skip** appears after `Skip.Delay` and goes straight to the logo screen. Map and assets keep
  loading behind it, but Press to Start shows "Getting ready..." until the `Essential` stages are
  done (game, data, controllers, UI).
- **Stages (`LoadTracker`):** run at once, each adding its `Weight` to the bar. One that hits its
  `Timeout` counts as done, so nothing can hold a player at the door forever.
- **Bootstrap:** `src/client/init.client.luau` reports through the LocalPlayer attributes in
  `IntroConfig.Attributes`. Init yields every `YIELD_EVERY` so the screen keeps animating.
- **During the intro:** movement is locked (WalkSpeed and jump at 0, like the cutscenes) and the core UI in `HiddenCoreGui` is hidden. Backpack
  isn't in that list because Satchel owns it. If the intro errors, `finish()` hands the game back.
- **`IntroGate` (`IsActive`, `WhenFinished`):** anything that would pop up or attack on join must
  check it. Used by the daily, playtime and leave rewards and `WeaponController`.

## Cutscene: The First Rescue (`src/client/Cutscene`, `CutsceneConfig`)

Plays once the intro hands over. It plays on a tutorial session only: `TutorialCompleted` false in the profile, so a
new player (profiles from before it existed saved true). Finishing or skipping it fires
`Tutorial.CutsceneFinished`, and `TutorialService` marks the tutorial done while
`CutsceneConfig.FinishesTutorial` is on; leaving part way plays it again next time. About 73s. It's set in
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

## Hooks waiting for future features

- **Tutorial:** none yet. New players start with `TutorialCompleted` false and the opening cutscene
  completes it; the offer and auto-open gates read it. A tutorial should turn off
  `CutsceneConfig.FinishesTutorial` and set it when it ends. `ObjectiveIndicatorController` and
  `UIHighlightController` are kept for one.
- **Battle button:** teleports the player to their best unlocked area (`AreaUnlockService.IsUnlocked`
  along `AreasConfig.Order`).
- **More waves and spawning:** count could scale per wave by members inside when the wave spawns.
- **Still out of scope:** ammo and reloading, boss health scaling.
- **World boss attacks** (Swipe, Slam in `WorldBossService`) are their own system; the user chose to
  leave them off `EnemyAttacks` for now.

## Known issues and gotchas

- **Big animal models:** the six biggest have a `NormalScale` bringing their longest side to
  about 25 studs, like the Elephant (Mammoth and Lava Mammoth 0.75, Kraken and Stegosaurus 0.5,
  Triceratops 0.55, T-Rex 0.3; the T-Rex model is 83 studs long). Tune others the same way.
- **Walk speed** is `StarterPlayer.CharacterWalkSpeed` (25). Area zombies walk faster (28,
  small ones 30) and bosses a little slower (22), so bosses' attacks
  can be run from; the constants are at the top of `EnemiesConfig`, with `WalkAnimationSpeed`
  speeding the Zombie's walk cycle up to match. `EnemyBrain` never steps an enemy past its stop
  point, and pushes crowded enemies apart at a fixed `EncounterConfig.SEPARATION_RATE` (it once
  grew with walk speed, which made fast groups shake).
- **Leftovers kept on purpose:** `StarterGui.Main_Backup` and the egg/bat backups in `ServerStorage`
  are the user's and untouched. Sounds named after eggs (`EggExplosion`, `EggCracking`) are still in
  use by cages, weapons and the world boss.
- **`MoveTo` gets cancelled:** while a weapon faces a target, `WeaponController` sets the root
  CFrame every frame, which cancels `Humanoid:MoveTo`. Keyboard and gamepad input are fine;
  click-to-move would break.
- **Balance is placeholder:** the boss takes about a minute solo. The world boss interval
  (`MIN/MAX_INTERVAL` = 5–10s) is set for testing.
- **Overlap:** the world boss leaderboard overlaps the right-side icons.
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
  `LavaFissureSegment`, `LavaSpikeCluster` and `EruptionRock` came from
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
  No area from Cosmic Lands on has a boss yet (GDD bosses 9 to 12), so they clear on their
  last wave.
- **Missing sound:** `EggExplosion` isn't in `SoundService.SFX` (only `Explosion` is), though
  `CagesConfig.EXPLODE_SOUND`, `WorldBossConfig.DeathSound`, `WeaponShopConfig.REVEAL_SOUND`
  and the cutscene's `Blast` name it, so those play nothing.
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
- **Guns are placeholders:** the four gun models are simple parts and their sounds reuse existing
  SFX (set in `WeaponsConfig`). Guns have no animations; the arm hangs and the gun points forward.
- **Projectiles** aim at where an enemy is drawn now, with no lead, so a fast enemy far away can be
  missed. A prop between the player and the target stops the shot. Explosive shells lead, but
  only in a straight line: an enemy that turns mid-flight can step out of the blast.

## Testing in Studio (MCP)

- The intro waits for a press. While `IntroConfig.ShowInStudio` is true, send one with
  `user_keyboard_input` (e.g. Space) before testing anything else.
- The cutscene only plays on a tutorial session, so an account that has played won't see it. Set
  `CutsceneConfig.ForceInStudio` to watch it, or set `Player.PlayerData.TutorialCompleted.Value` to
  false from the Server window before pressing start (the saved profile isn't touched).
- To review a cutscene shot: set `ReviewSpeed` and `StartAt`, poll the player's `CutsceneShot`
  attribute, then `screen_capture`. A capture can land a few seconds late, so send the polls and
  captures for a scene in one batch.
- For 2 players: Test tab, Clients and Servers set to 2, Start. `list_roblox_studios` then shows a
  server window and one window per player, each controllable with `execute_luau` (Client or Server)
  and `user_mouse_input` using `instance_path`.
- Move characters with `character:PivotTo(...)` on their own client.
- Equip a Tool from the Backpack to stop a player attacking while you watch health.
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
  dies and the fight resets.
- A change to `default.project.json` needs a `rojo serve` restart and a plugin reconnect; a running
  server doesn't pick up new mappings.
- If Rojo stops syncing (it quit once when whole folders were deleted), restart `rojo serve` and
  have the user press Connect in the Rojo plugin; Studio keeps running the stale scripts until then.
- A timed-out `start_stop_play` can leave the MCP plugin stuck ("Start play hasn't finished yet");
  have the user press Play themselves.
- `ProximityPrompt:InputHoldBegin()` / `InputHoldEnd()` trigger a prompt from a client execute.
- Studio API access is off, so profiles load from the template and never save. Anything that must
  survive a rejoin (like `UnlockedAreas`) can only be checked with API access on or in a live server.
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
