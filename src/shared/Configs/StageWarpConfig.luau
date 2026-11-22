--[[
	StageWarpConfig

	Tunables for the stage warp, a test tool (StageWarpService,
	StageWarpController): the admin panel's "Warp to Stage" row opens
	Main.Frames.StageWarp, a list of every stage in AreasConfig.Order, and
	picking one starts a new run there for the whole party: the old run ends
	(its fights too), every stage before the pick counts as cleared, and the
	player is moved into its box, where the fight starts as if they had
	walked in.

	It only works in Studio, or for a player on AdminConfig's whitelist (the
	whitelist itself, not the panel's "everyone while it's off"), checked the
	same way on the server and the client (IsAllowed).
]]

--//Services
local RunService = game:GetService("RunService")

--//Configs
local AdminConfig = require(script.Parent.AdminConfig)

local StageWarpConfig = {}

-- The admin panel row that opens the warp list. Its OpensFrame attribute
-- (set in Studio) names the Main.Frames popup; the row is hidden for a
-- player who may not warp.
StageWarpConfig.ADMIN_ROW_NAME = "WarpToStage"

-- Text on each row of the list. {boss} is the boss's EnemiesConfig Name.
StageWarpConfig.TEXT = {
	BOSS_HINT = "Boss: {boss}",
	WAVE_HINT = "Zombie wave",
	BUTTON = "GO",
	REFUSED = "Stage warp is Studio and admin only.",
	BUSY = "Already warping, wait a moment.",
	NO_STAGE = "That stage has no box in Workspace.Functional.Areas.",
	IN_WORLD_BOSS = "Leave the world boss first.",
	DONE = "Warped to {stage}. Your party's run starts here.",
}

-- Where the player lands, and for how long they're held anchored, is
-- AreasConfig.STAGE_ENTRY, shared with the Battle button.

-- Seconds between two warps by the same player.
StageWarpConfig.COOLDOWN = 2

-- Whether `player` may warp: in Studio, or on AdminConfig's whitelist.
function StageWarpConfig.IsAllowed(player: Player): boolean
	return RunService:IsStudio() or AdminConfig.IsWhitelisted(player)
end

return StageWarpConfig
