--[[
	MountService

	Puts a player on the back of an animal they own and takes them off again.
	The mount is a Humanoid-less copy of the animal (at its size) welded under
	the rider's HumanoidRootPart. The rider's own Humanoid still does all the
	moving, with its HipHeight raised so the animal's feet reach the ground.

	Any owned animal can be ridden, from InventoryAnimals or BaseAnimals. A
	ridden base animal leaves the base for the ride (and stops earning, see
	CurrencyService.GetIncomePerSecond) and is respawned at its saved spot on
	dismount.

	Riding is for getting about outside fights: stepping into a fight area or
	the world boss arena (MountConfig.BLOCKING_ATTRIBUTES) takes the player off,
	and they can't get on while there.
	(Ported from Throw Food for Animals.)
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local AnimationsConfig = require(ReplicatedStorage.Shared.Configs.Animations.AnimationsConfig)
local MountConfig = require(ReplicatedStorage.Shared.Configs.MountConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

--//Modules
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Services
local AnimationService = require(ServerScriptService.Server.Animation.AnimationService)
local DataManager = require(ServerScriptService.Server.Data.Manager)
-- Injected in Start() from Services: it sits on the far side of a require
-- cycle (AnimalsService -> MountService).
local AnimalsService

local AnimalModels = ReplicatedStorage.Shared.Assets.Animals

type Ride = {
	animalId: string,
	fromBase: boolean,
	character: Model,
	humanoid: Humanoid,
	rootPart: BasePart,
	model: Model,
	previousHipHeight: number,
	sitAnimation: string,
	walkAnimation: string?,
	walking: boolean,
	trove: any,
}

local MountService = {}

local rides: { [Player]: Ride } = {}
local lastMountAt: { [Player]: number } = {}
-- [player] = os.clock() a ride on a base animal last began or ended.
local lastBaseRideAt: { [Player]: number } = {}

-- Spends the player's mount cooldown, or false while it's still running.
local function TakeCooldown(player: Player): boolean
	local now = os.clock()
	if now - (lastMountAt[player] or -math.huge) < MountConfig.MOUNT_COOLDOWN then
		return false
	end
	lastMountAt[player] = now
	return true
end
local warnedMissingMountPoint: { [string]: boolean } = {}

local function FindOwnedAnimal(player: Player, animalId: string): (any?, boolean)
	local inventoryAnimals = DataManager.Get(player, "InventoryAnimals")
	if inventoryAnimals and inventoryAnimals[animalId] then
		return inventoryAnimals[animalId], false
	end

	local baseAnimals = DataManager.Get(player, "BaseAnimals")
	if baseAnimals and baseAnimals[animalId] then
		return baseAnimals[animalId], true
	end

	return nil, false
end

local function IsBlocked(player: Player): boolean
	for _, attribute in MountConfig.BLOCKING_ATTRIBUTES do
		local value = player:GetAttribute(attribute)
		if value ~= nil and value ~= false and value ~= "" then
			return true
		end
	end
	return false
end

-- Scaled the same way a base animal is (ScaleTo with its Humanoid still in),
-- so a ridden animal comes out the size it is standing in the base. The
-- Humanoid goes afterwards - a second one under the character breaks movement -
-- and an AnimationController takes over driving the Motor6Ds.
local function BuildMountModel(animalName: string, size: string): (Model?, BasePart?)
	local template = AnimalModels:FindFirstChild(animalName)
	if not template or not template:IsA("Model") then
		return nil, nil
	end

	local model = template:Clone()
	model.Name = MountConfig.MOUNT_MODEL_NAME
	model:ScaleTo(AnimalsConfig.GetModelScale(animalName, size))

	local animalRoot = (model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart) :: BasePart?
	if not animalRoot then
		model:Destroy()
		return nil, nil
	end

	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid:Destroy()
	end

	local animationController = Instance.new("AnimationController")
	Instance.new("Animator").Parent = animationController
	animationController.Parent = model

	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = false
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.Massless = true
		end
	end

	return model, animalRoot
end

-- The MountPoint in the animal root's own frame. A template without one falls
-- back to the top-centre of its bounding box.
local function GetMountPointOffset(model: Model, animalRoot: BasePart, animalName: string): CFrame
	local attachment = model:FindFirstChild(MountConfig.MOUNT_ATTACHMENT_NAME, true)
	if attachment and attachment:IsA("Attachment") then
		return animalRoot.CFrame:ToObjectSpace(attachment.WorldCFrame)
	end

	if not warnedMissingMountPoint[animalName] then
		warnedMissingMountPoint[animalName] = true
		warn(`MountService: {animalName} has no {MountConfig.MOUNT_ATTACHMENT_NAME} attachment - using the top of its bounding box`)
	end
	local boxCFrame, size = model:GetBoundingBox()
	return animalRoot.CFrame:ToObjectSpace(boxCFrame * CFrame.new(0, size.Y / 2, 0))
end

-- How far below the rider's root the animal's lowest point hangs, with the
-- model already posed relative to a rider root at the origin.
local function GetDropBelowRider(model: Model): number
	local boxCFrame, size = model:GetBoundingBox()
	local half = size / 2
	local lowest = math.huge
	for _, x in { -1, 1 } do
		for _, y in { -1, 1 } do
			for _, z in { -1, 1 } do
				lowest = math.min(lowest, boxCFrame:PointToWorldSpace(Vector3.new(x * half.X, y * half.Y, z * half.Z)).Y)
			end
		end
	end
	return -lowest
end

-- HipHeight that puts the ground `drop` studs below the rider's root. R6 legs
-- hang a fixed 2 studs below the root part on top of HipHeight; R15's HipHeight
-- is measured from the root part's bottom.
local function ComputeHipHeight(humanoid: Humanoid, rootPart: BasePart, drop: number): number
	local legLength = if humanoid.RigType == Enum.HumanoidRigType.R6 then 2 else 0
	return math.max(drop - rootPart.Size.Y / 2 - legLength, 0)
end

function MountService.GetRiddenAnimalId(player: Player): string?
	local ride = rides[player]
	return ride and ride.animalId
end

-- Idempotent. keepOutOfBase skips respawning a ridden base animal, for a player
-- who is leaving.
function MountService.Dismount(player: Player, keepOutOfBase: boolean?)
	local ride = rides[player]
	if not ride then
		return
	end
	rides[player] = nil
	ride.trove:Destroy()

	if ride.character.Parent then
		AnimationService.Stop(ride.character, ride.sitAnimation)
		ride.humanoid.HipHeight = ride.previousHipHeight
	end
	ride.model:Destroy()

	if ride.fromBase and not keepOutOfBase then
		lastBaseRideAt[player] = os.clock()
		AnimalsService.RespawnRiddenBaseAnimal(player, ride.animalId)
	end
	-- Cleared after the respawn, and set before the despawn in Mount, so the
	-- EquipAnimals card never sees its animal leave the base while the
	-- attribute says it isn't being ridden.
	player:SetAttribute(MountConfig.MOUNTED_ATTRIBUTE, nil)
end

function MountService.DismountIfRiding(player: Player, animalId: string)
	if MountService.GetRiddenAnimalId(player) == animalId then
		MountService.Dismount(player)
	end
end

-- Welds `model` under the rider and raises the rider's HipHeight so the
-- animal's feet reach the ground. Returns the HipHeight from before.
local function Seat(character: Model, humanoid: Humanoid, rootPart: BasePart, model: Model, animalRoot: BasePart, animalName: string): number
	-- The animal root relative to the rider root: rider sits at
	-- MountPoint * RIDER_SEAT_OFFSET.
	local riderToAnimal = (GetMountPointOffset(model, animalRoot, animalName) * MountConfig.RIDER_SEAT_OFFSET):Inverse()

	model:PivotTo(riderToAnimal * animalRoot.CFrame:Inverse() * model:GetPivot())
	local previousHipHeight = humanoid.HipHeight
	local hipHeight = ComputeHipHeight(humanoid, rootPart, GetDropBelowRider(model))
	humanoid.HipHeight = hipHeight
	if hipHeight > previousHipHeight then
		character:PivotTo(character:GetPivot() + Vector3.new(0, hipHeight - previousHipHeight, 0))
	end

	local target = rootPart.CFrame * riderToAnimal
	model:PivotTo(target * animalRoot.CFrame:Inverse() * model:GetPivot())

	local weld = Instance.new("Weld")
	weld.Name = "MountWeld"
	weld.Part0 = rootPart
	weld.Part1 = animalRoot
	weld.C0 = riderToAnimal
	weld.Parent = animalRoot

	model.Parent = character
	return previousHipHeight
end

-- Mounting the animal already being ridden dismounts it instead; mounting a
-- different one swaps.
function MountService.Mount(player: Player, animalId: string)
	if not TakeCooldown(player) then
		return
	end

	local current = rides[player]
	if current then
		MountService.Dismount(player)
		if current.animalId == animalId then
			return
		end
	end

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local rootPart = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not (character and humanoid and rootPart) or humanoid.Health <= 0 then
		return
	end
	if humanoid.PlatformStand or rootPart.Anchored or IsBlocked(player) then
		Notify.Send(player, "error", MountConfig.CANT_RIDE_TEXT)
		return
	end

	local data, fromBase = FindOwnedAnimal(player, animalId)
	if not data then
		return
	end
	if fromBase then
		local now = os.clock()
		if now - (lastBaseRideAt[player] or -math.huge) < MountConfig.BASE_RIDE_COOLDOWN then
			return
		end
		lastBaseRideAt[player] = now
	end

	local model, animalRoot = BuildMountModel(data.AnimalName, data.Size)
	if not (model and animalRoot) then
		return
	end

	player:SetAttribute(MountConfig.MOUNTED_ATTRIBUTE, animalId)
	if fromBase then
		AnimalsService.DespawnRiddenBaseAnimal(player, animalId)
	else
		local heldTool = character:FindFirstChildWhichIsA("Tool")
		if heldTool and heldTool:GetAttribute("AnimalId") == animalId then
			humanoid:UnequipTools()
		end
	end

	local previousHipHeight = Seat(character, humanoid, rootPart, model, animalRoot, data.AnimalName)

	local sitAnimation = if humanoid.RigType == Enum.HumanoidRigType.R6
		then MountConfig.SIT_ANIMATION_R6
		else MountConfig.SIT_ANIMATION_R15
	AnimationService.Play(character, sitAnimation, true, Enum.AnimationPriority.Action2)

	local walkAnimation: string? = `{data.AnimalName}Walk`
	if AnimationsConfig[walkAnimation] then
		AnimationService.Play(model, walkAnimation :: string, true, Enum.AnimationPriority.Movement)
		AnimationService.Stop(model, walkAnimation :: string)
	else
		walkAnimation = nil
	end

	local trove = Trove.new()
	local ride: Ride = {
		animalId = animalId,
		fromBase = fromBase,
		character = character,
		humanoid = humanoid,
		rootPart = rootPart,
		model = model,
		previousHipHeight = previousHipHeight,
		sitAnimation = sitAnimation,
		walkAnimation = walkAnimation,
		walking = false,
		trove = trove,
	}
	rides[player] = ride

	local function EndRide()
		if rides[player] == ride then
			MountService.Dismount(player)
		end
	end

	trove:Connect(humanoid.Died, EndRide)
	trove:Connect(player.CharacterRemoving, EndRide)
	trove:Connect(model.AncestryChanged, function()
		if not model:IsDescendantOf(character) then
			EndRide()
		end
	end)
	trove:Connect(humanoid:GetPropertyChangedSignal("PlatformStand"), function()
		if humanoid.PlatformStand then
			EndRide()
		end
	end)
	-- Taking the ridden animal back into hand gets off it.
	trove:Connect(character.ChildAdded, function(child)
		if child:IsA("Tool") and child:GetAttribute("AnimalId") == animalId then
			EndRide()
		end
	end)
	-- Walking into a fight or the world boss arena gets off it.
	for _, attribute in MountConfig.BLOCKING_ATTRIBUTES do
		trove:Connect(player:GetAttributeChangedSignal(attribute), function()
			if IsBlocked(player) then
				EndRide()
			end
		end)
	end
end

local function UpdateWalkAnimations()
	for _, ride in rides do
		local walkAnimation = ride.walkAnimation
		if not walkAnimation then
			continue
		end

		local velocity = ride.rootPart.AssemblyLinearVelocity
		local walking = Vector3.new(velocity.X, 0, velocity.Z).Magnitude > MountConfig.WALK_SPEED_THRESHOLD
		if walking == ride.walking then
			continue
		end

		ride.walking = walking
		if walking then
			AnimationService.Resume(ride.model, walkAnimation)
		else
			AnimationService.Stop(ride.model, walkAnimation)
		end
	end
end

function MountService.Start(Services)
	AnimalsService = Services.AnimalsService

	Net:Connect(RemoteConfig.Mount.Mount.Name, function(player: Player, animalId)
		if typeof(animalId) ~= "string" then
			return
		end
		MountService.Mount(player, animalId)
	end)
	Net:Connect(RemoteConfig.Mount.Dismount.Name, function(player: Player)
		if rides[player] and TakeCooldown(player) then
			MountService.Dismount(player)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		MountService.Dismount(player, true)
		lastMountAt[player] = nil
		lastBaseRideAt[player] = nil
	end)

	task.spawn(function()
		while true do
			task.wait(MountConfig.ANIMATE_INTERVAL)
			UpdateWalkAnimations()
		end
	end)
end

return MountService
