--!strict
--[[
	SpeedUpgradeController

	The walk speed upgrade on this client (SpeedUpgradeConfig,
	SpeedUpgradeService):

	- Keeps the local character at its normal speed (PlayerWalkSpeed.Base).
	  Locks (cutscenes, stuns, the intro) save WalkSpeed and put it back
	  later, so one that saved the old speed would undo an upgrade bought
	  meanwhile, and Roblox spawns characters at the default. Whenever
	  WalkSpeed lands on a stale normal speed (the default, or the speed
	  before the last upgrade), it's raised to the current one. Slows and
	  locks (0) are left alone.
	- Wires the Shop tile (Shop.ScrollingFrame.<TILE>, Studio, a clone of the
	  Server Power Boost tile): the bonus now ("left"), the next one
	  ("NextTierLabel") and the price on a big Buy button, which asks the server (Shop.RequestSpeedUpgrade). Hidden in a live
	  game while the product is 0.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterPlayer = game:GetService("StarterPlayer")

--//Configs
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local SpeedUpgradeConfig = require(ReplicatedStorage.Shared.Configs.SpeedUpgradeConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local ProductPrice = require(ReplicatedStorage.Shared.Packages.ProductPrice)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Modules
local PlayerWalkSpeed = require(ReplicatedStorage.Shared.Modules.PlayerWalkSpeed)

--//Controllers
local UIRef = require(script.Parent.Parent.UI.UIRef)

local TEXT = SpeedUpgradeConfig.TEXT
local fill = TextTemplate.Fill
-- WalkSpeed is stored less precisely than a Lua number.
local SAME_SPEED = 0.01

local localPlayer = Players.LocalPlayer

local SpeedUpgradeController = {}

local function same(a: number, b: number): boolean
	return math.abs(a - b) < SAME_SPEED
end

local function count(): number
	local value = localPlayer:GetAttribute(SpeedUpgradeConfig.ATTRIBUTE)
	return if typeof(value) == "number" then value else 0
end

------------------------------------------------------------------------
-- Keeping the speed
------------------------------------------------------------------------

-- Every normal speed this session has had, so a lock restoring any of them
-- is caught.
local staleSpeeds: { number } = {}

local function isStale(speed: number, base: number): boolean
	if same(speed, base) then
		return false
	end
	if same(speed, StarterPlayer.CharacterWalkSpeed) then
		return true
	end
	for _, stale in staleSpeeds do
		if same(speed, stale) then
			return true
		end
	end
	return false
end

local function correct(humanoid: Humanoid)
	local base = PlayerWalkSpeed.Base(localPlayer)
	if humanoid.WalkSpeed > 0 and isStale(humanoid.WalkSpeed, base) then
		humanoid.WalkSpeed = base
	end
end

local function watchCharacter(character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not (humanoid and humanoid:IsA("Humanoid")) then
		return
	end
	humanoid:GetPropertyChangedSignal("WalkSpeed"):Connect(function()
		correct(humanoid)
	end)
	correct(humanoid)
end

local function keepSpeed()
	local lastBase = PlayerWalkSpeed.Base(localPlayer)
	local function onBaseChanged()
		local base = PlayerWalkSpeed.Base(localPlayer)
		if not same(base, lastBase) then
			table.insert(staleSpeeds, lastBase)
			lastBase = base
		end
		local character = localPlayer.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			correct(humanoid)
		end
	end
	localPlayer:GetAttributeChangedSignal(SpeedUpgradeConfig.ATTRIBUTE):Connect(onBaseChanged)
	localPlayer:GetAttributeChangedSignal("AdminWalkSpeed"):Connect(onBaseChanged)
	localPlayer.CharacterAdded:Connect(watchCharacter)
	if localPlayer.Character then
		task.spawn(watchCharacter, localPlayer.Character)
	end
end

------------------------------------------------------------------------
-- The Shop tile
------------------------------------------------------------------------

local function buttonLabel(button: GuiButton): TextLabel?
	local main = button:FindFirstChild("Main")
	return (main and main:FindFirstChildOfClass("TextLabel")) or button:FindFirstChildOfClass("TextLabel")
end

local function wireTile()
	local shop = UIRef.Await({ "Main", "Frames", "Shop" })
	local tile = shop:WaitForChild("ScrollingFrame"):FindFirstChild(SpeedUpgradeConfig.TILE) :: GuiObject?
	if not tile then
		warn(`SpeedUpgradeController: no {SpeedUpgradeConfig.TILE} tile in the Shop`)
		return
	end
	local productId = MonetizationConfig.DevProducts.SpeedUpgrade or 0
	if productId <= 0 and not RunService:IsStudio() then
		tile.Visible = false
		return
	end

	local background = tile:WaitForChild("Background")
	local current = background:WaitForChild("left") :: TextLabel
	local nextLabel = background:WaitForChild("NextTierLabel") :: TextLabel
	local buyButton = background:WaitForChild("Buy"):FindFirstChildOfClass("TextButton") :: TextButton
	local priceLabel = buttonLabel(buyButton)
	local price = "?"
	if productId > 0 then
		task.spawn(function()
			local robux = ProductPrice.Get(productId)
			if robux then
				price = tostring(robux)
				if priceLabel and count() < SpeedUpgradeConfig.MAX_PURCHASES then
					priceLabel.Text = price
				end
			end
		end)
	else
		price = "0"
	end

	local function redraw()
		local bought = count()
		local maxed = bought >= SpeedUpgradeConfig.MAX_PURCHASES
		current.Text = fill(TEXT.CURRENT, { bonus = bought * SpeedUpgradeConfig.PER_PURCHASE })
		nextLabel.Text = if maxed
			then TEXT.MAX_LABEL
			else fill(TEXT.NEXT, { bonus = (bought + 1) * SpeedUpgradeConfig.PER_PURCHASE })
		if priceLabel then
			priceLabel.Text = if maxed then TEXT.MAX_LABEL else price
		end
	end
	redraw()
	localPlayer:GetAttributeChangedSignal(SpeedUpgradeConfig.ATTRIBUTE):Connect(redraw)

	buyButton.Activated:Connect(function()
		if count() < SpeedUpgradeConfig.MAX_PURCHASES then
			Net:RemoteEvent(RemoteConfig.Shop.RequestSpeedUpgrade.Name):FireServer()
		end
	end)
end

function SpeedUpgradeController.Start()
	keepSpeed()
	task.spawn(wireTile)
end

return SpeedUpgradeController
