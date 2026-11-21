--[[
	RescueFlights

	A freed animal leaving its cage, on every client: when a rescue cage gets
	its RescuedBy attribute (WorldBoss objective Rescue), a local copy of the
	animal inside pops up out of the cage and homes into its rescuer
	(Juice/Homing, the cage reveal's flight settings), spinning and
	shrinking, while the server's copy is hidden. For the rescuer it lands
	with a chime and the claim card (the server granted it quietly).

	Reads each cage's Animal model (AnimalName and Size attributes) in
	Workspace.WorldBossArena.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local CagesConfig = require(ReplicatedStorage.Shared.Configs.CagesConfig)
local TrapConfig = require(ReplicatedStorage.Shared.Configs.TrapConfig)
local ClaimShowcaseConfig = require(ReplicatedStorage.Shared.Configs.ClaimShowcaseConfig)
local WorldBossConfig = require(ReplicatedStorage.Shared.Configs.WorldBossConfig)

--//Modules
local Effects = require(ReplicatedStorage.Shared.Combat.Juice.Effects)
local Homing = require(ReplicatedStorage.Shared.Combat.Juice.Homing)
local JuiceDirector = require(ReplicatedStorage.Shared.Combat.Juice.JuiceDirector)

--//Controllers
local ClaimShowcaseController = require(script.Parent.Parent.Parent.UI.ClaimShowcaseController)

local FLIGHT = CagesConfig.OPEN.FLIGHT
local JUICE = WorldBossConfig.JUICE

local RescueFlights = {}

local function rootOf(player: Player?): BasePart?
	local character = player and player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return nil
	end
	return character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function hide(model: Model)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.LocalTransparencyModifier = 1
		end
	end
end

local function fly(cage: Model)
	local original = cage:FindFirstChild("Animal") :: Model?
	local rescuer = Players:GetPlayerByUserId(cage:GetAttribute("RescuedBy") or 0)
	if not original then
		return
	end
	local animal = original:Clone()
	animal.Parent = Workspace
	hide(original)
	local baseScale = animal:GetScale()
	local startedAt = os.clock()
	local mine = rescuer == Players.LocalPlayer
	local away = -cage:GetPivot().LookVector
	if mine then
		JuiceDirector.PlaySound(JUICE.RESCUE_SOUND)
	end
	Homing.Launch({
		Settings = FLIGHT,
		HangTime = FLIGHT.HANG_TIME,
		Position = animal:GetPivot().Position,
		Velocity = Vector3.yAxis * FLIGHT.POP_UP_SPEED + away * FLIGHT.POP_BACK_SPEED,
		Target = function(): Vector3?
			local root = rootOf(rescuer)
			return root and root.Position
		end,
		Move = function(position: Vector3, _homing: boolean, progress: number)
			if not animal.Parent then
				return
			end
			local spin = math.rad(FLIGHT.SPIN_SPEED) * (os.clock() - startedAt)
			animal:ScaleTo(baseScale * math.max(0.01, 1 - (1 - FLIGHT.SHRINK_TO) * progress * progress))
			animal:PivotTo(CFrame.new(position) * CFrame.Angles(0, spin, 0))
		end,
		Arrive = function(position: Vector3)
			animal:Destroy()
			Effects.Burst(position, JUICE.SHIELD_COLOR, FLIGHT.PICKUP_PARTICLES)
			if mine then
				JuiceDirector.PlaySound(JUICE.ARRIVE_SOUND)
				ClaimShowcaseController.Show(ClaimShowcaseConfig.Kinds.Animal, original:GetAttribute("AnimalName"), original:GetAttribute("Size"))
			end
		end,
		GiveUp = function()
			animal:Destroy()
			-- It's theirs anyway (granted on the server): say so.
			if mine then
				ClaimShowcaseController.Show(ClaimShowcaseConfig.Kinds.Animal, original:GetAttribute("AnimalName"), original:GetAttribute("Size"))
			end
		end,
	})
end

-- Watches a rescue cage for its animal being freed.
function RescueFlights.Watch(cage: Model)
	if cage:GetAttribute("RescuedBy") then
		return
	end
	local connection
	connection = cage:GetAttributeChangedSignal("RescuedBy"):Connect(function()
		connection:Disconnect()
		-- Out through the door once it's swung open (LockedCageController).
		task.delay(TrapConfig.OPEN.FLY_DELAY, fly, cage)
	end)
	cage.Destroying:Connect(function()
		connection:Disconnect()
	end)
end

return RescueFlights
