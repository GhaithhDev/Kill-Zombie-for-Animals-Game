--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

--//Configs
local ZOOM_CONFIGS = require(ReplicatedStorage.Shared.Configs.ZoomConfigs)

--//Cache
local localPlayer = nil
local currentCamera = nil
local zoomConnection = nil
local isZoomedOut = false
local startZoom = nil
local outZoom = nil
local currentCharacter = nil

local ZoomController = {}

local function animateZoom(targetZoom)
	if zoomConnection then
		zoomConnection:Disconnect()
		zoomConnection = nil
	end

	currentCamera = workspace.CurrentCamera
	local isZoomingIn = currentCamera.FieldOfView > targetZoom

	zoomConnection = RunService.RenderStepped:Connect(function(dt)
		local currentFOV = currentCamera.FieldOfView
		local step = ZOOM_CONFIGS.ZOOM_SPEED * dt
		local newFOV = isZoomingIn and (currentFOV - step) or (currentFOV + step)
		currentCamera.FieldOfView = isZoomingIn and math.max(newFOV, targetZoom) or math.min(newFOV, targetZoom)

		if currentCamera.FieldOfView == targetZoom then
			zoomConnection:Disconnect()
			zoomConnection = nil
		end
	end)
end

function ZoomController.ZoomIn()
	
	if not isZoomedOut or not startZoom then return end
	isZoomedOut = false
	animateZoom(startZoom)
end

function ZoomController.ZoomOut()
	if not outZoom then return end
	isZoomedOut = true
	animateZoom(outZoom)
end

local function OnCharacterAdded(character)
	currentCharacter = character
	currentCharacter:WaitForChild("Humanoid").Died:Once(function()
		if isZoomedOut then
			ZoomController.ZoomIn()
		end
		
	end)
end
function ZoomController.Start(controllers)
	localPlayer = Players.LocalPlayer
    if localPlayer.Character then
        OnCharacterAdded(localPlayer.Character)
    end
	localPlayer.CharacterAdded:Connect(OnCharacterAdded)

	startZoom = workspace.CurrentCamera.FieldOfView
	outZoom = startZoom + ZOOM_CONFIGS.ZOOM_ANIMATION_RANGE
	
end

return ZoomController