# Kill Zombies for Animals

An incremental Roblox simulator built on a copy of the Steal an Egg template. Players kill
zombies in areas to win animals. Rojo serves this repo to the Studio place "Kill Zombie for
Animals". Simplicity and satisfying juice come first.

## Working rules

- Leave changes uncommitted unless asked.
- Tunables (sounds, shakes, timings, text, sizes) go in `src/shared/Configs`, never as constants in
  controllers or services.
- UI is built in Studio (through the Studio MCP) and lives in StarterGui. Scripts only reference it,
  through `UIRef.Await({ "HUD", ... })` or `UIRef.Await({ "Main", "Frames" })`. A list of variable
  length clones a hidden template that was authored in Studio, e.g. `RowTemplate` or `MemberTemplate`.
- Rojo syncs code only. Studio assets (UI, models in `ReplicatedStorage.Shared.Assets`, parts under
  `Workspace.Functional`) exist only in the place file, which must be saved in Studio.
- Don't touch the bat feature (`BatsService`, `BatsConfig` and anything around them). It will be
  removed separately.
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
  hides, and can't attack, while any Tool is held.
- **Targeting:** auto-attack sticks to the nearest enemy (`Targeter`, which measures to the enemy's
  edge using its `Radius`). Manual input shares the same cooldown.
- **Attack order:**
  1. `CanFire` hook
  2. `AdvanceChain`
  3. `Swing` event and animation
  4. after `HitTime`: `FireModes/<FireMode>.Build` (only `Melee` exists)
  5. `ModifyIntent`
  6. `Fired`
  7. `ContextRouter.ResolveAttack`
  8. `HitPredicted` / `HitConfirmed` / `Kill` / `Landed`
  9. `SwingEnd`
- **Chains:** `ChainAttack = true` (only the Katana chains). `SwingAnimations` sets the chain length,
  and every stat in `PER_STEP_STATS` may be a per-step table.
- **Juice:** components in `Combat/Juice/Components` listen to `WeaponInstance` events.
  `JuiceDirector` owns screen shake, hit-stop (`Frozen` signal), sounds and merged damage numbers.
  `Juice/Effects` holds the flash and death pop that other code reuses.
- **Server checks:** `WeaponValidator.Accept(player, record)`, which every fight type uses, checks
  replays, the equipped weapon, `EQUIP_DELAY`, the chain step and a fire budget per player.
  `DamageMath.Compute` is the only place damage is calculated, on both client and server.
- **Contexts:** `ContextRouter` has a default context (`EncounterContext`, area fights) plus an
  override that `Set` installs while it's active (`SharedContext`, the world boss).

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
  `HittableAt`, and is within the swing's reach plus `RANGE_TOLERANCE`, measured to its edge.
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

### UI in Studio

- `HUD.Encounter`: AreaName, Status (has a UIScale), and BossBar with BossName and
  Bar{Fill, HealthText}.
- `HUD.LeftIcons.LeftIconsFrame.Party`: the button. Its icon image is blank (placeholder).
- `Main.Frames.Party`: Header{Count, X}, Members.List.MemberTemplate, Players.List.PlayerTemplate,
  Players.Empty, LeaveFrame.Leave, DisbandFrame.Disband.
- `Main.Frames.PartyInvite`: cloned from AcceptGift, with `NoBlur` and `KeepHUD` set.
- `HUD.WorldBoss`: Invite, BossBar, Leaderboard, Leave, Result.

## How to add things

- **Area:** add a box part in `Workspace.Functional.Areas` (bottom at ground level, `CanCollide`,
  `CanQuery` and `CanTouch` off, transparent, its front (+Z) side at the entrance) and an
  `AreasConfig.Items` entry with the same name, then add it to `AreasConfig.Order`. An area with no
  part, no waves, or no place in the order gets a warning at start.
- **Enemy or boss:** add a model to `Assets.Enemies` (anchored `PrimaryPart` with the body welded to
  it, `CanCollide` off) and an `EnemiesConfig.Items` entry. Bosses usually set `Radius` and a low
  `KnockbackTaken`.
- **Weapon:** add a model to `Assets.Weapons` and a `WeaponsConfig.Items` entry, then add it to
  `WeaponsConfig.Order`.
- **Fire mode:** add a module under `Combat/FireModes` whose `Build` returns a query (`CFrame` and
  `Size`), and give `EncounterService`'s hit check a matching reach rule.
- **Juice:** add a component in `Juice/Components` and list it in the weapon's `Juice` table.

## Hooks waiting for future features

- **Cages and rewards:** connect to `EncounterService.Cleared(areaName, players)`. Each player who
  was inside gets their own local 3-cage reward, even one who arrived at the very end. Unlocking
  the next area already happens on clear and stays there.
- **Battle button:** teleports the player to their best unlocked area (`AreaUnlockService.IsUnlocked`
  along `AreasConfig.Order`).
- **Zombie attacks on players:** not built. They belong on the server, in `EncounterService`'s tick.
- **More waves and spawning:** count could scale per wave by members inside when the wave spawns.
- **Still out of scope:** other fire modes (hitscan, projectile, flamethrower), boss health scaling.

## Known issues and gotchas

- **Night event conflicts with area fights:** Steal an Egg's `NestResetService` teleports every
  player out of the animal areas and raises a barrier, which ends everyone's area fights. Not
  resolved yet; ask the user before changing it.
- **`MoveTo` gets cancelled:** while a weapon faces a target, `WeaponController` sets the root
  CFrame every frame, which cancels `Humanoid:MoveTo`. Keyboard and gamepad input are fine;
  click-to-move would break.
- **Balance is placeholder:** the boss takes about a minute solo. The world boss interval
  (`MIN/MAX_INTERVAL` = 5–10s) is set for testing.
- **Overlap:** the world boss leaderboard overlaps the right-side icons.

## Testing in Studio (MCP)

- For 2 players: Test tab, Clients and Servers set to 2, Start. `list_roblox_studios` then shows a
  server window and one window per player, each controllable with `execute_luau` (Client or Server)
  and `user_mouse_input` using `instance_path`.
- Move characters with `character:PivotTo(...)` on their own client.
- Equip a Tool from the Backpack to stop a player attacking while you watch health.
- Requiring a service from the MCP returns a separate copy of the module, not the running one.
  Observe by listening to remotes in each window instead (keep logs in `_G`).
- The night event (see Known issues) can disrupt test runs.
- Studio API access is off, so profiles load from the template and never save. Anything that must
  survive a rejoin (like `UnlockedAreas`) can only be checked with API access on or in a live server.
- To see a client-only effect without playing it through, fire its remote from the Server window
  (`ReplicatedStorage.Shared.Packages.Net["RE/<Name>"]:FireClient(...)`).
