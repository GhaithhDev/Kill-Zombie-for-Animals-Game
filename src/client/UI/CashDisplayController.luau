--[[
	CashDisplayController

	Shows the player's Cash on HUD.Stats.Money.Amount, from the CashMantissa /
	CashExponent attributes the server keeps (CurrencyService).

	Money that's shown arriving some other way can be held back: Hold takes
	an amount off what the label shows, and Release puts it back (with a pop,
	if the label has a UIScale), so a kill's Cash counts up as its "+720"
	lands in the counter instead of jumping the moment the server pays
	(KillCashController).

	Kick is that landing: the amount jolts side to side (the icon can't move:
	Stats lays its rows out with a UIListLayout), the bill icon and amount
	punch bigger, sparks burst out of the icon, and a sound and a buzz
	play. IconCenter tells whatever flies in where to aim.

	Reads from StarterGui.HUD: Stats.Money (the bill icon, an ImageLabel with
	a UIScale and a hidden Spark template, the GuiBurst spark) and its Amount.
	Tunables: CurrencyConfig.CASH_POP, CASH_KICK.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

--//Configs
local CurrencyConfig = require(ReplicatedStorage.Shared.Configs.CurrencyConfig)

--//Packages
local GuiBurst = require(ReplicatedStorage.Shared.Packages.GuiBurst)
local HapticUtils = require(ReplicatedStorage.Shared.Packages.HapticUtils)

--//Modules
local BigNumber = require(ReplicatedStorage.Shared.Modules.BigNumber)

--//Controllers
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local UIRef = require(script.Parent.UIRef)

local localPlayer = Players.LocalPlayer

local CASH_POP = CurrencyConfig.CASH_POP
local CASH_KICK = CurrencyConfig.CASH_KICK

local CashDisplayController = {}

local amountLabel: TextLabel? = nil
local icon: GuiObject? = nil
local amountResting: UDim2 = UDim2.new()
-- Cash already paid but not shown yet.
local held = 0
-- Bumped by each Kick, so an older shake stops where a newer one starts.
local shakeGeneration = 0
local lastKickSound = 0

local function Refresh()
	if not amountLabel then
		return
	end
	local cash = BigNumber.FromParts(localPlayer:GetAttribute("CashMantissa") or 0, localPlayer:GetAttribute("CashExponent") or 0)
	if held > 0 then
		local heldBig = BigNumber.New(held)
		cash = if BigNumber.IsGreaterOrEqual(cash, heldBig) then BigNumber.Subtract(cash, heldBig) else BigNumber.Zero()
	end
	amountLabel.Text = BigNumber.Format(cash)
end

local function pop()
	local scale = amountLabel and amountLabel:FindFirstChildOfClass("UIScale")
	if not scale then
		return
	end
	scale.Scale = CASH_POP.SCALE
	TweenService:Create(scale, TweenInfo.new(CASH_POP.TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

-- Jolts the amount side to side, dying away, by widths of the icon.
local function shake(target: GuiObject, iconWidth: number)
	shakeGeneration += 1
	local generation = shakeGeneration
	local width = iconWidth * CASH_KICK.SHAKE_DISTANCE
	local started = os.clock()
	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function()
		local t = (os.clock() - started) / CASH_KICK.SHAKE_TIME
		if generation ~= shakeGeneration or t >= 1 then
			connection:Disconnect()
			if generation == shakeGeneration then
				target.Position = amountResting
			end
			return
		end
		local phase = t * CASH_KICK.SHAKE_SWINGS * math.pi * 2
		local strength = width * (1 - t)
		target.Position = amountResting + UDim2.fromOffset(math.sin(phase) * strength, math.abs(math.sin(phase)) * strength * 0.5)
	end)
end

local function punch(target: GuiObject)
	local scale = target:FindFirstChildOfClass("UIScale")
	if not scale then
		return
	end
	scale.Scale = CASH_KICK.PUNCH_SCALE
	TweenService:Create(scale, TweenInfo.new(CASH_KICK.PUNCH_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

-- Takes `amount` off the shown Cash until it's released.
function CashDisplayController.Hold(amount: number)
	held += amount
	Refresh()
end

-- Shows `amount` of held Cash again.
function CashDisplayController.Release(amount: number)
	held = math.max(0, held - amount)
	Refresh()
	pop()
end

-- The middle of the bill icon in screen pixels (GUI inset ignored), or nil
-- before the HUD has arrived.
function CashDisplayController.IconCenter(): Vector2?
	if not icon then
		return nil
	end
	return icon.AbsolutePosition + icon.AbsoluteSize / 2
end

-- Something just flew into the counter: shake, punch, sparks, sound, buzz.
function CashDisplayController.Kick()
	local target, label = icon, amountLabel
	if not (target and label) then
		return
	end
	shake(label, target.AbsoluteSize.X)
	punch(target)
	local spark = target:FindFirstChild("Spark")
	if spark and spark:IsA("GuiObject") then
		GuiBurst.Play(spark, target, UDim2.fromScale(0.5, 0.5), CASH_KICK.SPARKS)
	end
	local now = os.clock()
	if now - lastKickSound >= CASH_KICK.SOUND_GAP then
		lastKickSound = now
		SoundController.PlayLocalSound(CASH_KICK.SOUND)
	end
	HapticUtils.Play(CASH_KICK.HAPTIC)
end

function CashDisplayController.Start()
	amountLabel = UIRef.Await({ "HUD", "Stats", "Money", "Amount" }) :: TextLabel
	local money = (amountLabel :: TextLabel).Parent :: GuiObject
	icon = money
	amountResting = (amountLabel :: TextLabel).Position

	localPlayer:GetAttributeChangedSignal("CashMantissa"):Connect(Refresh)
	localPlayer:GetAttributeChangedSignal("CashExponent"):Connect(Refresh)
	Refresh()
end

return CashDisplayController
