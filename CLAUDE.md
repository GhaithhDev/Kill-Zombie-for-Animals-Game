# Kill Zombies for Animals

An incremental Roblox simulator built on a copy of the Steal an Egg template. Players kill
zombies in areas, open a reward cage to win an animal, and place animals in their base to earn
Cash. Rojo serves this repo to the Studio place "Kill Zombie for Animals". Simplicity and
satisfying juice come first.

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
- Remotes are declared in `Configs/RemoteConfig.lua` with Type `Event`, `Function` or
  `UnreliableEvent`. `RemotesService` creates them; use `Net:RemoteEvent(name)`, `Net:Connect` and
  `Net:UnreliableRemoteEvent`.
- Toasts: `Notify.Send(player, "info" | "success" | "error", text)` (server only).
- Sounds: names under `SoundService.SFX`. In combat code use `JuiceDirector.PlaySound(name)`;
  elsewhere use `SoundController.PlayLocalSound(SFX[name])`.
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
  `toolnone` pose and point held animals at the ground. The model streams to clients atomically,
  so juice always finds its parts and attachments.
- **Targeting:** auto-attack sticks to the nearest enemy (`Targeter`, which measures to the enemy's
  edge using its `Radius`). Manual input shares the same cooldown.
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
  - `Projectile`, the guns (Pistol, Rifle, Shotgun, Minigun):
    - Each shot flies one projectile per `Pellets` from the gun's `Muzzle` attachment at
      `ProjectileSpeed`, strays up to `Spread` degrees, and flies `Range` + its `ExtraDistance`.
    - A gun's `Projectile` entry overrides any of `CombatConfig.PROJECTILE`: `HitRadius`,
      `ExtraDistance`, `Color`, `Width`, `Length` (read through `WeaponsConfig.GetProjectileStat`).
    - Animations: `EquipAnimation` is the hold pose and `SwingAnimations` plays on every shot (both
      empty for now). A hold pose that raises the arm turns the gun with the hand; set the gun's
      `Grip` to point it forward again. Weapon animation names are checked against
      `AnimationsConfig` at load.
    - `Projectiles` sweeps a sphere along its path each frame (paused by hit-stop). On a gun,
      `MaxTargets` is how many enemies one projectile passes through. `Damage` is per pellet.
    - Aim: at the auto-target's centre. Holding the left mouse, or tapping the screen
      (`TAP_FIRE_TIME`), turns the character to that point and shoots there, ahead of auto-target.
      R2 and the mobile Attack button shoot where the character faces. Melee ignores clicks for aim.
    - `SpinUpTime` (the Minigun): it spins that long before its first shot (`Spin` event,
      `BarrelSpin` juice) and stops `SPIN_DOWN_DELAY` after it stops wanting to fire.
    - Teammates' shots: `ShotService` relays each counted shot (`Combat.ShotFired`) to the
      shooter's party and fellow world boss fighters. `RemoteWeaponsController` draws it from that
      gun's muzzle with the same seed, so the pellets match.
- **Chains:** `ChainAttack = true` (only the Katana chains; guns can't). `SwingAnimations` sets the
  chain length, and every stat in `PER_STEP_STATS` may be a per-step table.
- **Juice:** components in `Combat/Juice/Components` listen to `WeaponInstance` events.
  `JuiceDirector` owns screen shake, hit-stop (`Frozen` signal), sounds and merged damage numbers.
  `Juice/Effects` holds the flash and death pop that other code reuses. Gun juice: `MuzzleFlash`,
  `Recoil` (moves the hand weld on each client), `ImpactBurst` (at `hit.Contact`) and `BarrelSpin`.
  One hit per target per attack (or per frame, for a gun) carries `Count`, the pellets in it.
- **Server checks (`WeaponValidator`):**
  - Every attack is a shot: it checks replays, the equipped weapon, `EQUIP_DELAY`, the chain step and
    a fire budget per player.
  - A melee swing is checked when its hit record arrives (`Accept`). A gun announces each shot as it
    fires (`Combat.Shot` → `ShotService` → `OpenShot`); its hit records come later, maybe several
    with the same Seq, and `Accept` matches them to the open shot until it expires (flight time +
    `SHOT_HIT_GRACE`).
  - `shot:Claim(target)` caps hits at `Pellets` per target and `Pellets × MaxTargets` in all.
  - Reach is the fire mode's `Reach` plus the fight's `RANGE_TOLERANCE`, measured from where the
    attacker stood when the shot was accepted.
  - `DamageMath.Compute` is the only place damage is calculated, on both client and server.
- **Contexts:** `ContextRouter` has a default context (`EncounterContext`, area fights) plus an
  override that `Set` installs while it's active (`SharedContext`, the world boss). A context
  owns targets and hits, not geometry: `GetTargets`, `GetHittable`, `TargetOf(part)` and
  `ApplyHits(intent, contacts)` (its header documents them).

### Area fights (Type 1): `EncounterService`, `AreaPresence`, `EncounterContext`, `EncounterHudController`

- **Areas:** box parts under `Workspace.Functional.Areas` (GreenFields, WetLands, SandLands), each
  with an `AreasConfig.Items[<part name>]` entry: `DisplayName`, and `Waves = { { Enemies = { { Type,
  Count } }, Boss = "EnemyType"? } }`. A wave's boss appears after the wave's enemies die, and the
  wave ends when the boss dies.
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
  unlock sinks its wall after `LOCKED_WALL.SINK_DELAY`, with a toast.
- **Lifecycle:** a fight belongs to a party and an area, at most one per party per area. Walking into
  an area starts one; after a clear you must walk out and back in. It lives while at least one party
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
- **Hit checks:** the server checks each target is alive, belongs to the attacker's party, is past
  `HittableAt`, is within the weapon's reach plus `RANGE_TOLERANCE` of where the attacker stood
  (measured to its edge), and that the shot still has a hit to claim on it (see Weapons).
- **Enemies hit back (`Combat/EnemyAttacks`, `EnemyAttacksConfig`):** each enemy's `Attacks` (by
  name) name a `Kind`, a module in `Shared.Combat.EnemyAttacks` holding both halves of that attack
  (its header documents the interface). `Common/` holds helpers kinds share and isn't a kind:
  `Melee` (server: nearest member within `Range` of the edge, still in `Range` at the hit) and
  `WindupGlow` (client: red glow through the wind-up). Kinds: `Animation` (Melee + plays the
  attack's `Animation`; `Windup` = seconds from the animation's start to its impact), `Lunge`
  (Melee + leans back, then lunges), `JumpSmash` (leaps at a member within `MaxDistance`, hits
  everyone within `Radius` of the landing spot; a ground circle fills as it lands; no glow).
  - **Shared parts:** `EncounterService.tickAttacks` does everything the kinds share. An enemy picks
    an attack that's off cooldown and whose kind's `Plan` says go (by `Weight`), stops (`Rooted`, so
    `EnemyBrain` doesn't walk it), and the `EnemyAttack` remote sends the name, times and plan to
    the party. Each tick the kind's optional `Step` can move it. At `Windup` the kind's `Hits`
    picks the victims, who take `Damage` and `Knockback` (`KnockbackService`). It walks again after
    `Recovery` and can reuse the attack after `Cooldown`.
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

### Cages (`CageService`, `CagesController`, `CagesConfig`)

- **Server:** on `EncounterService.Cleared`, every member inside gets `CAGE_COUNT` (3) cages, each
  a rolled animal and size from that area. They're saved as `PendingCages` until the pick
  (`Cages.Pick(id, index)`), which grants the animal. A new clear, or joining with cages still
  saved, opens one of them at random with a toast, so nothing is lost.
- **Client, all local:** `Cages.Dropped` builds each cage from `Assets.Cage` scaled to fit its
  animal (`FIT_MARGIN`), with the animal inside and the `StatsGui` label over it. It lines them up
  across the middle of the area, facing the player. The server sends the middle of the area's
  floor, because a player at the edge looking out would otherwise get cages behind the wall. Then
  it plays the cutscene: the camera sits `CAMERA_DISTANCE` from the cages on the player's side and
  looks up, the cages fall and bounce, the camera follows, then returns. Movement is locked
  throughout. Each cage's `OpenPrompt` (on `Assets.Cage.Bottom.
  PromptPoint`, authored in Studio) opens it: the others shrink away, the picked one pops up bigger
  and its parts burst on arcs, the animal glows, spins and flies into the player, then a toast.
  The pick is saved at once; the server grants the animal `CagesConfig.GetOpenTime()` later, as it
  reaches the player (a picked cage left unopened by leaving is granted on rejoin).
- The camera is driven through a render step at camera priority, so `JuiceDirector.Shake` still
  lands on top.

### Rewards and progress

- `PlayerProgress`: `IncomePerSecond` and `BestArea` (furthest unlocked area,
  `AreaUnlockService.GetBestArea`) size the scaled rewards and money packs.
- Reward types (`DailyRewardsConfig`): `Cash`, `CashMinutes`, `MoneyBoost`, `Pet` (optional
  `Size`), `AreaPet` (rolled from the best area, `RareOdds` boosts its rarest animals). Shared by
  daily, playtime and leave rewards.
- The Index pays Cash only. The group reward pays Cash. `EventsConfig.Events` is empty (the
  framework stays for future events).

### UI in Studio

- `HUD.Encounter`: AreaName, Status (has a UIScale), and BossBar with BossName and
  Bar{Fill, HealthText}.
- `HUD.LeftIcons.LeftIconsFrame.Party`: the button. Its icon image is blank (placeholder).
- `Main.Frames.Party`: Header{Count, X}, Members.List.MemberTemplate, Players.List.PlayerTemplate,
  Players.Empty, LeaveFrame.Leave, DisbandFrame.Disband.
- `Main.Frames.PartyInvite`: cloned from AcceptGift, with `NoBlur` and `KeepHUD` set.
- `HUD.WorldBoss`: Invite, BossBar, Leaderboard, Leave, Result.
- `Main.HurtCorners`: four red corner ImageLabels, hidden, cloned from the user's
  `Main_Backup.DangerCorners`.

## How to add things

- **Area:** add a box part in `Workspace.Functional.Areas` (bottom at ground level, `CanCollide`,
  `CanQuery` and `CanTouch` off, transparent, its front (+Z) side at the entrance) and an
  `AreasConfig.Items` entry with the same name, then add it to `AreasConfig.Order`. An area with no
  part, no waves, or no place in the order gets a warning at start.
- **Enemy or boss:** add a model to `Assets.Enemies` (anchored `PrimaryPart`, the body welded or
  jointed to it, `CanCollide` off; a rig gets an `AnimationController` with an `Animator`, not a
  Humanoid) and an `EnemiesConfig.Items` entry with its `IdleAnimation`/`WalkAnimation` and
  `Attacks`. A melee attack's `Range` must reach past its `StopDistance`. Bosses usually set
  `Radius`, a low `KnockbackTaken` and attack `Knockback`.
- **Enemy attack kind:** add a module under `Combat/EnemyAttacks` with `Plan` and `Hits` (server),
  `Draw` (client) and optionally `Step`, `Stop` and `Validate`, and its look values under
  `EnemyAttacksConfig.Kinds`. Reuse `Common/` helpers rather than copying them.
- **Weapon:** add a model to `Assets.Weapons` and a `WeaponsConfig.Items` entry, then add it to
  `WeaponsConfig.Order`. Models are built along the `Handle`'s +Y with their top toward +Z (that's
  forward and up in the hand). A gun needs a `Muzzle` attachment at the barrel tip; a spinning gun
  needs a `Barrels` part held by a Weld named `BarrelsWeld`.
- **Fire mode:** add a module under `Combat/FireModes` with `Fire(shot)` (find what was touched,
  call `shot.Report(contacts)`), `Reach(config, step)` and the `AnnouncesShots` / `AimsAtClick`
  flags (set `AnnouncesShots` when hits arrive after the attack, and give it a `FlightTime`). List
  its required fields in `WeaponsConfig`'s `REQUIRED_BY_FIRE_MODE`.
- **Juice:** add a component in `Juice/Components` and list it in the weapon's `Juice` table.

## Hooks waiting for future features

- **Tutorial:** none yet. `TutorialCompleted` stays true; the offer and auto-open gates read it.
  `ObjectiveIndicatorController` and `UIHighlightController` are kept for one.
- **Battle button:** teleports the player to their best unlocked area (`AreaUnlockService.IsUnlocked`
  along `AreasConfig.Order`).
- **More waves and spawning:** count could scale per wave by members inside when the wave spawns.
- **Still out of scope:** other fire modes (hitscan, flamethrower), ammo and reloading, boss health
  scaling.
- **World boss attacks** (Swipe, Slam in `WorldBossService`) are their own system; the user chose to
  leave them off `EnemyAttacks` for now.

## Known issues and gotchas

- **Big animal models:** with `NormalScale` 1, large models (T-Rex, Kraken, Mammoth, Elephant)
  give huge cages and base animals. Tune `NormalScale` per animal.
- **Walk speed** is `StarterPlayer.CharacterWalkSpeed` (50, what Speed 1 used to give).
- **Leftovers kept on purpose:** `StarterGui.Main_Backup` and the egg/bat backups in `ServerStorage`
  are the user's and untouched. Sounds named after eggs (`EggExplosion`, `EggCracking`) are still in
  use by cages, weapons and the world boss.
- **`MoveTo` gets cancelled:** while a weapon faces a target, `WeaponController` sets the root
  CFrame every frame, which cancels `Humanoid:MoveTo`. Keyboard and gamepad input are fine;
  click-to-move would break.
- **Balance is placeholder:** the boss takes about a minute solo. The world boss interval
  (`MIN/MAX_INTERVAL` = 5–10s) is set for testing.
- **Overlap:** the world boss leaderboard overlaps the right-side icons.
- **Guns are placeholders:** the four gun models are simple parts and their sounds reuse existing
  SFX (set in `WeaponsConfig`). Guns have no animations; the arm hangs and the gun points forward.
- **Projectiles:** they fly through walls and terrain (only targets stop them), and aim at where an
  enemy is drawn now, with no lead, so a fast enemy far away can be missed.

## Testing in Studio (MCP)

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
- If Rojo stops syncing (it quit once when whole folders were deleted), restart `rojo serve` and
  have the user press Connect in the Rojo plugin; Studio keeps running the stale scripts until then.
- A timed-out `start_stop_play` can leave the MCP plugin stuck ("Start play hasn't finished yet");
  have the user press Play themselves.
- `ProximityPrompt:InputHoldBegin()` / `InputHoldEnd()` trigger a prompt from a client execute.
- Studio API access is off, so profiles load from the template and never save. Anything that must
  survive a rejoin (like `UnlockedAreas`) can only be checked with API access on or in a live server.
- To see a client-only effect without playing it through, fire its remote from the Server window
  (`ReplicatedStorage.Shared.Packages.Net["RE/<Name>"]:FireClient(...)`).
