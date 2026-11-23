--!strict
--[[
	RescuePointerController

	In the world boss fight, while the boss is shielded, points the local
	player at the nearest rescue cage still locked: the ObjectiveIndicator
	arrow (over the cage on screen, on the screen edge facing it off screen)
	and a glowing beam from the character to it (a clone of
	Shared.Assets.Tutorial.TutorialBeam, like the tutorial's). It re-picks every
	REFRESH_INTERVAL, so it moves on as cages open, and steps aside while the
	player picks a lock or is trapped. Settings: WorldBossConfig.RESCUE_POINTER.

	A rescue cage is a LockedCage-tagged Model directly in
	Workspace.WorldBossArena without its Opened attribute (players' trap cages
	live elsewhere).
]]

--//Services
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local WorldBossConfig = require(ReplicatedStorage.Shared.Configs.WorldBossConfig)

--//Controllers
local LockpickController = require(script.Parent.Parent.Lockpick.LockpickController)
local ObjectiveIndicatorController = require(script.Parent.Parent.UI.ObjectiveIndicatorController)

local POINTER = WorldBossConfig.RESCUE_POINTER
local CAGE_TAG = "LockedCage"
local ARENA_NAME = "WorldBossArena"

local localPlayer = Players.LocalPlayer

local RescuePointerController = {}

local pointed: Model? = nil
local anchor: Attachment? = nil
local beam: Beam? = nil

local function rootOf(): BasePart?
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function shouldPoint(state: Instance): boolean
	return localPlayer:GetAttribute("InWorldBoss") == true
		and state:GetAttribute("Phase") == "Fighting"
		and state:GetAttribute("Shielded") == true
		and not localPlayer:GetAttribute("Trapped")
		and not LockpickController.IsPicking()
end

local function lockedCages(): { Model }
	local arena = Workspace:FindFirstChild(ARENA_NAME)
	local cages = {}
	if not arena then
		return cages
	end
	for _, cage in CollectionService:GetTagged(CAGE_TAG) do
		if cage:IsA("Model") and cage.Parent == arena and not cage:GetAttribute("Opened") then
			table.insert(cages, cage)
		end
	end
	return cages
end

-- The nearest locked cage, keeping the current one unless another is
-- SWITCH_MARGIN nearer.
local function pick(from: Vector3): Model?
	local best: Model? = nil
	local bestDistance = math.huge
	local currentDistance = math.huge
	for _, cage in lockedCages() do
		local distance = (cage:GetPivot().Position - from).Magnitude
		if cage == pointed then
			currentDistance = distance
		end
		if distance < bestDistance then
			best, bestDistance = cage, distance
		end
	end
	if pointed and currentDistance < math.huge and bestDistance > currentDistance - POINTER.SWITCH_MARGIN then
		return pointed
	end
	return best
end

local function getBeam(): Beam?
	if beam and beam.Parent then
		return beam
	end
	if not anchor or not anchor.Parent then
		local attachment = Instance.new("Attachment")
		attachment.Name = "RescuePointerTarget"
		attachment.Parent = Workspace.Terrain
		anchor = attachment
	end
	local tutorial = ReplicatedStorage.Shared.Assets:FindFirstChild("Tutorial")
	local template = tutorial and tutorial:FindFirstChild("TutorialBeam")
	if not (template and template:IsA("Beam")) then
		return nil
	end
	local newBeam = template:Clone()
	newBeam.Name = "RescuePointerBeam"
	-- The target is Attachment0, so the chevrons point at it.
	newBeam.Attachment0 = anchor
	newBeam.Enabled = false
	newBeam.Parent = anchor
	beam = newBeam
	return newBeam
end

local function stop()
	if pointed then
		ObjectiveIndicatorController.Stop(pointed)
		pointed = nil
	end
	if beam then
		beam.Enabled = false
	end
end

local function update(state: Instance)
	local root = rootOf()
	if not (root and shouldPoint(state)) then
		stop()
		return
	end
	local cage = pick(root.Position)
	if not cage then
		stop()
		return
	end
	if cage ~= pointed then
		if pointed then
			ObjectiveIndicatorController.Stop(pointed)
		end
		pointed = cage
		ObjectiveIndicatorController.Point(cage, {
			Label = POINTER.LABEL,
			Color = POINTER.COLOR,
			ShowBox = true,
		})
	end

	local currentBeam = getBeam()
	local rootAttachment = root:FindFirstChild("RootAttachment")
	if currentBeam and anchor then
		local cagePosition = cage:GetPivot().Position
		anchor.WorldPosition = cagePosition + Vector3.new(0, 1, 0)
		local far = (cagePosition - root.Position).Magnitude > POINTER.BEAM_HIDE_DISTANCE
		currentBeam.Attachment1 = if rootAttachment and rootAttachment:IsA("Attachment") then rootAttachment else nil
		currentBeam.Enabled = far and currentBeam.Attachment1 ~= nil
	end
end

function RescuePointerController.Start()
	task.spawn(function()
		local state = ReplicatedStorage:WaitForChild("WorldBossState")
		while true do
			update(state)
			task.wait(POINTER.REFRESH_INTERVAL)
		end
	end)
end

return RescuePointerController
