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

-- Where the player lands in the stage's box: studs in from its front (+Z,
-- entrance) face, on its middle line, facing into the stage (-Z). Far enough
-- in that a boss's knockback doesn't throw them back over the entrance into
-- the stage before (and onto its Go Home pad).
StageWarpConfig.ENTRY_INSET = 35

-- Studs above the box's bottom (ground level) the character's pivot lands.
StageWarpConfig.ARRIVE_HEIGHT = 4

-- Seconds the character's root stays anchored after landing, so the client
-- has the floor before it can fall.
StageWarpConfig.ANCHOR_TIME = 1.5

-- Seconds between two warps by the same player.
StageWarpConfig.COOLDOWN = 2

-- Whether `player` may warp: in Studio, or on AdminConfig's whitelist.
function StageWarpConfig.IsAllowed(player: Player): boolean
	return RunService:IsStudio() or AdminConfig.IsWhitelisted(player)
end

return StageWarpConfig
