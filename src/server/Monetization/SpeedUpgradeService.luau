--!strict
--[[
	SpeedUpgradeService

	The walk speed upgrade (SpeedUpgradeConfig): a developer product
	(MonetizationConfig.DevProducts.SpeedUpgrade) that adds PER_PURCHASE walk
	speed for good, bought at most MAX_PURCHASES times.

	The count is saved in the profile (SpeedUpgrades) and kept on the Player
	attribute of the same name, which PlayerWalkSpeed.Base reads. A character
	spawns at that speed; after a purchase the server sets it again and the
	client (SpeedUpgradeController) keeps it there past locks and slows.

	Buying (Shop.RequestSpeedUpgrade) is refused at the cap, or while a prompt
	for it is open or its receipt is on the way, so a quick second press can't
	buy past the cap. The receipt is save-confirmed. A receipt that would pass
	the cap anyway (two servers, a redelivery) is still kept: the count is
	clamped, never more than the cap. A product left at 0 is free in Studio.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local SpeedUpgradeConfig = require(ReplicatedStorage.Shared.Configs.SpeedUpgradeConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Modules
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)
local PlayerWalkSpeed = require(ReplicatedStorage.Shared.Modules.PlayerWalkSpeed)

--//Services
local DataManager = require(ServerScriptService.Server.Data.Manager)
local MonetizationService = require(ServerScriptService.Server.Monetization.MonetizationService)

local TEXT = SpeedUpgradeConfig.TEXT
local fill = TextTemplate.Fill

local SpeedUpgradeService = {}

local function productId(): number
	return MonetizationConfig.DevProducts.SpeedUpgrade or 0
end

function SpeedUpgradeService.GetCount(player: Player): number
	local count = DataManager.Get(player, SpeedUpgradeConfig.DATA_KEY)
	return math.clamp(if typeof(count) == "number" then count else 0, 0, SpeedUpgradeConfig.MAX_PURCHASES)
end

-- Puts the saved count on the attribute and the character at its speed.
local function apply(player: Player)
	player:SetAttribute(SpeedUpgradeConfig.ATTRIBUTE, SpeedUpgradeService.GetCount(player))
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	-- 0 is a lock (a cutscene, a stun): the client restores it later.
	if humanoid and humanoid.WalkSpeed > 0 then
		humanoid.WalkSpeed = PlayerWalkSpeed.Base(player)
	end
end

local function fulfil(player: Player)
	local count = math.min(SpeedUpgradeService.GetCount(player) + 1, SpeedUpgradeConfig.MAX_PURCHASES)
	DataManager.Set(player, SpeedUpgradeConfig.DATA_KEY, count)
	apply(player)
	Notify.Send(player, SpeedUpgradeConfig.BOUGHT_KIND, fill(TEXT.BOUGHT, {
		per = SpeedUpgradeConfig.PER_PURCHASE,
		speed = PlayerWalkSpeed.Base(player),
	}))
end

local function onRequest(player: Player)
	if not DataManager.GetData(player) then
		return
	end
	if SpeedUpgradeService.GetCount(player) >= SpeedUpgradeConfig.MAX_PURCHASES then
		Notify.Send(player, "error", TEXT.MAXED)
		return
	end
	local id = productId()
	if id > 0 then
		if MonetizationService.IsPurchasePending(player, id) then
			Notify.Send(player, "info", TEXT.PENDING)
			return
		end
		MonetizationService.PromptPurchaseById(player, id)
	elseif RunService:IsStudio() then
		fulfil(player)
	else
		Notify.Send(player, "error", TEXT.UNAVAILABLE)
	end
end

function SpeedUpgradeService.Start()
	if productId() > 0 then
		MonetizationService.RegisterConsumable(productId(), fulfil, true)
	end
	Net:Connect(RemoteConfig.Shop.RequestSpeedUpgrade.Name, onRequest)

	local function onPlayerAdded(player: Player)
		player.CharacterAdded:Connect(function(character)
			local humanoid = character:WaitForChild("Humanoid", 10)
			if humanoid and player.Parent == Players then
				apply(player)
			end
		end)
		DataManager.YieldUntilLoadedOrReleased(player)
		if player.Parent == Players then
			apply(player)
		end
	end
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
end

return SpeedUpgradeService
