local EnemiesConfig = {}

export type Enemy = {
	-- Shown on the HUD for bosses.
	Name: string,
	-- Model name under ReplicatedStorage.Shared.Assets.Enemies. The model needs
	-- an anchored PrimaryPart the rest of the body is welded to.
	Model: string,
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
}

EnemiesConfig.Items = {
	TestZombie = {
		Name = "Zombie",
		Model = "TestZombie",
		MaxHealth = 100,
		WalkSpeed = 9,
		StopDistance = 3.5,
		Separation = 3,
	},
	TestZombieBoss = {
		Name = "Zombie Brute",
		Model = "TestZombieBoss",
		MaxHealth = 900,
		WalkSpeed = 7,
		StopDistance = 3,
		Separation = 6,
		Radius = 2.5,
		KnockbackTaken = 0.15,
	},
} :: { [string]: Enemy }

return EnemiesConfig
