--[[
	FallRescueService

	A player who falls off the map is put back on the last ground they stood
	on, instead of dying in the void. Dying in a stage would end the fight for
	them, and a solo death resets the run, so a slip off an edge shouldn't cost
	that.

	Every CHECK_INTERVAL the server probes straight down under each living
	character: ground close below (anything collidable, characters ignored) is
	remembered as their last safe spot. A root that sinks FALL_OUT_DEPTH below
	WorldConfig.GroundHeight is moved back to that spot (or home, at
	Workspace.Functional.GoHomeSpot, if none was seen) through CharacterMover,
	anchored briefly so it lands on streamed-in floor, behind a black circle
	transition so the snap back isn't seen. The world boss arena sits
	high above the map and is sealed, so it never trips this.

	Tunables: FallRescueConfig. (The fall-out check comes from Throw Food for
	Animals' ZoneTrackerService, which sends players home instead.)
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

--//Configs
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local FallRescueConfig = require(ReplicatedStorage.Shared.Configs.FallRescueConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local WorldConfig = require(ReplicatedStorage.Shared.Configs.WorldConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Modules
local WorldFilter = require(ReplicatedStorage.Shared.Combat.WorldFilter)

--//Services
local CharacterMover = require(ServerScriptService.Server.World.CharacterMover)

local FallRescueService = {}

-- [player] = where their root last was while standing on solid ground.
local lastSafe: { [Player]: Vector3 } = {}
-- [player] = os.clock() of their last rescue, so one fall is one rescue.
local lastRescueAt: { [Player]: number } = {}

local probeParams = RaycastParams.new()
probeParams.FilterType = Enum.RaycastFilterType.Exclude
probeParams.RespectCanCollide = true

local function homeSpot(): CFrame?
	local functional = Workspace:FindFirstChild("Functional")
	local spot = functional and functional:FindFirstChild(AreasConfig.GO_HOME.HOME_SPOT_NAME)
	if spot and spot:IsA("BasePart") then
		return spot.CFrame * CFrame.new(0, AreasConfig.GO_HOME.ARRIVE_HEIGHT, 0)
	end
	return nil
end

local function isOnGround(root: BasePart): boolean
	probeParams.FilterDescendantsInstances = WorldFilter.Characters({})
	return Workspace:Raycast(root.Position, Vector3.new(0, -FallRescueConfig.GROUND_PROBE, 0), probeParams) ~= nil
end

local function rescue(player: Player)
	local now = os.clock()
	if now - (lastRescueAt[player] or -math.huge) < FallRescueConfig.COOLDOWN then
		return
	end
	lastRescueAt[player] = now

	local safe = lastSafe[player]
	local destination = if safe then CFrame.new(safe + Vector3.new(0, FallRescueConfig.ARRIVE_LIFT, 0)) else homeSpot()
	if not destination then
		return
	end
	-- The screen closes first, so the snap back happens out of sight.
	Net:RemoteEvent(RemoteConfig.UIEffects.CircleTransition.Name)
		:FireClient(player, FallRescueConfig.TRANSITION_TIME, FallRescueConfig.TRANSITION_HOLD)
	task.delay(FallRescueConfig.TRANSITION_TIME, CharacterMover.Move, player, destination, FallRescueConfig.ANCHOR_TIME)
end

local function check()
	local floor = WorldConfig.GroundHeight - FallRescueConfig.FALL_OUT_DEPTH
	for _, player in Players:GetPlayers() do
		local root = CharacterMover.LivingRoot(player)
		if not root or root.Anchored then
			continue -- dead, or held in place by a warp, cutscene or rescue
		end
		if root.Position.Y < floor then
			rescue(player)
		elseif isOnGround(root) then
			lastSafe[player] = root.Position
		end
	end
end

function FallRescueService.Start()
	Players.PlayerRemoving:Connect(function(player)
		lastSafe[player] = nil
		lastRescueAt[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(FallRescueConfig.CHECK_INTERVAL)
			check()
		end
	end)
end

return FallRescueService
