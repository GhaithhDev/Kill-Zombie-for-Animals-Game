--[[
	AreaWallsController

	Puts a NotUnlockedWall (Shared.Assets, authored in Studio) across the
	entrance of every area the local player hasn't unlocked, so they can't
	walk in. The walls exist only on this client and block only this player's
	character; the server separately ignores anyone standing in an area they
	haven't unlocked (AreaUnlockService).

	Every lockable area gets a wall as soon as the server sends the area boxes
	on join. The saved unlocks arrive once data loads and remove their walls
	at once; an area unlocked just now sinks its wall into the ground instead
	(AreasConfig.LOCKED_WALL).

	The walls stay out of Workspace until the intro and opening cutscene are
	over (IntroGate): the cutscene is filmed in Cherry Blossom, which a new
	player hasn't unlocked, and its wall would stand in the shots. Movement is
	locked meanwhile, so nobody can walk in before they go up.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

--//Configs
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Controllers
local IntroGate = require(script.Parent.Parent.UI.IntroGate)
local NotificationController = require(script.Parent.Parent.UI.NotificationController)
local SoundController = require(script.Parent.Parent.Sound.SoundController)

local WALL = AreasConfig.LOCKED_WALL

type Box = { Area: string, CFrame: CFrame, Size: Vector3 }

local AreaWallsController = {}

local walls: { [string]: BasePart } = {}
local unlocked: { [string]: true } = {}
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

local function celebrate(areaName: string, wall: BasePart?)
	task.wait(WALL.SINK_DELAY)
	local area = AreasConfig.Items[areaName]
	NotificationController.Show(WALL.UNLOCKED_KIND, fill(WALL.UNLOCKED_TEXT, {
		area = if area then area.DisplayName else areaName,
	}))
	if not wall then
		return
	end
	SoundController.PlayLocalSound(SoundService.SFX:FindFirstChild(WALL.SINK_SOUND) :: Sound?)

	local tween = TweenService:Create(wall, TweenInfo.new(WALL.SINK_TIME, Enum.EasingStyle.Sine, Enum.EasingDirection.In), {
		CFrame = wall.CFrame * CFrame.new(0, -wall.Size.Y, 0),
	})
	tween:Play()
	tween.Completed:Wait()
	wall:Destroy()
end

function AreaWallsController.Start()
	local template = ReplicatedStorage.Shared.Assets:WaitForChild("NotUnlockedWall") :: BasePart

	Net:Connect(RemoteConfig.Areas.Walls.Name, function(boxes: { Box })
		for _, wall in walls do
			wall:Destroy()
		end
		table.clear(walls)
		for _, box in boxes do
			if not unlocked[box.Area] then
				walls[box.Area] = build(template, box)
			end
		end
	end)

	Net:Connect(RemoteConfig.Areas.Unlocked.Name, function(areaNames: { string }, isNew: boolean)
		for _, areaName in areaNames do
			unlocked[areaName] = true
			local wall = walls[areaName]
			walls[areaName] = nil
			if isNew then
				task.spawn(celebrate, areaName, wall)
			elseif wall then
				wall:Destroy()
			end
		end
	end)

	IntroGate.WhenFinished(function()
		shown = true
		for _, wall in walls do
			wall.Parent = Workspace
		end
	end)
end

return AreaWallsController
