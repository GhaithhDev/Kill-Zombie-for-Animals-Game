local EnemiesConfig = {}

export type Enemy = {
	-- Model name under ReplicatedStorage.Shared.Assets.Enemies. The model needs
	-- an anchored PrimaryPart the rest of the body is welded to.
	Model: string,
	MaxHealth: number,
	WalkSpeed: number,
	-- Stops walking once this close to the player.
	StopDistance: number,
	-- Pushes away from other enemies closer than this, so a group spreads out.
	Separation: number,
}

EnemiesConfig.Items = {
	TestZombie = {
		Model = "TestZombie",
		MaxHealth = 100,
		WalkSpeed = 9,
		StopDistance = 3.5,
		Separation = 3,
	},
} :: { [string]: Enemy }

return EnemiesConfig
