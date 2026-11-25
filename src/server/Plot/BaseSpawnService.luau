--!strict
--[[
	BaseSpawnService

	Owns where a character the player spawns at home lands: in their own base
	(PlotConfig.SPAWN), between its middle and its pen door, facing the door,
	instead of the hub's middle (Workspace.SpawnLocation, which stays as the
	place Roblox drops the character first, and the fallback).

	While the guided first run's current step has a SpawnAt part (the first
	fight's TutorialSpawn), TutorialService.SpawnDestination says so and the
	character goes there instead. Asking it here, rather than both services
	moving the character, means only one move ever happens.

	A character that isn't home when it's placed is left alone: a paid revive
	(RespawnService) spawns it and moves it back where it fell, held away from
	home meanwhile (AreaRunService.HoldAway).
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local PlotConfig = require(ReplicatedStorage.Shared.Configs.PlotConfig)

--//Services
local CharacterMover = require(ServerScriptService.Server.World.CharacterMover)
local DataManager = require(ServerScriptService.Server.Data.Manager)

local SPAWN = PlotConfig.SPAWN

local BaseSpawnService = {}

local services: any = nil

local function waitForPlot(player: Player): Instance?
	local giveUpAt = os.clock() + SPAWN.PLOT_WAIT
	repeat
		local plotFolder = services.PlotAssignment.GetOwnedPlotFolder(player)
		local base = plotFolder and plotFolder:FindFirstChildWhichIsA("Model")
		if base then
			return base
		end
		task.wait(0.25)
	until player.Parent ~= Players or os.clock() >= giveUpAt
	return nil
end

-- Where a character lands in `base`: TOWARD_DOOR of the way from its root to
-- its pen door, LIFT over the root, facing the door.
local function baseCFrame(base: Model): CFrame?
	local root = base.PrimaryPart or base:FindFirstChild("Root")
	if not root or not root:IsA("BasePart") then
		return nil
	end
	local middle = root.Position
	local door = base:FindFirstChild("PenDoor")
	local doorPosition = if door and door:IsA("Model")
		then door:GetPivot().Position
		elseif door and door:IsA("BasePart") then door.Position
		else nil
	local flat = if doorPosition then (doorPosition - middle) * Vector3.new(1, 0, 1) else Vector3.zero
	local position = middle + flat * SPAWN.TOWARD_DOOR + Vector3.new(0, SPAWN.LIFT, 0)
	if flat.Magnitude < 1e-3 then
		local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
		return if look.Magnitude > 1e-3 then CFrame.lookAt(position, position + look) else CFrame.new(position)
	end
	return CFrame.lookAt(position, position + flat)
end

local function onCharacterAdded(player: Player, character: Model)
	DataManager.YieldUntilLoadedOrReleased(player)
	if player.Parent ~= Players or player.Character ~= character or not DataManager.GetData(player) then
		return
	end
	if not character:WaitForChild("HumanoidRootPart", 10) or player.Character ~= character then
		return
	end

	local destination, anchorTime = services.TutorialService.SpawnDestination(player)
	if not destination then
		local base = waitForPlot(player)
		destination = base and baseCFrame(base)
		anchorTime = SPAWN.ANCHOR_TIME
	end
	if not destination or player.Character ~= character then
		return
	end
	-- Checked last, after every yield: a revive marks the player held away
	-- before it loads the character.
	if not services.AreaRunService.IsHome(player) then
		return
	end
	CharacterMover.Move(player, destination, anchorTime)
end

function BaseSpawnService.Start(Services)
	services = Services
	local function watch(player: Player)
		player.CharacterAdded:Connect(function(character)
			onCharacterAdded(player, character)
		end)
		if player.Character then
			task.spawn(onCharacterAdded, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
end

return BaseSpawnService
