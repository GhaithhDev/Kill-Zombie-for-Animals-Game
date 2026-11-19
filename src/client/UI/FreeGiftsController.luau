--[[
	FreeGiftsController

	Drives Main.Frames.FreeGifts (opened from the HUD.LeftIcons.Spin tile
	through PopupController's ToggleButton), the tile's countdown and its badge
	(how many spins are ready, NoticeCount), and the Main.Frames.GiftSpin strip.

	Each tier card is matched to a FreeGiftsConfig tier by its IntervalMinutes
	attribute and filled with one RewardTemplate clone per pool entry. Spinning
	asks FreeGiftsService, which picks the reward and pays it as the strip
	lands; the strip scrolls onto the entry it picked, and the toast waits for
	it so the result isn't spoiled.

	Reads from StarterGui: Main.Frames.FreeGifts{Tiers.<card>{Rewards, Spin,
	Status}, RewardTemplate}, Main.Frames.GiftSpin{Title, Band.Strip,
	ItemTemplate}, HUD.LeftIcons.Spin.Main{TextLabel, Notice}. Tunables:
	FreeGiftsConfig.
	(Ported from Throw Food for Animals.)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

--//Configs
local FreeGiftsConfig = require(ReplicatedStorage.Shared.Configs.FreeGiftsConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Modules
local ConfettiController = require(script.Parent.Parent.Confetti.ConfettiController)
local HideHUDController = require(script.Parent.HideHUDController)
local NoticeCount = require(script.Parent.NoticeCount)
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)
local PopupController = require(script.Parent.PopupController)
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local UIRef = require(script.Parent.UIRef)

local CLIENT = FreeGiftsConfig.CLIENT
local TEXT = CLIENT.TEXT
local SOUNDS = CLIENT.SOUNDS
local HUD_HOLD = "GiftSpin"
local SPIN_TWEEN_INFO = TweenInfo.new(FreeGiftsConfig.SpinSeconds, CLIENT.SPIN_EASING_STYLE, Enum.EasingDirection.Out)

local FreeGiftsController = {}

local frame: Frame
local slotTemplate: Frame
local overlay: Frame
local overlayTitle: TextLabel
local strip: Frame
local itemTemplate: Frame
local hudSpin: GuiObject
local hudTimer: TextLabel
local notificationController

local cards: { [number]: Frame } = {}
-- Server time each tier unlocks at; nil until the first status lands.
local readyAt: { [number]: number } = {}
-- [tierIndex][entryIndex] = the Pet an area entry will pay.
local rolls: { [number]: { [number]: any } } = {}
local wasReady: { [number]: boolean } = {}
local statusLoaded = false
local busy = false

local function formatCountdown(totalSeconds: number): string
	totalSeconds = math.max(0, math.ceil(totalSeconds))
	local hours = totalSeconds // 3600
	local minutes = (totalSeconds % 3600) // 60
	local seconds = totalSeconds % 60
	if hours > 0 then
		return string.format("%d:%02d:%02d", hours, minutes, seconds)
	end
	return string.format("%d:%02d", minutes, seconds)
end

local function entryReward(tierIndex: number, entryIndex: number)
	return (rolls[tierIndex] or {})[entryIndex] or FreeGiftsConfig.Tiers[tierIndex].Pool[entryIndex].Reward
end

local function remainingFor(tierIndex: number): number?
	local at = readyAt[tierIndex]
	return at and math.max(0, at - Workspace:GetServerTimeNow())
end

local function fillTier(tierIndex: number)
	local card = cards[tierIndex]
	local container = card and card:FindFirstChild("Rewards")
	if not container then
		return
	end
	for _, child in container:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end

	local tier = FreeGiftsConfig.Tiers[tierIndex]
	for entryIndex in tier.Pool do
		local display = FreeGiftsConfig.GetSlotDisplay(entryReward(tierIndex, entryIndex))
		local slot = slotTemplate:Clone() :: any
		slot.Name = `Entry{entryIndex}`
		slot.LayoutOrder = entryIndex
		slot.ItemImage.Image = display.Image
		slot.Amount.Text = display.Amount
		slot.Duration.Text = display.Duration
		slot.Chance.Text = FreeGiftsConfig.FormatChance(FreeGiftsConfig.GetChance(tier, entryIndex))
		slot.Chance.TextColor3 = display.Color
		slot.Splash.BackgroundColor3 = display.Color
		slot.Visible = true
		slot.Parent = container
	end
end

local function fillAllTiers()
	for tierIndex in cards do
		fillTier(tierIndex)
	end
end

-- The button carries both looks - a ReadyColor / NotReadyColor gradient on
-- Main and a matching shade under it - and exactly one of each is on.
local function styleSpinButton(card: Frame, ready: boolean, text: string)
	local spin = card:FindFirstChild("Spin") :: any
	if not spin then
		return
	end
	local main = spin.Main
	main.ReadyColor.Enabled = ready
	main.NotReadyColor.Enabled = not ready
	spin.ReadyShade.Visible = ready
	spin.NotReadyShade.Visible = not ready
	main.TextLabel.Text = text
end

local function applyState()
	if not statusLoaded then
		return
	end

	local readyCount = 0
	local soonest: number? = nil
	for tierIndex, tier in FreeGiftsConfig.Tiers do
		local remaining = remainingFor(tierIndex) or 0
		local ready = remaining <= 0
		if ready then
			readyCount += 1
		elseif not soonest or remaining < soonest then
			soonest = remaining
		end

		local card = cards[tierIndex] :: any
		if card then
			styleSpinButton(card, ready, if ready then TEXT.SPIN else formatCountdown(remaining))
			card.Status.Text = if ready then TEXT.READY else TEXT.NEXT
		end

		if ready and wasReady[tierIndex] == false and notificationController then
			notificationController.Show("success", TextTemplate.Fill(TEXT.NOW_READY, { minutes = tier.IntervalMinutes }))
		end
		wasReady[tierIndex] = ready
	end

	local notice = hudSpin:FindFirstChild("Notice", true)
	if notice and notice:IsA("ImageLabel") then
		NoticeCount.Set(notice, readyCount)
	end
	hudTimer.Text = if readyCount > 0 then TEXT.READY else formatCountdown(soonest or 0)
end

local function refreshStatus(): boolean
	local ok, status = pcall(Net.Invoke, Net, RemoteConfig.FreeGifts.GetStatus.Name)
	if not ok or not status then
		return false
	end

	local now = Workspace:GetServerTimeNow()
	-- Rebuilt, not merged: every spin and every new biome re-rolls on the server.
	table.clear(rolls)
	for tierIndex, tierStatus in status.Tiers do
		local tier = FreeGiftsConfig.Tiers[tierIndex]
		if tier then
			readyAt[tierIndex] = now + tierStatus.RemainingSeconds
			local tierRolls = {}
			for _, rolled in tierStatus.Rolled or {} do
				local entry = tier.Pool[rolled.Entry]
				if entry and rolled.Name then
					tierRolls[rolled.Entry] = { Type = "Pet", Name = rolled.Name }
				end
			end
			rolls[tierIndex] = tierRolls
		end
	end

	statusLoaded = true
	fillAllTiers()
	applyState()
	return true
end

local function pickWeighted(pool: { FreeGiftsConfig.PoolEntry }): number
	local total = 0
	for _, entry in pool do
		total += entry.Weight
	end
	local roll = math.random() * total
	for entryIndex, entry in pool do
		roll -= entry.Weight
		if roll <= 0 then
			return entryIndex
		end
	end
	return #pool
end

-- Animals and long boosts get the bigger fanfare.
local function isRare(reward: any): boolean
	if reward.Type == "Pet" then
		return true
	end
	return reward.Type == "MoneyBoost" and (reward.DurationMinutes or 0) >= CLIENT.RARE_BOOST_MINUTES
end

local function playSfx(name: string): Sound?
	return SoundController.PlayLocalSound(SoundService.SFX:FindFirstChild(name) :: Sound?)
end

local function makeStripItem(display: FreeGiftsConfig.SlotDisplay, order: number): Frame
	local item = itemTemplate:Clone() :: any
	item.Name = `Item{order}`
	item.LayoutOrder = order
	item.ItemImage.Image = display.Image
	item.NameLabel.Text = display.Name
	item.NameLabel.TextColor3 = display.Color
	item.SubLabel.Text = display.Sub
	item.Visible = true
	item.Parent = strip
	return item
end

-- Scrolls the strip onto the reward the server already picked. The filler
-- entries are drawn from the tier's own pool at its own odds, so the strip
-- looks like the panel the player just read.
local function playStrip(tierIndex: number, wonReward: any)
	for _, child in strip:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end

	local pool = FreeGiftsConfig.Tiers[tierIndex].Pool
	local winner: Frame
	for position = 1, CLIENT.STRIP_LENGTH do
		if position == CLIENT.WIN_POSITION then
			winner = makeStripItem(FreeGiftsConfig.GetSlotDisplay(wonReward), position)
		else
			makeStripItem(FreeGiftsConfig.GetSlotDisplay(entryReward(tierIndex, pickWeighted(pool))), position)
		end
	end

	HideHUDController.SetHold(HUD_HOLD, true)
	overlayTitle.Text = TEXT.ROLLING
	strip.Position = UDim2.fromScale(0.5, 0.5)
	overlay.Visible = true
	task.wait() -- let the list layout size the entries before measuring them

	-- Strip's left edge sits on the marker, so entry n's centre is (n - 0.5)
	-- widths to its right.
	local width = winner.AbsoluteSize.X
	strip.Position = UDim2.new(0.5, -0.5 * width, 0.5, 0)
	local jitter = (math.random() * 2 - 1) * CLIENT.LANDING_JITTER * width
	local tween = TweenService:Create(strip, SPIN_TWEEN_INFO, {
		Position = UDim2.new(0.5, -(CLIENT.WIN_POSITION - 0.5) * width + jitter, 0.5, 0),
	})

	-- A tick each time a new entry crosses the marker, so they slow down with
	-- the strip. The marker sits -offset pixels from the strip's left edge.
	local entryUnderMarker = 1
	local tickConnection = RunService.RenderStepped:Connect(function()
		local entry = math.floor(-strip.Position.X.Offset / width) + 1
		if entry ~= entryUnderMarker then
			entryUnderMarker = entry
			local tickSound = playSfx(SOUNDS.Tick)
			if tickSound then
				tickSound.PlaybackSpeed = CLIENT.TICK_PITCH_MIN + math.random() * (CLIENT.TICK_PITCH_MAX - CLIENT.TICK_PITCH_MIN)
			end
		end
	end)

	playSfx(SOUNDS.Start)
	tween:Play()
	tween.Completed:Wait()
	tickConnection:Disconnect()

	playSfx(SOUNDS.Land)
	if isRare(wonReward) then
		playSfx(SOUNDS.Rare)
	end
	overlayTitle.Text = TEXT.WON
	local scale = winner:FindFirstChildOfClass("UIScale")
	if scale then
		TweenService:Create(scale, CLIENT.WIN_PULSE_INFO, { Scale = CLIENT.WIN_PULSE_SCALE }):Play()
	end
	task.wait(CLIENT.RESULT_HOLD_SECONDS)

	overlay.Visible = false
	HideHUDController.SetHold(HUD_HOLD, false)
end

local function onSpinPressed(tierIndex: number)
	if busy or not statusLoaded or (remainingFor(tierIndex) or 1) > 0 then
		return
	end
	busy = true

	local ok, result = pcall(Net.Invoke, Net, RemoteConfig.FreeGifts.Spin.Name, tierIndex)
	if ok and result then
		-- Stopped locally right away so the button can't be pressed again
		-- while the strip plays; refreshStatus below brings the server's figure.
		readyAt[tierIndex] = Workspace:GetServerTimeNow() + FreeGiftsConfig.Tiers[tierIndex].IntervalMinutes * 60
		applyState()

		PopupController.Close(frame)
		local played, err = pcall(playStrip, tierIndex, result.Reward)
		if not played then
			warn(`FreeGiftsController: spin strip failed: {err}`)
			overlay.Visible = false
			HideHUDController.SetHold(HUD_HOLD, false)
		end
		ConfettiController.Play()
		if notificationController then
			notificationController.Show("success", TextTemplate.Fill(TEXT.RESULT_TOAST, { label = result.Label }))
		end
		refreshStatus()
		PopupController.Open(frame)
	elseif not ok then
		warn(`FreeGiftsController: spinning tier {tierIndex} failed: {result}`)
		refreshStatus()
	end

	busy = false
end

local function collectCards()
	local intervalToIndex = {}
	for tierIndex, tier in FreeGiftsConfig.Tiers do
		intervalToIndex[tier.IntervalMinutes] = tierIndex
	end

	for _, card in frame:WaitForChild("Tiers"):GetChildren() do
		if not card:IsA("Frame") then
			continue
		end
		local interval = card:GetAttribute("IntervalMinutes")
		local tierIndex = interval and intervalToIndex[interval]
		if not tierIndex then
			warn(`FreeGiftsController: {card.Name} has IntervalMinutes={tostring(interval)} with no matching tier`)
			card.Visible = false
			continue
		end
		cards[tierIndex] = card
		local spinButton = card:WaitForChild("Spin") :: GuiButton
		spinButton.Activated:Connect(function()
			onSpinPressed(tierIndex)
		end)
	end

	for tierIndex, tier in FreeGiftsConfig.Tiers do
		if not cards[tierIndex] then
			warn(`FreeGiftsController: no card for the {tier.IntervalMinutes} minute tier`)
		end
	end
end

function FreeGiftsController.Start(Controllers)
	notificationController = Controllers and Controllers.NotificationController

	frame = UIRef.Await({ "Main", "Frames", "FreeGifts" }) :: Frame
	slotTemplate = frame:WaitForChild("RewardTemplate") :: Frame
	slotTemplate.Visible = false

	overlay = UIRef.Await({ "Main", "Frames", "GiftSpin" }) :: Frame
	overlay.Visible = false
	overlayTitle = overlay:WaitForChild("Title") :: TextLabel
	strip = overlay:WaitForChild("Band"):WaitForChild("Strip") :: Frame
	itemTemplate = overlay:WaitForChild("ItemTemplate") :: Frame
	itemTemplate.Visible = false

	hudSpin = UIRef.Await(CLIENT.HUD_TILE_PATH) :: GuiObject
	hudTimer = hudSpin:WaitForChild("Main"):WaitForChild("TextLabel") :: TextLabel

	collectCards()

	-- The server re-rolls every area entry before BestArea replicates, so the
	-- slots re-ask for their status when it moves.
	PlayerDataClient.Observe("BestArea", function()
		if statusLoaded then
			refreshStatus()
		end
	end)

	task.spawn(function()
		-- GetStatus answers nil until the server has loaded the profile.
		while not refreshStatus() do
			task.wait(CLIENT.STATUS_RETRY_SECONDS)
		end
		while true do
			task.wait(CLIENT.TICK_INTERVAL)
			applyState()
		end
	end)
end

return FreeGiftsController
