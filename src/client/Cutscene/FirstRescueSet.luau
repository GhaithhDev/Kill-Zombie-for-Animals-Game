--[[
	FirstRescueSet

	Builds The First Rescue's set in the cherry blossom area: the cage, the panda
	inside it, the zombies guarding it and the ones wandering round.
	Scenes act on what Build returns.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local CutsceneConfig = require(ReplicatedStorage.Shared.Configs.CutsceneConfig)
local CutsceneActors = require(script.Parent.CutsceneActors)

local Assets = ReplicatedStorage.Shared.Assets
local Cast = CutsceneConfig.Cast
local Stage = CutsceneConfig.Stage

local FirstRescueSet = {}
local addTears

local function spawnZombie(director, folder: Instance, ground: Vector3, look: Vector3)
	local config = Cast.Zombie
	local model = CutsceneActors.Spawn(director, Assets.Enemies[config.Model], folder, config.Scale)
	CutsceneActors.Place(model, ground, look)
	local actor = {
		Model = model,
		Idle = CutsceneActors.LoadAnimation(director, model, config.Idle),
		Walk = CutsceneActors.LoadAnimation(director, model, config.Walk),
		Attack = CutsceneActors.LoadAnimation(director, model, config.Attack),
		WalkSpeed = config.WalkAnimationSpeed,
		TimeScale = director:T(1),
	}
	if actor.Attack then
		actor.Attack.Looped = false
	end
	if actor.Idle then
		actor.Idle:Play(0)
	end
	return actor
end

local function randomWanderPoint(origin: Vector3, zone): Vector3
	local x = zone.Min.X + math.random() * (zone.Max.X - zone.Min.X)
	local z = zone.Min.Y + math.random() * (zone.Max.Y - zone.Min.Y)
	return origin + Vector3.new(x, 0, z)
end

local function wander(director, actor, origin: Vector3, zone)
	local config = Cast.Wanderers
	return director:Spawn(function()
		while true do
			CutsceneActors.WalkTo(actor, randomWanderPoint(origin, zone), Cast.Zombie.WalkSpeed)
			task.wait(config.PauseMin + math.random() * (config.PauseMax - config.PauseMin))
		end
	end)
end

function FirstRescueSet.Build(director)
	local origin = Stage.Origin

	pcall(function()
		Players.LocalPlayer:RequestStreamAroundAsync(origin, Stage.StreamTimeout)
	end)

	local folder = Instance.new("Folder")
	folder.Name = Stage.FolderName
	director.Trove:Add(folder)
	folder.Parent = Workspace

	local cage = CutsceneActors.Spawn(director, Assets.Cage, folder, Cast.Cage.Scale, true)
	CutsceneActors.Place(cage, origin)

	-- On the cage's floor, facing the camera side.
	local pandaConfig = Cast.Panda
	local floor = cage:FindFirstChild("Bottom")
	local floorY = floor and (floor.Position.Y + floor.Size.Y / 2) or origin.Y
	local panda = CutsceneActors.Spawn(director, Assets.Animals[pandaConfig.Model], folder, pandaConfig.Scale)
	CutsceneActors.Place(panda, Vector3.new(origin.X, floorY, origin.Z), origin + Vector3.new(0, 0, 100), pandaConfig.YawOffset)

	local guards = {}
	for _, offset in Cast.Guards do
		table.insert(guards, spawnZombie(director, folder, origin + offset, origin))
	end

	local wanderers = {}
	local zones = Cast.Wanderers.Zones
	local wanderThreads = {}
	for index = 1, Cast.Wanderers.Count do
		local zone = zones[(index - 1) % #zones + 1]
		local actor = spawnZombie(director, folder, randomWanderPoint(origin, zone), origin)
		table.insert(wanderers, actor)
		table.insert(wanderThreads, wander(director, actor, origin, zone))
	end

	local hero = CutsceneActors.SpawnHero(director, folder)
	if not hero then
		error("no character to cast as the hero")
	end
	hero.TimeScale = director:T(1)

	return {
		Folder = folder,
		Cage = cage,
		CageRest = cage:GetPivot(),
		Panda = panda,
		PandaRest = panda:GetPivot(),
		Guards = guards,
		Wanderers = wanderers,
		Hero = hero,
		StopWanderers = function()
			for _, thread in wanderThreads do
				task.cancel(thread)
			end
		end,
	}
end

------------------------------------------------------------------------
-- The panda and the hero
------------------------------------------------------------------------

local function carryPivot(set): CFrame
	local hero = set.Hero.Model:GetPivot()
	return hero * CFrame.new(Cast.Panda.CarryOffset) * CFrame.Angles(0, math.rad(Cast.Panda.CarryYaw), 0)
end

local function weldToHero(set)
	local torso = set.Hero.Model:FindFirstChild("UpperTorso")
	local root = set.Panda.PrimaryPart
	if not torso or not root then
		return
	end
	local weld = Instance.new("Weld")
	weld.Name = "CarryWeld"
	weld.Part0 = torso
	weld.Part1 = root
	weld.C0 = torso.CFrame:ToObjectSpace(root.CFrame)
	weld.Parent = root
	root.Anchored = false
	-- Inside the hero's Model, so moving the hero carries the panda (see Hold).
	set.Panda.Parent = set.Hero.Model
end

local function unweldFromHero(set)
	local root = set.Panda.PrimaryPart
	local weld = root and root:FindFirstChild("CarryWeld")
	if weld then
		weld:Destroy()
	end
	if root then
		root.Anchored = true
	end
	set.Panda.Parent = set.Folder
end

-- The panda hops out through the cage's open front, staying under the roof, then
-- jumps into the hero's arms. Yields until it arrives.
function FirstRescueSet.JumpIntoArms(director, set)
	local config = Cast.Panda
	local outside = Stage.Origin + Vector3.new(0, 0, config.HopOutZ)
	local hop = FirstRescueSet.PandaGroundPivot(set, outside, outside + Vector3.new(0, 0, 100))
	CutsceneActors.Launch(set.Panda, hop, config.HopHeight, director:T(config.HopSeconds))
	CutsceneActors.Launch(set.Panda, carryPivot(set), config.JumpHeight, director:T(config.JumpSeconds))
	weldToHero(set)
end

-- For a scene that starts with the panda already in the hero's arms.
function FirstRescueSet.EnsureCarried(_director, set)
	local root = set.Panda.PrimaryPart
	if root and not root:FindFirstChild("CarryWeld") then
		set.Panda:PivotTo(carryPivot(set))
		weldToHero(set)
	end
end

-- The hero sets the panda down in front of them, and it runs round their side to
-- hide behind them (never through them or the Minigun on their back).
function FirstRescueSet.PutDownAndHide(director, set)
	local config = CutsceneConfig.Timing.PutDown
	local panda = set.Panda
	unweldFromHero(set)

	local origin = Stage.Origin
	local carried = panda:GetPivot().Position
	local below = Vector3.new(carried.X, origin.Y, carried.Z)
	local dropped = FirstRescueSet.PandaGroundPivot(set, below, below + Vector3.new(100, 0, 0))

	director:Spawn(function()
		CutsceneActors.Launch(panda, dropped, 0, director:T(config.DropSeconds))

		local y = dropped.Position.Y
		local current = dropped.Position
		local timeScale = director:T(1)
		for _, point in config.Path do
			local target = Vector3.new(origin.X + point.X, y, origin.Z + point.Y)
			local rotation = CFrame.lookAt(current, target).Rotation
			local seconds = (target - current).Magnitude / config.RunSpeed * timeScale
			local elapsed = 0
			while elapsed < seconds do
				elapsed += RunService.Heartbeat:Wait()
				local bob = math.abs(math.sin(elapsed / timeScale * config.BobSpeed)) * config.BobHeight
				panda:PivotTo(CFrame.new(current:Lerp(target, math.min(elapsed / seconds, 1)) + Vector3.new(0, bob, 0)) * rotation)
			end
			current = target
		end
		panda:PivotTo(CFrame.lookAt(current, current + Vector3.new(0, 0, -1)))
	end)
end

function FirstRescueSet.PandaGroundPivot(set, ground: Vector3, look: Vector3): CFrame
	local box, size = set.Panda:GetBoundingBox()
	local height = set.Panda:GetPivot().Position.Y - (box.Position.Y - size.Y / 2)
	local position = ground + Vector3.new(0, height, 0)
	return CFrame.lookAt(position, Vector3.new(look.X, position.Y, look.Z))
end

-- Clears what the giant scene leaves behind before the crash in Green Fields.
function FirstRescueSet.PrepareCrash(director, set)
	director.FollowPart = nil
	unweldFromHero(set)
	FirstRescueSet.HideCage(set)
	for _, name in { "MinigunModel", "PistolModel", "DisplayGun" } do
		if set[name] then
			set[name]:Destroy()
			set[name] = nil
		end
	end
end

------------------------------------------------------------------------
-- The cage and props
------------------------------------------------------------------------

-- The front bars fall away.
function FirstRescueSet.OpenCage(_director, set, seconds: number)
	local bars = set.Cage:FindFirstChild("SideBars")
	if not bars then
		return
	end
	local info = TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	for _, bar in bars:GetChildren() do
		if bar:IsA("BasePart") and set.CageRest:PointToObjectSpace(bar.Position).Z > Cast.Cage.FrontZ then
			TweenService:Create(bar, info, {
				CFrame = bar.CFrame * CFrame.new(0, -2, 1) * CFrame.Angles(math.rad(70), 0, 0),
				Transparency = 1,
			}):Play()
		end
	end
end

function FirstRescueSet.HideCage(set)
	for _, part in set.Cage:GetDescendants() do
		if part:IsA("BasePart") then
			part.Transparency = 1
		end
	end
end

-- Tears on the hero's head, until the returned function is called.
function FirstRescueSet.AddHeroTears(director, set): () -> ()
	local head = set.Hero.Model:FindFirstChild("Head")
	if not head then
		return function() end
	end
	local attachments = addTears(director, head, CutsceneConfig.Hero.TearOffsets, Enum.NormalId.Front)
	return function()
		for _, attachment in attachments do
			attachment:Destroy()
		end
	end
end

-- Droplets falling from each offset on `part`. Returns the attachments.
function addTears(director, part: BasePart, offsets: { Vector3 }, direction: Enum.NormalId): { Attachment }
	local cry = Cast.Panda.Cry
	local attachments = {}
	for _, offset in offsets do
		local attachment = Instance.new("Attachment")
		attachment.Position = offset
		attachment.Parent = part
		director.Trove:Add(attachment)
		table.insert(attachments, attachment)

		local tears = Instance.new("ParticleEmitter")
		tears.Texture = cry.TearTexture
		tears.Color = ColorSequence.new(cry.TearColor)
		tears.LightEmission = cry.TearLightEmission
		tears.Rate = cry.TearRate
		tears.Size = NumberSequence.new(cry.TearSize)
		tears.Speed = NumberRange.new(cry.TearSpeed)
		tears.Acceleration = Vector3.new(0, -cry.TearDrop, 0)
		tears.Lifetime = NumberRange.new(cry.TearLifetime)
		tears.SpreadAngle = Vector2.new(cry.TearSpread, cry.TearSpread)
		tears.EmissionDirection = direction
		tears.Parent = attachment
	end
	return attachments
end

-- The panda sobbing and rattling the cage until the returned function is called.
function FirstRescueSet.StartCrying(director, set)
	local cry = Cast.Panda.Cry
	local panda = set.Panda

	local head
	for _, joint in panda:GetDescendants() do
		if joint:IsA("Motor6D") and joint.Part1 and joint.Part1.Name == "Head" then
			head = joint
			break
		end
	end
	local headRest = head and head.C0

	local headPart = panda:FindFirstChild(Cast.Panda.HeadPart)
	local offsets = {}
	for _, offset in Cast.Panda.EyeOffsets do
		table.insert(offsets, offset * Cast.Panda.Scale)
	end
	local attachments = if headPart then addTears(director, headPart, offsets, Enum.NormalId.Left) else {}

	local started = os.clock()
	local connection = RunService.Heartbeat:Connect(function()
		local t = os.clock() - started
		local side = math.sin(t * cry.ShakeSpeed) * cry.ShakeSide
		local up = math.abs(math.cos(t * cry.ShakeSpeed * 0.5)) * cry.ShakeUp
		panda:PivotTo(set.PandaRest * CFrame.new(side, up, 0))
		set.Cage:PivotTo(set.CageRest * CFrame.new(math.sin(t * cry.ShakeSpeed * 1.3) * cry.CageShake, 0, 0))
		if head then
			head.C0 = headRest * CFrame.Angles(0, 0, math.rad(math.sin(t * cry.HeadSpeed) * cry.HeadTilt))
		end
	end)
	director.Trove:Add(connection)

	return function()
		connection:Disconnect()
		if head then
			head.C0 = headRest
		end
		panda:PivotTo(set.PandaRest)
		set.Cage:PivotTo(set.CageRest)
		for _, attachment in attachments do
			attachment:Destroy()
		end
	end
end

-- Hides the front bars in the lens's way (or brings them back).
function FirstRescueSet.SetCloseUpBars(set, hidden: boolean)
	local config = Cast.Cage
	local bars = set.Cage:FindFirstChild("SideBars")
	if not bars then
		return
	end
	for _, bar in bars:GetChildren() do
		if bar:IsA("BasePart") then
			local offset = set.CageRest:PointToObjectSpace(bar.Position)
			if offset.Z > config.FrontZ and math.abs(offset.X) < config.CloseUpBarHalfWidth then
				bar.Transparency = if hidden then 1 else 0
			end
		end
	end
end

-- Zombies groaning at random until the cutscene moves on.
function FirstRescueSet.StartGroans(director)
	return director:Spawn(function()
		while true do
			director:PlaySound("ZombieGroan")
			task.wait(CutsceneConfig.Groans.GapMin + math.random() * (CutsceneConfig.Groans.GapMax - CutsceneConfig.Groans.GapMin))
		end
	end)
end

return FirstRescueSet
