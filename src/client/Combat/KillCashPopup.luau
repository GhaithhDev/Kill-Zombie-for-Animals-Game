--!strict
--[[
	KillCashPopup

	The "+720" a kill pays, shown where the player will notice it: it pops up
	over the kill, floats up a little while it hangs, then arcs across the
	screen into the HUD's Cash counter, shrinking as it goes, and the counter
	kicks as it lands (CashDisplayController.Kick). Its onLand callbacks run
	then, which is when KillCashController lets the counter count the Cash up.

	A kill while a popup is still hanging adds to that one instead of making
	another: the amount grows and it punches bigger, and it hangs on until
	kills stop coming for HANG_TIME (at most MAX_HANG in all). So a fast gun's
	stream of kills reads as one growing number, not a cloud of them.

	A kill off screen starts its popup over the player. With the HUD hidden
	(Tab, Hide GUI, a cutscene) it lands at once, so the Cash never waits on a
	popup nobody can see.

	Reads from StarterGui.HUD: CashPopups (a full-screen, see-through Frame)
	and its hidden Template (a Frame with a UIScale, an Icon and an Amount
	TextLabel). Tunables: KillCashConfig.POPUP.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

--//Configs
local KillCashConfig = require(ReplicatedStorage.Shared.Configs.KillCashConfig)

--//Packages
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Modules
local BigNumber = require(ReplicatedStorage.Shared.Modules.BigNumber)

--//Controllers
local CashDisplayController = require(script.Parent.Parent.UI.CashDisplayController)
local HideHUDController = require(script.Parent.Parent.UI.HideHUDController)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local POPUP = KillCashConfig.POPUP

local KillCashPopup = {}

type Popup = {
	Gui: GuiObject,
	Label: TextLabel,
	Scale: UIScale,
	PopTween: Tween?,
	BaseScale: number,
	Amount: number,
	OnLand: { () -> () },
	Start: Vector2, -- screen pixels it popped up at
	SpawnedAt: number,
	HangUntil: number,
}

local container: GuiObject? = nil
local template: GuiObject? = nil
-- The popup still hanging over its kill, which new kills add to.
local hanging: Popup? = nil

local function formatAmount(amount: number): string
	return TextTemplate.Fill(POPUP.TEXT, { amount = BigNumber.Format(BigNumber.New(amount)) })
end

-- Where on screen (pixels, GUI inset ignored) a popup for a kill at
-- `worldPosition` starts: over the kill, or over the player when the kill is
-- off screen.
local function startPoint(worldPosition: Vector3): Vector2
	local camera = Workspace.CurrentCamera
	local lift = Vector3.yAxis * POPUP.START_HEIGHT
	local viewport = camera.ViewportSize
	local point, inFront = camera:WorldToViewportPoint(worldPosition + lift)
	if inFront and point.X >= 0 and point.X <= viewport.X and point.Y >= 0 and point.Y <= viewport.Y then
		return Vector2.new(point.X, point.Y)
	end
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		local overPlayer = camera:WorldToViewportPoint(root.Position + lift)
		return Vector2.new(overPlayer.X, overPlayer.Y)
	end
	return viewport / 2
end

-- Whether the popups can be seen at all (the HUD isn't hidden or leaving).
local function visible(gui: GuiObject): boolean
	local screen = gui:FindFirstAncestorOfClass("ScreenGui")
	return gui.Visible and (screen == nil or screen.Enabled) and not HideHUDController.IsHidden()
end

local function place(popup: Popup, point: Vector2)
	local origin = (container :: GuiObject).AbsolutePosition
	popup.Gui.Position = UDim2.fromOffset(point.X - origin.X, point.Y - origin.Y)
end

local function land(popup: Popup)
	popup.Gui:Destroy()
	CashDisplayController.Kick()
	for _, callback in popup.OnLand do
		task.spawn(callback)
	end
end

-- Pops it in from nothing (a new popup) or punches it bigger (a kill added).
local function popIn(popup: Popup, fresh: boolean)
	if popup.PopTween then
		popup.PopTween:Cancel()
	end
	popup.Scale.Scale = if fresh then 0 else popup.BaseScale * POPUP.POP_SCALE
	local tween = TweenService:Create(
		popup.Scale,
		TweenInfo.new(POPUP.POP_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Scale = popup.BaseScale }
	)
	popup.PopTween = tween
	tween:Play()
end

-- The flight from where it hung into the counter, on a quadratic arc.
local function fly(popup: Popup, from: Vector2)
	local started = os.clock()
	-- Stops any pop still settling, so the flight owns the scale.
	if popup.PopTween then
		popup.PopTween:Cancel()
		popup.PopTween = nil
	end
	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function()
		local target = CashDisplayController.IconCenter()
		local linear = math.min(1, (os.clock() - started) / POPUP.FLY_TIME)
		-- The HUD hiding mid-flight would slide the counter away under it.
		if not target or linear >= 1 or not popup.Gui.Parent or not visible(container :: GuiObject) then
			connection:Disconnect()
			land(popup)
			return
		end
		local t = TweenService:GetValue(linear, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		local height = Workspace.CurrentCamera.ViewportSize.Y
		local control = (from + target) / 2 - Vector2.new(0, POPUP.ARC_HEIGHT * height)
		local point = from:Lerp(control, t):Lerp(control:Lerp(target, t), t)
		place(popup, point)
		popup.Scale.Scale = popup.BaseScale * (1 + (POPUP.END_SCALE - 1) * t)
	end)
end

-- Hangs over the kill, floating up, until no kill has added to it for
-- HANG_TIME (or MAX_HANG has passed), then flies.
local function hang(popup: Popup)
	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function()
		local now = os.clock()
		local rise = math.min(1, (now - popup.SpawnedAt) / POPUP.HANG_TIME)
		local lift = POPUP.RISE * Workspace.CurrentCamera.ViewportSize.Y * (1 - (1 - rise) ^ 2)
		local point = popup.Start - Vector2.new(0, lift)
		place(popup, point)
		if not popup.Gui.Parent or not visible(container :: GuiObject) then
			connection:Disconnect()
			if hanging == popup then
				hanging = nil
			end
			land(popup)
			return
		end
		if now >= popup.HangUntil then
			connection:Disconnect()
			if hanging == popup then
				hanging = nil
			end
			fly(popup, point)
		end
	end)
end

-- Shows a kill's Cash flying into the counter; `onLand` runs when it lands
-- (at once if the popups can't be seen).
function KillCashPopup.Show(worldPosition: Vector3, amount: number, isBoss: boolean, onLand: () -> ())
	local holder, source = container, template
	if not (holder and source and visible(holder)) then
		CashDisplayController.Kick()
		task.spawn(onLand)
		return
	end

	local now = os.clock()
	local current = hanging
	if current and current.Gui.Parent then
		current.Amount += amount
		current.Label.Text = formatAmount(current.Amount)
		table.insert(current.OnLand, onLand)
		current.HangUntil = math.min(current.SpawnedAt + POPUP.MAX_HANG, now + POPUP.HANG_TIME)
		if isBoss then
			-- A boss's payout reads big even when it joins a zombie's popup.
			current.BaseScale = math.max(current.BaseScale, POPUP.BOSS_SCALE)
		end
		popIn(current, false)
		return
	end

	local gui = source:Clone()
	local label = gui:FindFirstChild("Amount", true)
	local scale = gui:FindFirstChildOfClass("UIScale")
	if not (label and label:IsA("TextLabel") and scale) then
		-- A template missing its pieces lands at once rather than erroring.
		gui:Destroy()
		CashDisplayController.Kick()
		task.spawn(onLand)
		return
	end
	local popup: Popup = {
		Gui = gui,
		Label = label,
		Scale = scale,
		PopTween = nil,
		BaseScale = if isBoss then POPUP.BOSS_SCALE else 1,
		Amount = amount,
		OnLand = { onLand },
		Start = startPoint(worldPosition),
		SpawnedAt = now,
		HangUntil = now + POPUP.HANG_TIME,
	}
	popup.Label.Text = formatAmount(amount)
	gui.Name = "CashPopup"
	gui.Visible = true
	place(popup, popup.Start)
	gui.Parent = holder
	hanging = popup
	popIn(popup, true)
	hang(popup)
end

function KillCashPopup.Start()
	UIRef.OnReady({ "HUD", "CashPopups" }, function(found)
		container = found :: GuiObject
		template = (found :: GuiObject):WaitForChild("Template") :: GuiObject
	end)
end

return KillCashPopup
