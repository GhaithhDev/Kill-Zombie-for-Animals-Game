--!strict
--[[
	TomorrowRewardController

	"Come back tomorrow." When the player opens the Roblox menu (the only
	warning a game gets that someone may be leaving) while their next daily
	reward is one worth teasing (a DailyRewardsConfig day with Tease: day 2's
	Huge animal), two things show:
	  - Main.Frames.TomorrowBanner, a line along the top of the screen, which
	    the menu doesn't cover, so even a player who leaves at once reads it:
	    "Come back tomorrow: a FREE Huge Panda!" It pops in and pulses until the
	    menu closes, then fades.
	  - Main.Frames.TomorrowReward, the popup they find if they close the menu:
	    the animal, darkened as still locked, its name, and a countdown to when
	    it can be claimed. Its OK button closes it.
	Neither shows while the leave reward's popup is up (it has the moment),
	and the popup shows once a session.

	Reads from StarterGui.Main: Frames.TomorrowBanner (a TextLabel with a
	UIScale), Frames.TomorrowReward (Message, Rewards.Animal{Icon.Image,
	Label}, Rewards.Countdown.Label, OkButton). Tunables: DailyRewardsConfig
	(TOMORROW).
]]

--//Services
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

--//Configs
local DailyRewardsConfig = require(ReplicatedStorage.Shared.Configs.DailyRewardsConfig)

--//Packages
local TimeFormat = require(ReplicatedStorage.Shared.Packages.TimeFormat)

--//Controllers
local DailyRewardsController = require(script.Parent.DailyRewardsController)
local IntroGate = require(script.Parent.IntroGate)
local RaisedButton = require(script.Parent.RaisedButton)
local UIRef = require(script.Parent.UIRef)

local TOMORROW = DailyRewardsConfig.TOMORROW

local TomorrowRewardController = {}

local popupController
local banner: TextLabel? = nil
local bannerScale: UIScale? = nil
local popup: Frame? = nil
local popupShown = false
local leaveReward: GuiObject? = nil
local pulse: Tween? = nil
-- Bumped by every show and hide, so a delayed pulse from an older show
-- never starts after the banner began hiding.
local bannerGeneration = 0
local countdown: RBXScriptConnection? = nil


-- The reward worth teasing that the player can claim next, its label, its
-- picture and the seconds until then; nil when there's none.
local function upcomingTease(): (DailyRewardsConfig.DailyReward?, string, string, number)
	local _, reward, seconds = DailyRewardsController.GetUpcoming()
	if not reward or not reward.Tease then
		return nil, "", "", 0
	end
	-- The card shows tonight's roll, but an animal day is re-rolled on the next
	-- join, so tomorrow's can't be promised by name. Its picture stays.
	local image, label = DailyRewardsConfig.GetDisplay(reward)
	if reward.Type == "Pet" or reward.Type == "AreaPet" then
		label = DailyRewardsConfig.MysteryLabel(reward.Size)
	end
	return reward, label, image, seconds
end

local function leaveRewardIsUp(): boolean
	return leaveReward ~= nil and leaveReward.Visible
end

local function showBanner(label: string)
	if not banner or not bannerScale then
		return
	end
	bannerGeneration += 1
	local generation = bannerGeneration
	banner.Text = (TOMORROW.BANNER:gsub("{reward}", label))
	banner.TextTransparency = 0
	banner.Visible = true
	bannerScale.Scale = TOMORROW.BANNER_POP_FROM
	TweenService:Create(bannerScale, TweenInfo.new(TOMORROW.BANNER_POP_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Scale = 1,
	}):Play()
	task.delay(TOMORROW.BANNER_POP_TIME, function()
		if generation == bannerGeneration and banner and banner.Visible and bannerScale then
			pulse = TweenService:Create(
				bannerScale,
				TweenInfo.new(TOMORROW.BANNER_PULSE_TIME, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
				{ Scale = TOMORROW.BANNER_PULSE_SCALE }
			)
			;(pulse :: Tween):Play()
		end
	end)
end

local function hideBanner()
	bannerGeneration += 1
	if pulse then
		pulse:Cancel()
		pulse = nil
	end
	local label = banner
	if not label or not label.Visible then
		return
	end
	local fade = TweenService:Create(label, TweenInfo.new(TOMORROW.BANNER_FADE_TIME), { TextTransparency = 1 })
	fade.Completed:Connect(function()
		if label.TextTransparency >= 1 then
			label.Visible = false
		end
	end)
	fade:Play()
end

local function stopCountdown()
	if countdown then
		countdown:Disconnect()
		countdown = nil
	end
end

local function showPopup(label: string, image: string, seconds: number)
	local frame = popup
	if popupShown or not frame or not popupController then
		return
	end
	popupShown = true
	local rewards = frame:FindFirstChild("Rewards") :: Frame
	local animal = rewards:FindFirstChild("Animal") :: Frame
	local picture = (animal:FindFirstChild("Icon") :: Frame):FindFirstChild("Image") :: ImageLabel
	picture.Image = image
	picture.ImageColor3 = TOMORROW.LOCKED_TINT
	;(animal:FindFirstChild("Label") :: TextLabel).Text = (TOMORROW.REWARD_LINE:gsub("{reward}", label))
	;(frame:FindFirstChild("Message") :: TextLabel).Text = TOMORROW.MESSAGE

	local countdownLabel = (rewards:FindFirstChild("Countdown") :: Frame):FindFirstChild("Label") :: TextLabel
	local readyAt = os.clock() + seconds
	stopCountdown()
	countdown = RunService.Heartbeat:Connect(function()
		countdownLabel.Text = (TOMORROW.COUNTDOWN:gsub("{time}", TimeFormat.FormatClockLong(readyAt - os.clock())))
	end)
	popupController.Open(frame)
end

local function onMenuOpened()
	if IntroGate.IsActive() then
		return
	end
	-- After the leave reward has had its turn to open (LeaveRewardConfig.SHOW_DELAY).
	task.delay(TOMORROW.SHOW_DELAY, function()
		if not GuiService.MenuIsOpen or leaveRewardIsUp() then
			return
		end
		local reward, label, image, seconds = upcomingTease()
		if not reward then
			return
		end
		showBanner(label)
		showPopup(label, image, seconds)
	end)
end

function TomorrowRewardController.Start(Controllers)
	popupController = Controllers.PopupController
	UIRef.OnReady({ "Main", "Frames", "TomorrowBanner" }, function(label)
		banner = label :: TextLabel
		bannerScale = label:FindFirstChildOfClass("UIScale")
		label.Visible = false
	end)
	UIRef.OnReady({ "Main", "Frames", "TomorrowReward" }, function(frame)
		popup = frame :: Frame
		frame:GetPropertyChangedSignal("Visible"):Connect(function()
			if not (frame :: GuiObject).Visible then
				stopCountdown()
			end
		end)
		local ok = frame:WaitForChild("OkButton") :: GuiButton
		RaisedButton.SetText(ok, TOMORROW.OK)
		ok.Activated:Connect(function()
			popupController.Close(frame)
		end)
	end)
	UIRef.OnReady({ "Main", "Frames", "LeaveReward" }, function(frame)
		leaveReward = frame :: GuiObject
	end)
	GuiService.MenuOpened:Connect(onMenuOpened)
	GuiService.MenuClosed:Connect(hideBanner)
end

return TomorrowRewardController
