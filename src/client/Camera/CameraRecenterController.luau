--[[
	CameraRecenterController

	When the server moves the local character somewhere far (CharacterMover:
	Go Home, the stage warp, the fall-out rescue), the default camera keeps its
	old yaw and can land looking at the character's face. This swings it round
	behind the character, keeping the zoom (CameraRecenter), once the move has
	replicated. Skipped while a cutscene or reveal holds the camera.

	Tunables: CameraRecenterConfig.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local CameraRecenterConfig = require(ReplicatedStorage.Shared.Configs.CameraRecenterConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local ScriptedCamera = require(ReplicatedStorage.Shared.Packages.ScriptedCamera)

--//Modules
local CameraRecenter = require(script.Parent.CameraRecenter)

local CameraRecenterController = {}

function CameraRecenterController.Start()
	Net:Connect(RemoteConfig.Camera.Recenter.Name, function()
		task.delay(CameraRecenterConfig.DELAY, function()
			if not ScriptedCamera.IsHeld() then
				CameraRecenter.BehindCharacter()
			end
		end)
	end)
end

return CameraRecenterController
