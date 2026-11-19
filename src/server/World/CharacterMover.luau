--[[
	CharacterMover

	The one way the server moves a player's character somewhere far: streams
	the destination in first (StreamingEnabled is on, so a far spot may not
	exist on the client yet), checks the character is still the same living one
	after that yield, places it, optionally holds the root anchored for a moment
	so it can't fall through floor the client hasn't drawn, and tells that
	client to swing its camera round behind the character (CameraRecenter).

	Used by Go Home, the stage warp and the fall-out rescue. A new teleport
	should come through here too, so it gets the same streaming and camera.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

local CharacterMover = {}

-- The character's root while it's alive, else nil.
function CharacterMover.LivingRoot(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root
	end
	return nil
end

-- Asks for `position` to stream in for the player. Yields; recheck after.
function CharacterMover.StreamTo(player: Player, position: Vector3)
	pcall(function()
		player:RequestStreamAroundAsync(position)
	end)
end

-- Places `character` at `destination` now, without streaming (the caller
-- already has). `anchorTime` holds the root anchored that long.
function CharacterMover.Land(player: Player, character: Model, destination: CFrame, anchorTime: number?)
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		root.AssemblyLinearVelocity = Vector3.zero
		if anchorTime and anchorTime > 0 then
			root.Anchored = true
			task.delay(anchorTime, function()
				if root.Parent then
					root.Anchored = false
				end
			end)
		end
	end
	character:PivotTo(destination)
	Net:RemoteEvent(RemoteConfig.Camera.Recenter.Name):FireClient(player)
end

-- Streams `destination` in and moves the living character there. False when
-- the player died, respawned or left during the stream.
function CharacterMover.Move(player: Player, destination: CFrame, anchorTime: number?): boolean
	local character = player.Character
	if not character or not CharacterMover.LivingRoot(player) then
		return false
	end
	CharacterMover.StreamTo(player, destination.Position)
	if player.Parent ~= Players or player.Character ~= character or not CharacterMover.LivingRoot(player) then
		return false
	end
	CharacterMover.Land(player, character, destination, anchorTime)
	return true
end

return CharacterMover
