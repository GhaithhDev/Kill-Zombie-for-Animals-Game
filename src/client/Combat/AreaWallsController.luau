--[[
	AreaWallsController

	Puts a NotUnlockedWall (Shared.Assets, authored in Studio) across the
	entrance of every area that's locked for the local player, so they can't
	walk in. The walls exist only on this client and block only this player's
	character; the server separately ignores anyone standing in a locked area
	(AreaUnlockService).

	An area is open once the party has cleared the one before it on this run
	(AreaRunClient, AreasConfig.IsOpen). Every change brings the walls in
	line: the wall of the area a clear just opened sinks into the ground with
	a toast (AreasConfig.LOCKED_WALL), any other wall that should be gone just
	goes, and when the run resets every wall comes back.

	The walls stay out of Workspace until the intro and opening cutscene are
	over (IntroGate): the cutscene is filmed in Cherry Blossom, which is
	locked, and its wall would stand in the shots. Movement is locked
	meanwhile, so nobody can walk in before they go up.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

--//Configs
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)

--//Packages
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Controllers
local AreaRunClient = require(script.Parent.AreaRunClient)
local IntroGate = require(script.Parent.Parent.UI.IntroGate)
local NotificationController = require(script.Parent.Parent.UI.NotificationController)
local SoundController = require(script.Parent.Parent.Sound.SoundController)

local WALL = AreasConfig.LOCKED_WALL

type Box = AreaRunClient.Box

local AreaWallsController = {}

local walls: { [string]: BasePart } = {}
-- False until the opening is over; walls built before then wait outside Workspace.
local shown = false

local fill = TextTemplate.Fill

-- Across the box's front (+Z) side, as wide as the box, standing on its floor.
local function build(template: BasePart, box: Box): BasePart
	local wall = template:Clone()
	wall.Name = `NotUnlockedWall_{box.Area}`
	wall.Size = Vector3.new(box.Size.X, template.Size.Y, template.Size.Z)
	wall.CFrame = box.CFrame * CFrame.new(0, (wall.Size.Y - box.Size.Y) / 2, box.Size.Z / 2)
	wall.Anchored = true
	wall.Parent = if shown then Workspace else nil
	return wall
end

local function celebrate(areaName: string, wall: BasePart)
	task.wait(WALL.SINK_DELAY)
	local area = AreasConfig.Items[areaName]
	NotificationController.Show(WALL.UNLOCKED_KIND, fill(WALL.UNLOCKED_TEXT, {
		area = if area then area.DisplayName else areaName,
	}))
	SoundController.PlayLocalSound(WALL.SINK_SOUND)

	local tween = TweenService:Create(wall, TweenInfo.new(WALL.SINK_TIME, Enum.EasingStyle.Sine, Enum.EasingDirection.In), {
		CFrame = wall.CFrame * CFrame.new(0, -wall.Size.Y, 0),
	})
	tween:Play()
	tween.Completed:Wait()
	wall:Destroy()
end

-- Makes the walls match the run: one across every locked area, none across
-- an open one. `justCleared` is the area cleared just now, if any; the wall
-- of the area it opened sinks with a show.
local function reconcile(template: BasePart, justCleared: string?)
	local cleared = AreaRunClient.GetCleared()
	for _, box in AreaRunClient.GetBoxes() do
		local areaName = box.Area
		local open = AreasConfig.IsOpen(cleared, areaName)
		local wall = walls[areaName]
		if open and wall then
			walls[areaName] = nil
			local orderIndex = table.find(AreasConfig.Order, areaName)
			if justCleared and orderIndex and AreasConfig.Order[orderIndex - 1] == justCleared then
				task.spawn(celebrate, areaName, wall)
			else
				wall:Destroy()
			end
		elseif not open and not wall then
			walls[areaName] = build(template, box)
		end
	end
end

function AreaWallsController.Start()
	local template = ReplicatedStorage.Shared.Assets:WaitForChild("NotUnlockedWall") :: BasePart

	AreaRunClient.Observe(function(justCleared: string?)
		reconcile(template, justCleared)
	end)

	IntroGate.WhenFinished(function()
		shown = true
		for _, wall in walls do
			wall.Parent = Workspace
		end
	end)
end

return AreaWallsController
