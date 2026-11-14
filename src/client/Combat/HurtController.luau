--[[
	HurtController

	What taking damage looks like, whatever dealt it (a zombie, the world
	boss). Every character that loses health flashes red on this client, so
	party members see each other get hit. When it's the local player, the red
	corners of the screen (Main.HurtCorners, authored in Studio) flash too,
	the camera shakes and a sound plays (CombatConfig.HURT).

	An attack that knows the local player was hit before the server says so
	(the Swampjaw's quake) sets the HURT.PREDICTED_ATTRIBUTE Player attribute:
	the feedback plays at once, and the server's health drop that follows
	plays none of its own.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

--//Configs
local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)

--//Modules
local Effects = require(ReplicatedStorage.Shared.Combat.Juice.Effects)
local JuiceDirector = require(ReplicatedStorage.Shared.Combat.Juice.JuiceDirector)

--//Controllers
local UIRef = require(script.Parent.Parent.UI.UIRef)

local HURT = CombatConfig.HURT

local localPlayer = Players.LocalPlayer

local HurtController = {}

local corners: { ImageLabel } = {}
local cornerTweens: { Tween } = {}
-- Hits on the local player already shown (predicted) whose health drop
-- hasn't come yet, and when the last one stops counting (os.clock()).
local predictedCount = 0
local predictedUntil = 0

local function flashCorners()
	for _, tween in cornerTweens do
		tween:Cancel()
	end
	table.clear(cornerTweens)

	local info = TweenInfo.new(HURT.CORNERS_FADE_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	for _, corner in corners do
		corner.Visible = true
		corner.ImageTransparency = HURT.CORNERS_TRANSPARENCY
		local tween = TweenService:Create(corner, info, { ImageTransparency = 1 })
		tween:Play()
		table.insert(cornerTweens, tween)
	end
end

local function onHurt(player: Player, character: Model)
	Effects.Flash(character, HURT.FLASH_COLOR, HURT.FLASH_TIME)
	if player == localPlayer then
		flashCorners()
		JuiceDirector.Shake(HURT.SHAKE)
		JuiceDirector.PlaySound(HURT.SOUND)
	end
end

local function watchCharacter(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if not humanoid then
		return
	end
	local last = humanoid.Health
	humanoid.HealthChanged:Connect(function(health)
		if health < last then
			if player == localPlayer and predictedCount > 0 and os.clock() < predictedUntil then
				predictedCount -= 1
			else
				onHurt(player, character)
			end
		end
		last = health
	end)
end

local function watchPlayer(player: Player)
	player.CharacterAdded:Connect(function(character)
		watchCharacter(player, character)
	end)
	if player.Character then
		task.spawn(watchCharacter, player, player.Character)
	end
end

function HurtController.Start()
	UIRef.OnReady({ "Main", "HurtCorners" }, function(folder)
		for _, corner in folder:GetChildren() do
			if corner:IsA("ImageLabel") then
				corner.Visible = false
				table.insert(corners, corner)
			end
		end
	end)

	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	Players.PlayerAdded:Connect(watchPlayer)

	localPlayer:GetAttributeChangedSignal(HURT.PREDICTED_ATTRIBUTE):Connect(function()
		local character = localPlayer.Character
		if character then
			onHurt(localPlayer, character)
			-- A rejected prediction mustn't swallow a later real hit.
			if os.clock() >= predictedUntil then
				predictedCount = 0
			end
			predictedCount += 1
			predictedUntil = os.clock() + HURT.PREDICTED_SUPPRESS
		end
	end)
end

return HurtController
