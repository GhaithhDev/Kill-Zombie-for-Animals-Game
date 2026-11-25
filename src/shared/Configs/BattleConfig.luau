--[[
	BattleConfig

	Tunables for biome checkpoints and the Battle button (BattleService,
	BattleController). In the hub, HUD.BattleBar.Battle starts a run at the player's
	best biome in one press, and the gear beside it (HUD.BattleBar.BattleBiomes) opens
	Main.Frames.Battle, a side bar with a row per biome.
	A biome is open once the player has ever reached its first stage (by
	beating the boss before it; AreasConfig.IsCheckpointOpen). The party
	leader picks one, and with every member home in the safe zone the party's
	run starts at that biome's first stage, every stage before it counted as
	cleared, everyone moved to its entrance.

	Where they land is AreasConfig.STAGE_ENTRY.
]]

local BattleConfig = {}

-- Seconds between two Battle starts by the same party leader.
BattleConfig.COOLDOWN = 3

-- Seconds each member's root stays anchored after landing at the biome's
-- entrance. 0: they can move at once. BattleService has already streamed
-- every landing spot in before moving anyone, so the floor is there; the
-- stage warp and admin teleports keep AreasConfig.STAGE_ENTRY.ANCHOR_TIME.
BattleConfig.LAND_ANCHOR_TIME = 0

-- Text on the panel and in toasts. {biome} is a biome's display name, {boss}
-- a boss's name, {name} a player's display name.
BattleConfig.TEXT = {
	BUTTON = "GO",
	LOCKED_BUTTON = "LOCKED",
	BOSS_HINT = "Boss: {boss}",
	LOCKED_HINT = "Beat {boss} to unlock",
	NOT_LEADER = "Only your party leader can pick where to battle.",
	NOT_HOME = "Everyone in your party must be home first.",
	MEMBER_LOCKED = "{name} hasn't reached {biome} yet.",
	LOCKED = "You haven't reached {biome} yet.",
	BUSY = "Wait a moment before starting another battle.",
	IN_WORLD_BOSS = "Leave the world boss first.",
	DONE = "To battle: {biome}!",
	-- The Battle button's second line: the biome one press starts at.
	BUTTON_BIOME = "{biome}",
	-- ... once a new checkpoint opens, until the button is pressed.
	BUTTON_NEW = "NEW: {biome}!",
}

-- Plays when a new checkpoint opens (a biome boss beaten).
BattleConfig.NEW_CHECKPOINT_SOUND = "Levelup"

-- HUD.BattleBar stays this far above the hotbar's top edge. The hotbar sizes
-- its slots from the viewport (Satchel), so on short phone screens it grows
-- taller than the room under the bar's authored position; the bar moves up to
-- clear it there and keeps its authored spot wherever there's already room.
BattleConfig.HOTBAR_CLEARANCE = {
	SHARE = 0.15, -- of the hotbar's height
	MIN = 6, -- pixels
}

return BattleConfig
