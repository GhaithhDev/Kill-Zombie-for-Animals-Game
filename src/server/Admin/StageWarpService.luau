--[[
	StageWarpService

	The stage warp, a test tool: a player picks a stage in Main.Frames.StageWarp
	(StageWarpController, opened from the admin panel) and starts a run there.
	Honoured only in Studio or for a whitelisted admin (StageWarpConfig.IsAllowed).

	A warp:
	  1. streams the stage's box in for the player (it can be thousands of
	     studs from the hub), which yields, so everything is checked again;
	  2. starts a new run for the whole party (AreaRunService.SetClearedQuietly
	     with replace): the old run ends like a reset, without its toast, so
	     its fights end and its unopened cages open, and the new one holds
	     exactly the stages before the pick as cleared, so it and every wall
	     before it are open and it is not cleared itself. Teammates out in a
	     later stage find it locked again;
	  3. moves the character into the box near its entrance, root anchored for
	     ANCHOR_TIME so it can't fall through floor the client hasn't drawn yet.
	     The server's PivotTo moves the root at once, so the run never sees
	     the player home in the hub meanwhile.
	AreaPresence then sees them inside and the fight starts as if they walked in.

	Reads from Studio: Workspace.Functional.Areas.<stage> (through AreaPresence).
	Tunables: StageWarpConfig.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local StageWarpConfig = require(ReplicatedStorage.Shared.Configs.StageWarpConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Modules
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Services
local AreaPresence = require(ServerScriptService.Server.Combat.AreaPresence)
local AreaRunService = require(ServerScriptService.Server.Combat.AreaRunService)
local PartyService = require(ServerScriptService.Server.Party.PartyService)
local CharacterMover = require(ServerScriptService.Server.World.CharacterMover)

local TEXT = StageWarpConfig.TEXT
-- Set by WorldBossService while a player is in the sealed arena.
local IN_WORLD_BOSS_ATTRIBUTE = "InWorldBoss"

local StageWarpService = {}

-- [player] = os.clock() of their last warp that got past the checks.
local lastWarpAt: { [Player]: number } = {}
-- Players mid-warp (streaming in, or anchored on arrival).
local warping: { [Player]: true } = {}

local function livingRoot(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root
	end
	return nil
end

-- Every stage before `areaName` in AreasConfig.Order.
local function stagesBefore(areaName: string): { [string]: true }
	local cleared = {}
	for _, stage in AreasConfig.Order do
		if stage == areaName then
			break
		end
		cleared[stage] = true
	end
	return cleared
end

-- Where the character lands: ENTRY_INSET in from the box's front (+Z) face,
-- ARRIVE_HEIGHT over its bottom, facing into the stage.
local function arrivalOf(boxCFrame: CFrame, boxSize: Vector3): CFrame
	local offset = Vector3.new(
		0,
		-boxSize.Y / 2 + StageWarpConfig.ARRIVE_HEIGHT,
		boxSize.Z / 2 - math.min(StageWarpConfig.ENTRY_INSET, boxSize.Z / 2)
	)
	local position = boxCFrame:PointToWorldSpace(offset)
	-- A box's LookVector is its -Z: from the entrance into the stage.
	local inward = boxCFrame.LookVector * Vector3.new(1, 0, 1)
	return CFrame.lookAt(position, position + inward)
end

-- Where a stage's arrival is (its entrance, facing in), for anything else
-- that drops a player into a stage (the admin panel's Teleport). Nil for a
-- stage with no box.
function StageWarpService.ArrivalOf(areaName: string): CFrame?
	local area = AreaPresence.GetArea(areaName)
	return area and arrivalOf(area.CFrame, area.Size)
end

-- The reason `player` can't warp to `areaName` now, or nil.
local function refusal(player: Player, areaName: string): string?
	if not StageWarpConfig.IsAllowed(player) then
		return TEXT.REFUSED
	end
	if warping[player] or os.clock() - (lastWarpAt[player] or -math.huge) < StageWarpConfig.COOLDOWN then
		return TEXT.BUSY
	end
	if player:GetAttribute(IN_WORLD_BOSS_ATTRIBUTE) then
		return TEXT.IN_WORLD_BOSS
	end
	if not AreaPresence.GetArea(areaName) then
		return TEXT.NO_STAGE
	end
	return nil
end

-- Moves the living character to `destination`, anchored for ANCHOR_TIME.
local function land(player: Player, character: Model, destination: CFrame)
	CharacterMover.Land(player, character, destination, StageWarpConfig.ANCHOR_TIME)
	task.delay(StageWarpConfig.ANCHOR_TIME, function()
		warping[player] = nil
	end)
end

local function onWarp(player: Player, areaName: any)
	if typeof(areaName) ~= "string" or not AreasConfig.Items[areaName] then
		return
	end
	local reason = refusal(player, areaName)
	if reason then
		Notify.Send(player, "error", reason)
		return
	end
	local area = AreaPresence.GetArea(areaName)
	local character = player.Character
	if not area or not character or not livingRoot(player) then
		return
	end
	lastWarpAt[player] = os.clock()
	warping[player] = true

	local destination = arrivalOf(area.CFrame, area.Size)
	CharacterMover.StreamTo(player, destination.Position)

	-- Streaming yields: the player may have left, died, joined another party
	-- or the world boss.
	local party = PartyService.GetParty(player)
	local root = livingRoot(player)
	if player.Parent ~= Players or player.Character ~= character or not root or not party
		or player:GetAttribute(IN_WORLD_BOSS_ATTRIBUTE)
	then
		warping[player] = nil
		return
	end
	AreaRunService.SetClearedQuietly(party.Id, stagesBefore(areaName), true)
	land(player, character, destination)
	Notify.Send(player, "success", (TEXT.DONE:gsub("{stage}", AreasConfig.Items[areaName].DisplayName)))
end

function StageWarpService.Start()
	Net:Connect(RemoteConfig.Admin.WarpToStage.Name, onWarp)
	Players.PlayerRemoving:Connect(function(player)
		lastWarpAt[player] = nil
		warping[player] = nil
	end)
end

return StageWarpService
