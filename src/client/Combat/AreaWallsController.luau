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

	Each wall reads LOCKED (AreasConfig.LOCKED_WALL). The one ahead of the
	stage the local player is fighting in (their CombatArea attribute) counts
	down the enemies still alive in that stage's fight instead.

	The walls stay out of Workspace until the intro and opening cutscene are
	over (IntroGate): the cutscene is filmed in Cherry Blossom, which is
	locked, and its wall would stand in the shots. Movement is locked
	meanwhile, so nobody can walk in before they go up.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

--//Configs
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)

--//Packages
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Controllers
local AreaRunClient = require(script.Parent.AreaRunClient)
local EncounterController = require(script.Parent.EncounterController)
local IntroGate = require(script.Parent.Parent.UI.IntroGate)
local NotificationController = require(script.Parent.Parent.UI.NotificationController)
local SoundController = require(script.Parent.Parent.Sound.SoundController)

local WALL = AreasConfig.LOCKED_WALL
local AREA_ATTRIBUTE = "CombatArea"
local localPlayer = Players.LocalPlayer

type Box = AreaRunClient.Box

local AreaWallsController = {}

local walls: { [string]: BasePart } = {}
-- [encounterId] = true once that fight has had an enemy alive, so a wall
-- doesn't read "0 LEFT" before the first ones have spawned.
local started: { [number]: true } = {}
-- False until the opening is over; walls built before then wait outside Workspace.
local shown = false

local fill = TextTemplate.Fill

-- The wall's big line, or nil if the asset has none.
local function titleOf(wall: BasePart): TextLabel?
	local gui = wall:FindFirstChildOfClass("SurfaceGui")
	local frame = gui and gui:FindFirstChild("Frame")
	return frame and frame:FindFirstChild("Label") :: TextLabel?
end

local function setTitle(wall: BasePart, text: string)
	local title = titleOf(wall)
	if title and title.Text ~= text then
		title.Text = text
	end
end

-- Enemies still alive in the fight running in `areaName`, or nil when no
-- fight is running there or its first enemies haven't spawned yet.
local function enemiesLeft(areaName: string): number?
	local context = EncounterController.GetContext()
	local encounter = context:GetEncounterIn(areaName)
	if not encounter then
		return nil
	end
	local count = 0
	for _, enemy in context.Enemies do
		if enemy.EncounterId == encounter.Id and enemy.Alive then
			count += 1
		end
	end
	if count > 0 then
		started[encounter.Id] = true
	end
	return if started[encounter.Id] then count else nil
end

-- LOCKED on every wall but the one ahead of the stage being fought in, which
-- shows how many enemies are left there (0 too, while the fight is on).
local function updateTexts()
	local current = localPlayer:GetAttribute(AREA_ATTRIBUTE)
	local index = current and table.find(AreasConfig.Order, current)
	local ahead = index and AreasConfig.Order[index + 1]
	local left = if ahead and walls[ahead] then enemiesLeft(current) else nil
	for areaName, wall in walls do
		if areaName == ahead and left then
			setTitle(wall, fill(WALL.LEFT_TEXT, { count = left }))
		else
			setTitle(wall, WALL.LOCKED_TEXT)
		end
	end
end

-- WALL.FRONT_OFFSET out from the box's front (+Z) side (across the entrance of
-- the exit corridor before it), centred, as wide as that corridor's opening
-- (WALL.WIDTH, never wider than the box) and WALL.HEIGHT tall, standing on
-- the box's floor.
local function build(template: BasePart, box: Box): BasePart
	local wall = template:Clone()
	wall.Name = `NotUnlockedWall_{box.Area}`
	wall.Size = Vector3.new(math.min(box.Size.X, WALL.WIDTH), WALL.HEIGHT or template.Size.Y, template.Size.Z)
	wall.CFrame = box.CFrame * CFrame.new(0, (wall.Size.Y - box.Size.Y) / 2, box.Size.Z / 2 + (WALL.FRONT_OFFSET or 0))
	wall.Anchored = true
	local title = titleOf(wall)
	if title then
		title.Text = WALL.LOCKED_TEXT
		local subtitle = title.Parent:FindFirstChild("Subtitle") :: TextLabel?
		if subtitle then
			subtitle.Text = WALL.SUBTITLE_TEXT
		end
	end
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

	task.spawn(function()
		while true do
			updateTexts()
			task.wait(WALL.COUNT_INTERVAL)
		end
	end)
end

return AreaWallsController
