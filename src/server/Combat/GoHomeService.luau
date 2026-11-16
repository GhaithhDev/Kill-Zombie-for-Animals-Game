--[[
	GoHomeService

	Takes a player back to the safe zone when they step on a Go Home pad
	(GoHomePadsController shows the pads and asks). The pad of an area exists
	once the player's party has cleared that area on this run, so the request
	is only taken for a cleared area, from a living player standing at that
	area's pad (AreasConfig.GoHomePadCFrame, the same spot the client drew it
	at), at most once per COOLDOWN.

	Arriving home is what lets a run reset (AreaRunService): once every party
	member is back, the areas lock again.

	Reads from Studio: Workspace.Functional.GoHomeSpot (a part: players arrive
	above it, facing its front), else the place's first SpawnLocation.
	Tunables: AreasConfig.GO_HOME.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

--//Configs
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Services
local AreaPresence = require(ServerScriptService.Server.Combat.AreaPresence)
local AreaRunService = require(ServerScriptService.Server.Combat.AreaRunService)
local PartyService = require(ServerScriptService.Server.Party.PartyService)

local GO_HOME = AreasConfig.GO_HOME
local FLAT = Vector3.new(1, 0, 1)

local GoHomeService = {}

local home: CFrame? = nil
-- [player] = os.clock() of their last accepted request.
local lastRequestAt: { [Player]: number } = {}

local function livingRoot(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function findHome(): CFrame?
	local spot = Workspace:WaitForChild("Functional"):FindFirstChild(GO_HOME.HOME_SPOT_NAME)
	if not spot or not spot:IsA("BasePart") then
		spot = Workspace:FindFirstChildWhichIsA("SpawnLocation", true)
	end
	if spot and spot:IsA("BasePart") then
		return spot.CFrame * CFrame.new(0, GO_HOME.ARRIVE_HEIGHT, 0)
	end
	return nil
end

-- Whether the player may use the pad of `areaName` right now.
local function canGoHome(player: Player, areaName: string): boolean
	local area = AreaPresence.GetArea(areaName)
	local party = PartyService.GetParty(player)
	local root = livingRoot(player)
	if not area or not party or not root or not AreaRunService.IsCleared(party.Id, areaName) then
		return false
	end
	local pad = AreasConfig.GoHomePadCFrame(areaName, area.CFrame, area.Size)
	return ((root.Position - pad.Position) * FLAT).Magnitude <= GO_HOME.MAX_DISTANCE
end

local function onGoHome(player: Player, areaName: any)
	local destination = home
	if typeof(areaName) ~= "string" or not destination then
		return
	end
	local now = os.clock()
	if now - (lastRequestAt[player] or -math.huge) < GO_HOME.COOLDOWN or not canGoHome(player, areaName) then
		return
	end
	lastRequestAt[player] = now

	-- The safe zone can be thousands of studs away and not streamed in; ask
	-- for it first so they don't arrive into nothing. It yields, so everything
	-- is checked again after.
	local character = player.Character
	pcall(function()
		player:RequestStreamAroundAsync(destination.Position)
	end)
	if player.Parent ~= Players or player.Character ~= character or not livingRoot(player) then
		return
	end
	(character :: Model):PivotTo(destination)
end

function GoHomeService.Start()
	home = findHome()
	if not home then
		warn(`GoHomeService: no Workspace.Functional.{GO_HOME.HOME_SPOT_NAME} and no SpawnLocation, so Go Home pads do nothing`)
	end
	Net:Connect(RemoteConfig.Areas.GoHome.Name, onGoHome)
	Players.PlayerRemoving:Connect(function(player)
		lastRequestAt[player] = nil
	end)
end

return GoHomeService
