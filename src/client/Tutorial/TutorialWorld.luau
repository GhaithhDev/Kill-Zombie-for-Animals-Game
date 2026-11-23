--!strict
--[[
	TutorialWorld

	The lookups the tutorial's kinds share: the local player's character and
	base, where an area stage's entrance is, and flat distances. The base is
	the owned plot's Model (Workspace.Functional.Spawns.Plots.<Plot>, its Owner
	attribute the player's UserId); it streams, so callers retry while it's nil.

	Reads from Studio: Workspace.Functional.Spawns.Plots.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local PlotConfig = require(ReplicatedStorage.Shared.Configs.PlotConfig)
local TutorialConfig = require(ReplicatedStorage.Shared.Configs.TutorialConfig)

--//Controllers
local AreaRunClient = require(script.Parent.Parent.Combat.AreaRunClient)

local localPlayer = Players.LocalPlayer
local FLAT = Vector3.new(1, 0, 1)

local TutorialWorld = {}

-- The living character's HumanoidRootPart.
function TutorialWorld.Root(): BasePart?
	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root
	end
	return nil
end

function TutorialWorld.FlatDistance(a: Vector3, b: Vector3): number
	return ((a - b) * FLAT).Magnitude
end

-- The player's base (the plot's PlotLevel<n> Model, not the UpgradeSign
-- beside it), once it has streamed in.
function TutorialWorld.Base(): Model?
	local functional = Workspace:FindFirstChild("Functional")
	local spawns = functional and functional:FindFirstChild("Spawns")
	local plots = spawns and spawns:FindFirstChild("Plots")
	if not plots then
		return nil
	end
	for _, plot in plots:GetChildren() do
		if plot:GetAttribute(PlotConfig.OWNER_ATTRIBUTE) == localPlayer.UserId then
			for _, child in plot:GetChildren() do
				if child:IsA("Model") and child.Name:match("^PlotLevel") and child.PrimaryPart then
					return child
				end
			end
			return nil
		end
	end
	return nil
end

-- How far (flat, studs) a point is outside the base's box: 0 inside it.
function TutorialWorld.DistanceOutside(base: Model, point: Vector3): number
	local cframe, size = base:GetBoundingBox()
	local localPoint = cframe:PointToObjectSpace(point)
	local dx = math.max(math.abs(localPoint.X) - size.X / 2, 0)
	local dz = math.max(math.abs(localPoint.Z) - size.Z / 2, 0)
	return math.sqrt(dx * dx + dz * dz)
end

-- The point to walk to for a stage: the middle of its box's front (+Z) side,
-- a little above its floor. The boxes come from the server, so this works
-- before the stage has streamed in.
function TutorialWorld.Entrance(stage: string): Vector3?
	for _, box in AreaRunClient.GetBoxes() do
		if box.Area == stage then
			local floor = -box.Size.Y / 2 + TutorialConfig.POINTER.ENTRANCE_HEIGHT
			return (box.CFrame * CFrame.new(0, floor, box.Size.Z / 2)).Position
		end
	end
	return nil
end

-- The middle of a stage's box, ENTRANCE_HEIGHT above its floor.
function TutorialWorld.Center(stage: string): Vector3?
	for _, box in AreaRunClient.GetBoxes() do
		if box.Area == stage then
			local floor = -box.Size.Y / 2 + TutorialConfig.POINTER.ENTRANCE_HEIGHT
			return (box.CFrame * CFrame.new(0, floor, 0)).Position
		end
	end
	return nil
end

-- The first stage of the goal's biome not cleared on this run, at most the
-- goal itself: where to walk next on the way to it.
function TutorialWorld.NextStage(goal: string): string
	local biome = AreasConfig.BiomeOf(goal)
	local cleared = AreaRunClient.GetCleared()
	for _, stage in AreasConfig.Order do
		if AreasConfig.BiomeOf(stage) == biome and not cleared[stage] then
			return stage
		end
		if stage == goal then
			break
		end
	end
	return goal
end

-- Whether the player is home in the hub's safe zone (the AtHome attribute
-- AreaRunService keeps).
function TutorialWorld.IsHome(): boolean
	return localPlayer:GetAttribute(AreasConfig.RUN.HOME_ATTRIBUTE) == true
end

-- The stage the player is fighting in (the CombatArea attribute), if any.
function TutorialWorld.FightingIn(): string?
	local area = localPlayer:GetAttribute("CombatArea")
	return if type(area) == "string" and area ~= "" then area else nil
end

-- The nearest of `models` to the character, and its flat distance.
function TutorialWorld.Nearest(models: { Model }): (Model?, number)
	local root = TutorialWorld.Root()
	local best: Model?, bestDistance = nil, math.huge
	if not root then
		return nil, bestDistance
	end
	for _, model in models do
		local distance = TutorialWorld.FlatDistance(model:GetPivot().Position, root.Position)
		if distance < bestDistance then
			best, bestDistance = model, distance
		end
	end
	return best, bestDistance
end

return TutorialWorld
