--[[
	LockedCageController

	Every locked cage (tag "LockedCage": the world boss's rescue cages and the
	cages players get trapped in) opening, on every client: when the server
	sets its Opened attribute, the lock snaps (Lock hidden, LockBroken shown),
	sparks burst from it with a crack for anyone near, the Door swings open on
	its hinge, and once whatever was inside is out (a rescued animal flies
	off, WorldBoss/RescueFlights) the whole cage fades away. Local only: the
	server removes the cage once that's done. Settings: TrapConfig.OPEN.

	Reads each cage Model's Door, Lock and LockBroken parts (Studio).
]]

--//Services
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

--//Configs
local TrapConfig = require(ReplicatedStorage.Shared.Configs.TrapConfig)

--//Modules
local Effects = require(ReplicatedStorage.Shared.Combat.Juice.Effects)
local JuiceDirector = require(ReplicatedStorage.Shared.Combat.Juice.JuiceDirector)

local OPEN = TrapConfig.OPEN
local TAG = "LockedCage"

local LockedCageController = {}

local function hide(part: Instance?)
	if part and part:IsA("BasePart") then
		part.Transparency = 1
	end
end

-- Runs `step(alpha)` every frame for `duration` seconds, alpha 0 to 1.
local function animate(duration: number, step: (number) -> ())
	local elapsed = 0
	local connection
	connection = RunService.RenderStepped:Connect(function(dt)
		elapsed += dt
		local alpha = math.clamp(elapsed / duration, 0, 1)
		step(alpha)
		if alpha >= 1 then
			connection:Disconnect()
		end
	end)
end

-- The door swings out on its hinge (its left edge), DOOR_ANGLE degrees.
local function swingDoor(door: BasePart)
	local start = door.CFrame
	local hinge = start * CFrame.new(-door.Size.X / 2, 0, 0)
	local fromHinge = hinge:ToObjectSpace(start)
	local angle = math.rad(OPEN.DOOR_ANGLE)
	animate(OPEN.DOOR_TIME, function(alpha)
		if not door.Parent then
			return
		end
		local eased = TweenService:GetValue(alpha, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		door.CFrame = hinge * CFrame.Angles(0, angle * eased, 0) * fromHinge
	end)
end

-- Every part of the cage fades out together.
local function fadeOut(cage: Model)
	local parts = {}
	for _, part in cage:GetDescendants() do
		if part:IsA("BasePart") and part.Transparency < 1 and part.Name ~= "Animal" and not part:FindFirstAncestor("Animal") then
			table.insert(parts, { Part = part, From = part.Transparency })
		end
	end
	animate(OPEN.FADE_TIME, function(alpha)
		for _, entry in parts do
			if entry.Part.Parent then
				entry.Part.Transparency = entry.From + (1 - entry.From) * alpha
			end
		end
	end)
end

-- The lock snaps with sparks and a crack, the door swings open, and once
-- the animal is out (RescueFlights waits OPEN.FLY_DELAY) the cage fades.
local function open(cage: Model)
	local lock = cage:FindFirstChild("Lock") :: BasePart?
	local broken = cage:FindFirstChild("LockBroken") :: BasePart?
	local door = cage:FindFirstChild("Door") :: BasePart?
	local at = if lock then lock.Position else cage:GetPivot().Position
	hide(lock)
	if broken then
		broken.Transparency = 0
	end
	Effects.Burst(at, OPEN.BURST_COLOR, OPEN.BURST_COUNT)
	if door then
		swingDoor(door)
	end

	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root and (root.Position - at).Magnitude <= OPEN.SOUND_RANGE then
		JuiceDirector.PlaySound(OPEN.SOUND)
	end
	task.delay(OPEN.FADE_DELAY, function()
		if cage.Parent then
			fadeOut(cage)
		end
	end)
end

local function watch(cage: Instance)
	if not cage:IsA("Model") then
		return
	end
	local broken = cage:FindFirstChild("LockBroken") :: BasePart?
	if broken and not cage:GetAttribute("Opened") then
		broken.Transparency = 1
	end
	if cage:GetAttribute("Opened") then
		return
	end
	local connection
	connection = cage:GetAttributeChangedSignal("Opened"):Connect(function()
		if cage:GetAttribute("Opened") then
			connection:Disconnect()
			open(cage)
		end
	end)
end

function LockedCageController.Start()
	CollectionService:GetInstanceAddedSignal(TAG):Connect(watch)
	for _, cage in CollectionService:GetTagged(TAG) do
		watch(cage)
	end
end

return LockedCageController
