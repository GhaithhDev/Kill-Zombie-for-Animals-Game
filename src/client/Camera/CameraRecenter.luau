--[[
	CameraRecenter

	Swings the camera round behind the local character, keeping its zoom - for
	after something turned the character to face what it should be looking at
	(the new-item popup's teleport to an upgrade sign). The default camera
	keeps its own yaw through a teleport, so without this the player lands
	facing the sign with the camera looking at their face. Here: after Go Home,
	the stage warp and the fall-out rescue (CameraRecenterController). Ported
	from Throw Food for Animals; tunables in CameraRecenterConfig.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local CameraRecenterConfig = require(ReplicatedStorage.Shared.Configs.CameraRecenterConfig)

local CameraRecenter = {}

local function GetRoot(): BasePart?
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

function CameraRecenter.BehindCharacter()
	local root = GetRoot()
	local camera = Workspace.CurrentCamera
	if not (root and camera) then
		return
	end
	local distance = (camera.CFrame.Position - camera.Focus.Position).Magnitude
	local back = -root.CFrame.LookVector * Vector3.new(1, 0, 1)
	if back.Magnitude < 1e-3 then
		return
	end
	local direction = (back.Unit + Vector3.yAxis * CameraRecenterConfig.HEIGHT_PER_DISTANCE).Unit
	camera.CFrame = CFrame.lookAt(root.Position + direction * distance, root.Position)
end

return CameraRecenter
