--[[
	PlaceAnimalController

	Holding an animal Tool, a click or tap on the ground asks the server to put
	it there (AnimalsService.ValidatePlaceAnimal checks it's inside the base).
	A gamepad has no pointer, so R2 (PlotConfig.GAMEPAD_PLACE_KEY) places it on
	the ground just in front of the character.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

--//Configs
local PlotConfig = require(ReplicatedStorage.Shared.Configs.PlotConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

local localPlayer = Players.LocalPlayer

local PlaceAnimalController = {}

-- reused across spawns: :Clean()'d at the start of every ListenToCharacter
-- call so only the current character's connections are ever live
local characterTrove = Trove.new()
local equippedAnimalTool: Tool? = nil

local function IsAnimalTool(instance: Instance): boolean
	return instance:IsA("Tool") and instance:GetAttribute("AnimalId") ~= nil
end

local function CharacterParams(character: Model): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	return params
end

-- Where the camera ray under the click or tap meets the world.
local function PointerSpot(input: InputObject, character: Model): Vector3?
	local camera = Workspace.CurrentCamera
	if not camera then
		return nil
	end
	local ray = camera:ScreenPointToRay(input.Position.X, input.Position.Y)
	local result = Workspace:Raycast(ray.Origin, ray.Direction * 500, CharacterParams(character))
	return result and result.Position
end

-- The ground just in front of the character, for a gamepad.
local function FrontSpot(character: Model): Vector3?
	local root = character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return nil
	end
	local probe = PlotConfig.GAMEPAD_PLACE_PROBE
	local above = root.Position + root.CFrame.LookVector * PlotConfig.GAMEPAD_PLACE_DISTANCE + Vector3.new(0, probe, 0)
	local result = Workspace:Raycast(above, Vector3.new(0, -probe * 2, 0), CharacterParams(character))
	return result and result.Position
end

local function OnInputBegan(input: InputObject, gameProcessedEvent: boolean)
	local character = localPlayer.Character
	if gameProcessedEvent or not equippedAnimalTool or not character then
		return
	end

	local spot: Vector3?
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		spot = PointerSpot(input, character)
	elseif input.KeyCode == PlotConfig.GAMEPAD_PLACE_KEY then
		spot = FrontSpot(character)
	end
	if spot then
		Net:RemoteEvent(RemoteConfig.Animals.PlaceAnimal.Name):FireServer(spot)
	end
end

local function ListenToCharacter(character: Model)
	characterTrove:Clean()
	equippedAnimalTool = nil

	for _, child in character:GetChildren() do
		if IsAnimalTool(child) then
			equippedAnimalTool = child :: Tool
		end
	end

	characterTrove:Connect(character.ChildAdded, function(child)
		if IsAnimalTool(child) then
			equippedAnimalTool = child :: Tool
		end
	end)
	characterTrove:Connect(character.ChildRemoved, function(child)
		if child == equippedAnimalTool then
			equippedAnimalTool = nil
		end
	end)
end

function PlaceAnimalController.Start()
	UserInputService.InputBegan:Connect(OnInputBegan)

	if localPlayer.Character then
		ListenToCharacter(localPlayer.Character)
	end
	localPlayer.CharacterAdded:Connect(ListenToCharacter)
end

return PlaceAnimalController
