--[[
	WeaponShopController

	Main.Frames.WeaponShop: the next weapon on the ladder, the player's goal.
	It shows that weapon spinning, how its stats compare with the one in hand,
	its price and how close the player's Cash is, and buys it (only the next
	one in Order is offered here; the pads sell any of them;
	WeaponLadderClient.Buy plays the reveal). Once every weapon is owned it
	says so.

	It opens from the HUD icon (HUD.LeftIcons.Weapons),
	or by walking into the stand at the weapon pads: PopupController opens a
	Main.Frames frame while the player stands in the Workspace.Functional.
	OpenFrames part of the same name (WeaponShop).

	  Main.Frames.WeaponShop (authored in Studio)
	    Header.Main { Title, X }
	    Viewport              a ViewportFrame
	    WeaponName
	    Stats { StatTemplate }  a list; StatTemplate is a hidden TextLabel
	    Price
	    Progress { Fill, Text }
	    Buy                   a raised button: Main { TextLabel, ReadyColor,
	                          NotReadyColor }, ReadyShade, NotReadyShade
	    AllOwned              shown once everything is owned
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

--//Configs
local WeaponShopConfig = require(ReplicatedStorage.Shared.Configs.WeaponShopConfig)
local WeaponsConfig = require(ReplicatedStorage.Shared.Configs.WeaponsConfig)

--//Packages
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

--//Combat
local WeaponStats = require(ReplicatedStorage.Shared.Combat.WeaponStats)

--//Controllers
local PopupController = require(script.Parent.Parent.UI.PopupController)
local UIRef = require(script.Parent.Parent.UI.UIRef)
local WeaponLadderClient = require(script.Parent.WeaponLadderClient)

local FRAME = WeaponShopConfig.FRAME

local WeaponShopController = {}

local function fill(template: string, values: { [string]: any }): string
	return (string.gsub(template, "{(%w+)}", function(key)
		local value = values[key]
		return if value ~= nil then tostring(value) else nil
	end))
end

local function formatStat(value: number): string
	if math.abs(value - math.round(value)) < 0.05 then
		return tostring(math.round(value))
	end
	return string.format("%.1f", value)
end

function WeaponShopController.Start()
	local frame = UIRef.Await({ "Main", "Frames", "WeaponShop" }) :: GuiObject
	local icon = UIRef.Await({ "HUD", "LeftIcons", "Weapons" }) :: GuiButton
	local closeButton = frame:WaitForChild("Header"):WaitForChild("Main"):WaitForChild("X") :: GuiButton
	local viewport = frame:WaitForChild("Viewport") :: ViewportFrame
	local nameLabel = frame:WaitForChild("WeaponName") :: TextLabel
	local stats = frame:WaitForChild("Stats")
	local statTemplate = stats:WaitForChild("StatTemplate") :: TextLabel
	local priceLabel = frame:WaitForChild("Price") :: TextLabel
	local progress = frame:WaitForChild("Progress")
	local progressFill = progress:WaitForChild("Fill") :: Frame
	local progressText = progress:WaitForChild("Text") :: TextLabel
	local buyButton = frame:WaitForChild("Buy") :: TextButton
	local buyMain = buyButton:WaitForChild("Main")
	local buyLabel = buyMain:WaitForChild("TextLabel") :: TextLabel
	local allOwned = frame:WaitForChild("AllOwned") :: TextLabel

	PopupController.Register(frame, closeButton, icon)
	statTemplate.Visible = false

	local viewCamera = Instance.new("Camera")
	viewCamera.Parent = viewport
	viewport.CurrentCamera = viewCamera
	local shownId: string? = nil
	local shownModel: Model? = nil
	local centering = CFrame.identity
	local spin = 0
	local busy = false

	-- The next weapon in the viewport, filling it.
	local function showModel(weaponId: string?)
		if shownId == weaponId then
			return
		end
		shownId = weaponId
		if shownModel then
			shownModel:Destroy()
			shownModel = nil
		end
		local config = weaponId and WeaponsConfig.Items[weaponId]
		local template = config and ReplicatedStorage.Shared.Assets.Weapons:FindFirstChild(config.Model)
		if not template then
			return
		end
		local model = template:Clone() :: Model
		model:PivotTo(CFrame.new())
		model.Parent = viewport
		shownModel = model
		local box, size = model:GetBoundingBox()
		-- Spun about its middle, not its handle.
		centering = box:Inverse()
		local distance = math.max(size.X, size.Y, size.Z) * FRAME.VIEW_DISTANCE
		viewCamera.CFrame = CFrame.lookAt(Vector3.new(0, distance * 0.25, distance), Vector3.zero)
	end

	local function refresh()
		local nextId = WeaponLadderClient.GetNext()
		allOwned.Text = FRAME.ALL_OWNED_TEXT
		allOwned.Visible = nextId == nil
		for _, item in { viewport, nameLabel, stats, priceLabel, progress, buyButton } do
			(item :: GuiObject).Visible = nextId ~= nil
		end
		showModel(nextId)
		if not nextId then
			return
		end

		local config = WeaponsConfig.Items[nextId]
		local held = WeaponsConfig.Items[WeaponLadderClient.GetEquipped()] or config
		nameLabel.Text = config.Name
		priceLabel.Text = fill(FRAME.PRICE_TEXT, { price = NumberFormat.Format(config.Price) })

		for _, child in stats:GetChildren() do
			if child:IsA("TextLabel") and child ~= statTemplate then
				child:Destroy()
			end
		end
		local newStats = WeaponStats.Summary(config)
		local oldStats = WeaponStats.Summary(held)
		for index, entry in WeaponShopConfig.STATS do
			local row = statTemplate:Clone()
			row.Name = entry.Stat
			row.LayoutOrder = index
			row.Text = `{entry.Label}: ` .. fill(FRAME.STAT_TEXT, {
				old = formatStat(oldStats[entry.Stat]),
				new = formatStat(newStats[entry.Stat]),
			})
			row.Visible = true
			row.Parent = stats
		end

		local cash = WeaponLadderClient.GetCash()
		local fraction = if config.Price > 0 then math.clamp(cash / config.Price, 0, 1) else 1
		TweenService:Create(progressFill, TweenInfo.new(FRAME.PROGRESS_FILL_TIME), {
			Size = UDim2.fromScale(fraction, 1),
		}):Play()
		progressText.Text = fill(FRAME.PROGRESS_TEXT, {
			cash = NumberFormat.Format(math.min(cash, config.Price)),
			price = NumberFormat.Format(config.Price),
		})
		local affordable = fraction >= 1
		buyLabel.Text = if busy then FRAME.BUYING_TEXT else FRAME.BUY_TEXT
		-- Both looks are authored on the button; exactly one of each is on.
		buyMain.ReadyColor.Enabled = affordable
		buyMain.NotReadyColor.Enabled = not affordable
		buyButton.ReadyShade.Visible = affordable
		buyButton.NotReadyShade.Visible = not affordable
	end

	buyButton.Activated:Connect(function()
		local nextId = WeaponLadderClient.GetNext()
		if busy or not nextId then
			return
		end
		busy = true
		refresh()
		local bought = WeaponLadderClient.Buy(nextId)
		busy = false
		if bought then
			PopupController.Close(frame)
		end
		refresh()
	end)

	WeaponLadderClient.Changed:Connect(refresh)
	local player = game:GetService("Players").LocalPlayer
	player:GetAttributeChangedSignal("CashMantissa"):Connect(refresh)
	player:GetAttributeChangedSignal("CashExponent"):Connect(refresh)

	RunService.RenderStepped:Connect(function(dt)
		if shownModel and frame.Visible then
			spin += math.rad(FRAME.SPIN_SPEED) * dt
			-- Barrel (Handle +Y) across the view, spinning about the vertical.
			shownModel:PivotTo(CFrame.Angles(0, spin, 0) * CFrame.Angles(0, 0, math.pi / 2) * centering)
		end
	end)

	refresh()
end

return WeaponShopController
