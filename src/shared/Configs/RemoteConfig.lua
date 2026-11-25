return {
	Notifications = {
		Notify = { Name = "Notify", Type = "Event" },
		Confetti = { Name = "Conffeti", Type = "Event"},
		ClaimShowcase = { Name = "ClaimShowcase", Type = "Event" }, -- Server to client (kind: ClaimShowcaseConfig.Kinds, value: amount or animal name, size?)
	},

	Monetization = {
		ShowPurchaseLoading = { Name = "ShowPurchaseLoading", Type = "Event" },
	},

	Analytics = {
		-- Client to server, once a session (device: AnalyticsConfig.DEVICES):
		-- what the player plays on, for the per-device funnels.
		Device = { Name = "AnalyticsDevice", Type = "Event" },
	},

	Tutorial = {
		CutsceneFinished = { Name = "TutorialCutsceneFinished", Type = "Event" }, -- Client to server, played through or skipped
		GetProgress = { Name = "TutorialGetProgress", Type = "Function" }, -- Client to server, no arguments; returns { Completed, Done = { [stepId] = boolean } }
		Progress = { Name = "TutorialProgress", Type = "Event" }, -- Server to client, the same table after every change
	},

	GroupRewards = {
		GetStatus = { Name = "GetStatus", Type = "Function" },
		-- Function (not Event) so the client can await completion before
		-- refreshing status.
		ClaimReward = { Name = "ClaimReward", Type = "Function" },
	},

	Animations = {
		PlayAnimation = { Name = "PlayAnimation", Type = "Event" },
		StopAnimation = { Name = "StopAnimation", Type = "Event" },
		ResumeAnimation = { Name = "ResumeAnimation", Type = "Event" },
		AdjustAnimationSpeed = { Name = "AdjustAnimationSpeed", Type = "Event" }, -- Server to all clients (character, animationName, speed)
	},

	UIEffects = {
		FlashScreen = { Name = "FlashScreen", Type = "Event" }, -- Server to client (mode: "White" | "Green" | "Red", overrideFadeTime: number?)
		CircleTransition = { Name = "CircleTransition", Type = "Event" }, -- Server to client (duration: number, hold: number)
	},

	Sounds = {
		PlayLocalSound = { Name = "PlayLocalSound", Type = "Event" }, -- Server to client (sfxName: child of SoundService.SFX)
	},

	Inventory = {
		SwitchCategory = { Name = "SwitchCategory", Type = "Event" },
		GetInventoryStatus = { Name = "GetInventoryStatus", Type = "Function" },
		-- BuyWithCash/EquipItem are Functions (not Events) so the client can
		-- await server completion before refreshing status - an Event fired
		-- right before a status refresh isn't guaranteed to have finished
		-- processing yet.
		BuyWithCash = { Name = "BuyWithCash", Type = "Function" },
		RequestRobuxPurchase = { Name = "RequestRobuxPurchase", Type = "Event" },
		EquipItem = { Name = "EquipItem", Type = "Function" },

		SellSelected = { Name = "SellSelected", Type = "Function" }, -- (itemIds: {string}) -> boolean
	},

	Animals = {
		PlaceAnimal = { Name = "PlaceAnimal", Type = "Event" }, -- Client to server
		EquipAnimal = { Name = "EquipAnimal", Type = "Event" }, -- Client to server (animalId)
		UnequipAnimal = { Name = "UnequipAnimal", Type = "Event" }, -- Client to server (animalId)
		EquipBestAnimals = { Name = "EquipBestAnimals", Type = "Event" }, -- Client to server
		UnequipAllAnimals = { Name = "UnequipAllAnimals", Type = "Event" }, -- Client to server
	},

	Base = {
		RequestUpgrade = { Name = "RequestBaseUpgrade", Type = "Event" }, -- Client to server
	},

	Shop = {
		RequestGamePassPurchase = { Name = "RequestGamePassPurchase", Type = "Event" },
		-- Function (not Event) so the client can await the answer before
		-- marking Gamepass tiles owned - same reasoning as Inventory's
		-- GetInventoryStatus.
		GetShopStatus = { Name = "GetShopStatus", Type = "Function" },
		-- Client to server (packType "Money", index) - one remote for every
		-- pack section, the way RequestGamePassPurchase is generic over
		-- GamePasses categories.
		RequestPackPurchase = { Name = "RequestPackPurchase", Type = "Event" },
		-- Client to server: buy the next tier of a Server Boost kind
		-- (ServerBoostService decides which). Sends the kind: "Cash" or "Power".
		RequestServerBoost = { Name = "RequestServerBoost", Type = "Event" },
		-- Client to server, no args: buy the next walk speed upgrade
		-- (SpeedUpgradeService checks the cap and prompts its product).
		RequestSpeedUpgrade = { Name = "RequestSpeedUpgrade", Type = "Event" },
	},

	Admin = {
		-- Functions (not Events) so the panel can await the outcome and show
		-- it - same reasoning as Inventory.BuyWithCash above. A command may
		-- also be queued for an offline target, so "it worked" is the only
		-- signal the admin gets about where it actually landed.
		RunCommand = { Name = "AdminRunCommand", Type = "Function" }, -- (command, args) -> ok, message
		ResolveTarget = { Name = "AdminResolveTarget", Type = "Function" }, -- (name) -> resolution
		GetStatus = { Name = "AdminGetStatus", Type = "Function" }, -- () -> isAdmin
		-- Inspect / Server Info: (command, args) -> { Title, Lines } or nil, error
		GetInfo = { Name = "AdminGetInfo", Type = "Function" },
		AdminAnnouncement = { Name = "AdminAnnouncement", Type = "Event" },
		-- Client to server (areaName): the stage warp (StageWarpService), a
		-- test tool honoured in Studio or for whitelisted admins only. Every
		-- stage before areaName counts as cleared on the party's run and the
		-- player is moved into its box. The outcome comes back as a toast.
		WarpToStage = { Name = "AdminWarpToStage", Type = "Event" },
	},

	Combat = {
		-- Server to each paid player (position: Vector3, amount: number,
		-- isBoss: boolean): a kill paid them Cash (KillCash); their client
		-- flies coins from the kill to them and counts it up as they land.
		KillCash = { Name = "CombatKillCash", Type = "Event" },
		-- Client to server (records): batched hits on encounter enemies, each
		-- record { Seq, WeaponId, ChainStep, Targets = { enemyId } }. A gun's
		-- record may list an enemy more than once (pellets), and a shot's hits
		-- may come in several records with the same Seq.
		Hits = { Name = "CombatHits", Type = "Event" },
		-- Client to server ({ Seq, WeaponId, ChainStep, Direction, Seed,
		-- Landing?, Path? }): a gun fired (a fire mode with AnnouncesShots: a
		-- Projectile shot, an Explosive one with its Landing, a Stream's or a
		-- Beam's tick, a Chain bolt with its Path, the points it ran through).
		-- Sent as it fires, before any of its hits, which the server only
		-- counts against a shot announced here.
		Shot = { Name = "CombatShot", Type = "Event" },
		-- Server to the shooter's party, or the other world boss fighters
		-- ({ UserId, WeaponId, Direction, Seed, Landing?, Path? }): someone's
		-- shot, to draw.
		ShotFired = { Name = "CombatShotFired", Type = "UnreliableEvent" },
		-- Server to the attacker ({ { Seq, Id } }): hits the server didn't count.
		HitsRejected = { Name = "CombatHitsRejected", Type = "Event" },
		-- Server to party members (state): an encounter they can now see, in
		-- full. Sent again whenever it changes hands; enemies already on the
		-- client keep their models. See EncounterService for the fields.
		EncounterSync = { Name = "CombatEncounterSync", Type = "Event" },
		-- Server to party members (encounterId, { Wave, Phase }).
		EncounterPhase = { Name = "CombatEncounterPhase", Type = "Event" },
		-- Server to party members (encounterId, reason): "Cleared", "Reset" (the run ended)
		-- or "Removed" (no longer this player's party's fight).
		EncounterEnded = { Name = "CombatEncounterEnded", Type = "Event" },
		-- Server to party members (encounterId, enemies): each
		-- { Id, Type, X, Z, SpawnAt, Health, MaxHealth, IsBoss, FrozenUntil?,
		-- FrozenBy? }.
		EnemiesSpawned = { Name = "CombatEnemiesSpawned", Type = "Event" },
		-- Server to party members (encounterId, changes): each
		-- { Id, Health, MaxHealth, By (attacker UserId)?, Seq?, Damage?,
		-- Crit? (true when that hit was a critical, CritService) }.
		EnemyHealth = { Name = "CombatEnemyHealth", Type = "Event" },
		-- Server to party members (buffer): enemy positions, see EncounterSnapshot.
		EnemySnapshot = { Name = "CombatEnemySnapshot", Type = "UnreliableEvent" },
		-- Server to party members (encounterId, enemyId, attackName, startAt,
		-- landsAt, plan): the enemy started one of its attacks (EnemiesConfig
		-- Attacks) at server time startAt; its hit lands at landsAt. `plan` is
		-- what its kind decided at the start, e.g. where it will land.
		EnemyAttack = { Name = "CombatEnemyAttack", Type = "Event" },
		-- Server to party members (encounterId, enemyId, startAt, update): more
		-- of an attack's plan, decided while it runs (its kind's Step returned
		-- it), e.g. where a thrown clump will land. startAt names the attack
		-- (the EnemyAttack it belongs to).
		EnemyAttackUpdate = { Name = "CombatEnemyAttackUpdate", Type = "Event" },
		-- Server to party members (encounterId, enemyId, enemyType, attackName,
		-- startAt, landsAt, plan): the enemy died and its DeathAttack
		-- (EnemiesConfig) goes off where it fell: an exploder's blast, a
		-- puddle. The enemy is already gone; draw and judge it on its own.
		EnemyDeathAttack = { Name = "CombatEnemyDeathAttack", Type = "Event" },
		-- Client to server (encounterId, enemyId, startAt): the local player
		-- broke free of that attack's hold (a Grab, by mashing). Only about
		-- yourself; the attack's kind (Release) checks you're the one held.
		BreakFree = { Name = "CombatBreakFree", Type = "Event" },
		-- Client to server (encounterId, enemyId, startAt, hazardIndex): one of
		-- the attack that started at startAt's hazards hit this player, as their
		-- own client judged it (Shared.Combat.Hazards). Only ever about yourself.
		HazardHit = { Name = "CombatHazardHit", Type = "Event" },
		-- Server to one player (encounterId, enemyId, startAt, fromX, fromZ,
		-- force, up, stun): throw your character away from that point, for a
		-- hit of that attack the server applied itself (once per attack: skip
		-- it if your client already threw you for it).
		Knockback = { Name = "CombatKnockback", Type = "Event" },
		-- Server to one player (fromX, fromZ, force, up, stun): throw your
		-- character away from that point and stun it (KnockbackService: the
		-- world boss and the older enemy attacks that hit on the server).
		Thrown = { Name = "CombatThrown", Type = "Event" },
		-- Server to party members (encounterId, enemyId, frozenUntil, weaponId):
		-- the enemy froze (weaponId's Freeze) until server time frozenUntil,
		-- and any attack it was in the middle of is called off. It thaws on its
		-- own.
		EnemyFrozen = { Name = "CombatEnemyFrozen", Type = "Event" },
		-- Server to viewers (encounterId, enemyId, hittableAt): the enemy can't
		-- be hurt before server time hittableAt (1e15: until told again).
		-- An event fight shields its boss this way (the world boss's cages).
		EnemyHittable = { Name = "CombatEnemyHittable", Type = "Event" },
		-- Client to server (weaponId, show): the player used the special
		-- attack of the weapon in hand (SpecialAttackService). `show` is what
		-- teammates need to draw it ({ Point?, Direction?, Points?, Seed? }).
		-- A record of Hits or Shot with Strike (a strike's name) is one of the
		-- special's strikes.
		Special = { Name = "CombatSpecial", Type = "Event" },
		-- Server to the user's party, or the other world boss fighters
		-- (userId, weaponId, show): someone used a special attack, to draw.
		SpecialUsed = { Name = "CombatSpecialUsed", Type = "Event" },
		-- Server to the user (weaponId): their special didn't count (cooldown,
		-- weapon not ready); the client calls off what it started.
		SpecialRefused = { Name = "CombatSpecialRefused", Type = "Event" },
		-- Studio-only test command, client to server, no args.
		CycleWeapon = { Name = "CombatCycleWeapon", Type = "Event" },
		-- Client to server, no args, Studio only (CombatDevController's H):
		-- the bosses in the player's party's fights drop below half health.
		DevHurtBosses = { Name = "CombatDevHurtBosses", Type = "Event" },
	},

	Affordability = {
		-- Server to client (key, id): a Cash gain just made `id`, the best
		-- thing feature `key` sells, affordable - the new-item popup.
		NewAffordable = { Name = "NewAffordable", Type = "Event" },
	},

	ShopGift = {
		-- Client to server (giftId, targetUserId): buy a shop item for another
		-- player in the server (ShopGiftConfig.Items).
		Send = { Name = "ShopGiftSend", Type = "Event" },
		-- Server to client (giftId, targetUserId): the gift went through, so the
		-- picker closes.
		Sent = { Name = "ShopGiftSent", Type = "Event" },
	},

	Feedback = {
		-- Client to server (text): one message from the feedback mailbox;
		-- returns true once it's saved (FeedbackService). The toast says why not.
		Submit = { Name = "FeedbackSubmit", Type = "Function" },
	},

	-- The player's saved settings (SettingsService).
	Settings = {
		-- Server to client (settings): the player's saved settings, on join
		-- (only the ones they've changed; the rest are SettingsConfig defaults).
		Sync = { Name = "SettingsSync", Type = "Event" },
		-- Client to server (key, value): save one setting (SettingsConfig.Items).
		Set = { Name = "SettingsSet", Type = "Event" },
	},

	-- The weapon ladder (WeaponService).
	Weapons = {
		-- Client to server (weaponId) -> (ok, reason?): buy a weapon not yet
		-- owned, if the player can afford it; it's equipped at once.
		Buy = { Name = "WeaponsBuy", Type = "Function" },
		-- Client to server (weaponId): hold an owned weapon.
		Equip = { Name = "WeaponsEquip", Type = "Event" },
		-- Server to client (ownedIds, boughtId?): every weapon the player owns,
		-- on join and after each purchase (boughtId is the one just bought).
		-- The one in hand is the Player's EquippedWeapon attribute.
		Owned = { Name = "WeaponsOwned", Type = "Event" },
	},

	Party = {
		Invite = { Name = "PartyInvite", Type = "Event" }, -- Client to server (target: Player)
		-- Client to server (leader: Player, accept: boolean): answer an invite.
		Respond = { Name = "PartyRespond", Type = "Event" },
		Leave = { Name = "PartyLeave", Type = "Event" }, -- Client to server, no args
		Kick = { Name = "PartyKick", Type = "Event" }, -- Client to server (target: Player)
		Disband = { Name = "PartyDisband", Type = "Event" }, -- Client to server, no args
		-- Server to client (leader: Player, expiresAt: server time).
		InviteReceived = { Name = "PartyInviteReceived", Type = "Event" },
		-- Server to client (leader: Player): that invite can't be accepted any more.
		InviteCancelled = { Name = "PartyInviteCancelled", Type = "Event" },
		-- Server to client ({ [userId] = expiresAt }): who the local player's
		-- party has invited, for the Invite buttons.
		OutgoingInvites = { Name = "PartyOutgoingInvites", Type = "Event" },
	},

	Cages = {
		-- Server to client (id, cages: { { Animal, Size, MoneyPerSecond } },
		-- spot: Vector3?): the player cleared an area, drop these cages for
		-- them around `spot`, the middle of the area's floor.
		Dropped = { Name = "CagesDropped", Type = "Event" },
		-- Client to server (id, index): the cage they opened.
		Pick = { Name = "CagesPick", Type = "Event" },
		-- Server to client (id): those cages were opened for the player (the
		-- run ended with them unopened); take them down.
		Removed = { Name = "CagesRemoved", Type = "Event" },
		-- Server to client (id, mode, endsAt?): what happens to the cages not
		-- picked. mode "Offer": locked and for sale until server time endsAt;
		-- "Open": they open now (the offer was
		-- bought); "None": they go.
		Rest = { Name = "CagesRest", Type = "Event" },
		-- Client to server (id): buy the rest of those cages.
		BuyRest = { Name = "CagesBuyRest", Type = "Event" },
	},

	Revive = {
		-- Server to one player (endsAt, buttons): they died in an area and may
		-- revive there, or take revenge, until server time endsAt
		-- (RespawnService). buttons: { Revive?, Revenge? = "Paid" | "Free" },
		-- the ones on offer. endsAt 0: the offer is over (they chose, or it
		-- ran out), so the popup goes.
		Offer = { Name = "ReviveOffer", Type = "Event" },
		-- Client to server (choice: "Revive" | "Revenge" | "GiveUp"): the
		-- dead player's answer. Revive and Revenge open the product's
		-- purchase prompt; GiveUp respawns them at home now.
		Choose = { Name = "ReviveChoose", Type = "Event" },
	},

	Areas = {
		-- Server to client ({ { Area, CFrame, Size } }): the box of every area,
		-- sent on join so walls can go up at once (AreaRunClient).
		Boxes = { Name = "AreasBoxes", Type = "Event" },
		-- Server to client (cleared: { string }, justCleared: string?): every
		-- area the player's party has cleared on this run, sent whenever that
		-- changes (a clear, a reset, a party change). justCleared is the one
		-- cleared just now, whose wall sinks and whose pad rises with a show.
		Run = { Name = "AreasRun", Type = "Event" },
		-- Client to server (areaName): the player stepped on that cleared
		-- area's Go Home pad and asks to be taken to the safe zone.
		GoHome = { Name = "AreasGoHome", Type = "Event" },
		-- Client to server, no args, Studio only (CombatDevController's U):
		-- every stage before each boss counts as cleared on the player's run.
		DevOpenBossFights = { Name = "AreasDevOpenBossFights", Type = "Event" },
	},

	Offers = {
		-- Client to server, no args: the starter pack's or the daily deal's
		-- Buy button. The server checks the offer and prompts its product.
		BuyStarterPack = { Name = "OffersBuyStarterPack", Type = "Event" },
		BuyDailyDeal = { Name = "OffersBuyDailyDeal", Type = "Event" },
	},

	Battle = {
		-- Client to server (biomeName): the party leader picked a biome in the
		-- Battle panel; BattleService starts the party's run at its first
		-- stage if every member has reached it and is home.
		Start = { Name = "BattleStart", Type = "Event" },
	},

	WorldBoss = {
		Join = { Name = "WorldBossJoin", Type = "Event" }, -- Client to server, no args
		Leave = { Name = "WorldBossLeave", Type = "Event" }, -- Client to server, no args
		-- Client to server, no args: the Skip button. The server prompts the
		-- SkipBossWait product while the wait (Idle) is on.
		RequestSkip = { Name = "WorldBossRequestSkip", Type = "Event" },
		-- Server to everyone who fought (result, rows, earned): the fight is
		-- over. result is "Defeated" or "Escaped"; rows are { UserId, Name,
		-- Damage, Rescued, Kills, Tokens }, best first; earned is your Tokens.
		Results = { Name = "WorldBossResults", Type = "Event" },
		-- Studio-only test command, client to server, no args.
		SpawnNow = { Name = "WorldBossSpawnNow", Type = "Event" },
	},

	BossShop = {
		-- Client to server (itemId) -> (ok, message): buy a BossShopConfig item
		-- with Boss Tokens.
		Buy = { Name = "BossShopBuy", Type = "Function" },
	},

	-- The lockpicking minigame (LockpickService, LockpickController), on any
	-- lock: a rescue cage, a trapped player's cage.
	Lockpick = {
		-- Server to the picker (sessionId, kind, seed, startedAt, progress): a
		-- session began on a lock of that LockpickConfig kind; the rounds
		-- follow from the seed (Shared.Combat.Lockpick).
		Started = { Name = "LockpickStarted", Type = "Event" },
		-- Client to server (sessionId, pressedAt: server time): the arrow was
		-- stopped then.
		Press = { Name = "LockpickPress", Type = "Event" },
		-- Server to the picker (sessionId, outcome, progress, pressedAt,
		-- nextIndex, nextStart, nextStartAngle): the server's judgement of a
		-- press and the round after it, which settle the client's guess.
		Judged = { Name = "LockpickJudged", Type = "Event" },
		-- Client to server (sessionId): the picker gave up.
		Cancel = { Name = "LockpickCancel", Type = "Event" },
		-- Server to the picker (sessionId, reason: "Unlocked" | "Cancelled" |
		-- "Gone"): the session is over.
		Ended = { Name = "LockpickEnded", Type = "Event" },
	},

	AnimalIndex = {
		-- Function so the client can await the result before building the
		-- panel - same reasoning as GroupRewards.GetStatus (named
		-- GetIndexStatus here since "GetStatus" is already taken there).
		GetStatus = { Name = "GetIndexStatus", Type = "Function" },
		-- Function (animalName) -> boolean success, so the client can
		-- await the claim before refreshing the reward button.
		ClaimAnimalReward = { Name = "ClaimAnimalReward", Type = "Function" },
		-- Function () -> number claimed, so the client can await the payout
		-- before refreshing - same reasoning as ClaimAnimalReward.
		ClaimAllAnimalRewards = { Name = "ClaimAllAnimalRewards", Type = "Function" },
	},

	FreeGifts = {
		GetStatus = { Name = "FreeGiftsGetStatus", Type = "Function" },
		-- Function (tierIndex) -> { Entry, Reward, Label }?, nil when refused, so
		-- the panel can play the spin strip onto the entry the server picked.
		Spin = { Name = "FreeGiftsSpin", Type = "Function" },
	},

	Mount = {
		Mount = { Name = "MountAnimal", Type = "Event" }, -- Client to server (animalId)
		Dismount = { Name = "DismountAnimal", Type = "Event" }, -- Client to server
	},

	Fuse = {
		-- Function ({ animalId }) -> { AnimalName, Size }?, nil when the server
		-- refused (and toasted why), so the panel can play the reveal.
		FusePets = { Name = "FusePets", Type = "Function" },
	},

	Camera = {
		-- Server to client, no arguments: the server just moved this player's
		-- character somewhere far (CharacterMover), so swing the camera round
		-- behind it (CameraRecenterController).
		Recenter = { Name = "CameraRecenter", Type = "Event" },
	},

	OfflineEarnings = {
		-- Function () -> { Cash, Seconds }?, nil when there's nothing to claim.
		GetStatus = { Name = "GetOfflineEarningsStatus", Type = "Function" },
		-- Function () -> boolean success, so the popup can wait for the payout
		-- before closing.
		Claim = { Name = "ClaimOfflineEarnings", Type = "Function" },
		-- Client to server, no arguments: buy the boosted claim
		-- (OfflineEarningsConfig.BOOST); free in Studio while its product is 0.
		Boost = { Name = "BoostOfflineEarnings", Type = "Event" },
		-- Server to client, no arguments: the boosted claim was paid, so the
		-- popup closes.
		Boosted = { Name = "OfflineEarningsBoosted", Type = "Event" },
	},

	DailyRewards = {
		-- Function so the client can await the state before rendering the cards.
		GetStatus = { Name = "GetDailyRewardsStatus", Type = "Function" },
		-- Function (day) -> boolean success, so the client can await the claim
		-- before refreshing - same reasoning as AnimalIndex.ClaimAnimalReward.
		Claim = { Name = "ClaimDailyReward", Type = "Function" },
	},

	PlaytimeRewards = {
		GetStatus = { Name = "GetPlaytimeRewardsStatus", Type = "Function" },
		-- Function (tierIndex) -> boolean success
		Claim = { Name = "ClaimPlaytimeReward", Type = "Function" },
	},

	LeaveReward = {
		-- Client to server (no args): "the player just came back from the Roblox
		-- menu". Function, because the reply is the offer itself - nil when the
		-- server refuses (tutorial unfinished, session too short, already offered)
		-- and the client then shows nothing. Eligibility is never the client's to
		-- decide; it only reports the menu event.
		Request = { Name = "RequestLeaveReward", Type = "Function" },
		-- Function (no args) -> boolean success, so the popup can wait for the
		-- grant before closing itself.
		Claim = { Name = "ClaimLeaveReward", Type = "Function" },
	},

	Gifting = {
		SendGiftRequest = { Name = "SendGiftRequest", Type = "Event" }, -- Client to server ({ TargetPlayer })
		AcceptGiftRequest = { Name = "AcceptGiftRequest", Type = "Event" }, -- Client to server
		DeclineGiftRequest = { Name = "DeclineGiftRequest", Type = "Event" }, -- Client to server
		OnGiftReceived = { Name = "OnGiftReceived", Type = "Event" }, -- Server to client (senderPlayer, itemName)
		-- Server to client - the pending offer is gone (timed out, sender left,
		-- sender no longer holds it), so close the accept prompt.
		OnGiftCancelled = { Name = "OnGiftCancelled", Type = "Event" },
	},
}
