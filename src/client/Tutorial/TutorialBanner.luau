--!strict
--[[
	TutorialBanner

	The line across the upper middle of the screen that says what to do next
	(the step's Text) with a smaller hint under it (how, on this device), a
	badge counting the steps ("STEP 2/5") and an icon for the step's kind. It
	pops in whenever its text changes, so a new step is noticed, and fades out
	when the tutorial has nothing to say (a cutscene has the camera, or it's
	over). It sits in its own ScreenGui above the button spotlight, so a
	spotlit step's instruction isn't dimmed with the rest of the screen.

	Reads from Studio: StarterGui.Tutorial.Banner (a hidden CanvasGroup with a
	UIScale, Title and Subtitle TextLabels, StepBadge.Counter (TextLabel) and
	StepIcon (ImageLabel); a clone of Main.RecommendedWeapon). The badge and
	icon are optional.
	Tunables: TutorialConfig.BANNER.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

--//Configs
local TutorialConfig = require(ReplicatedStorage.Shared.Configs.TutorialConfig)

--//Packages
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Controllers
local UIRef = require(script.Parent.Parent.UI.UIRef)

local BANNER = TutorialConfig.BANNER

local TutorialBanner = {}

type Parts = {
	Group: CanvasGroup,
	Scale: UIScale,
	Title: TextLabel,
	Subtitle: TextLabel,
	Counter: TextLabel?,
	Icon: ImageLabel?,
}

local parts: Parts? = nil
local shownStep: TutorialConfig.Step? = nil
local shownSubtitle: string? = nil
local fadeTween: Tween? = nil

local function getParts(): Parts?
	if parts then
		return parts
	end
	local gui = UIRef.PlayerGui():FindFirstChild("Tutorial")
	local group = gui and gui:FindFirstChild("Banner")
	local scale = group and group:FindFirstChildOfClass("UIScale")
	local title = group and group:FindFirstChild("Title")
	local subtitle = group and group:FindFirstChild("Subtitle")
	if not (group and group:IsA("CanvasGroup") and scale and title and title:IsA("TextLabel") and subtitle and subtitle:IsA("TextLabel")) then
		return nil
	end
	local badge = group:FindFirstChild("StepBadge")
	local counter = badge and badge:FindFirstChild("Counter")
	local icon = group:FindFirstChild("StepIcon")
	parts = {
		Group = group,
		Scale = scale,
		Title = title,
		Subtitle = subtitle,
		Counter = if counter and counter:IsA("TextLabel") then counter else nil,
		Icon = if icon and icon:IsA("ImageLabel") then icon else nil,
	}
	return parts
end

local function stopFade()
	if fadeTween then
		fadeTween:Cancel()
		fadeTween = nil
	end
end

-- The step badge, the kind's icon and where the title sits.
local function fillStep(banner: Parts, step: TutorialConfig.Step, hasSubtitle: boolean)
	if banner.Counter then
		local index = table.find(TutorialConfig.Steps, step) or 1
		banner.Counter.Text = TextTemplate.Fill(BANNER.STEP_TEXT, { index = index, count = #TutorialConfig.Steps })
	end
	if banner.Icon then
		banner.Icon.Image = BANNER.KIND_ICONS[step.Kind] or ""
	end
	local layout = if hasSubtitle then BANNER.TITLE_WITH_HINT else BANNER.TITLE_ALONE
	banner.Title.Position = layout.Position
	banner.Title.Size = layout.Size
end

function TutorialBanner.Show(step: TutorialConfig.Step, subtitle: string?)
	local banner = getParts()
	if not banner then
		return
	end
	local changed = step ~= shownStep or subtitle ~= shownSubtitle or not banner.Group.Visible
	shownStep, shownSubtitle = step, subtitle
	if not changed then
		return
	end
	stopFade()
	fillStep(banner, step, subtitle ~= nil)
	banner.Title.Text = step.Text
	banner.Subtitle.Text = subtitle or ""
	banner.Subtitle.Visible = subtitle ~= nil
	banner.Group.GroupTransparency = 0
	banner.Group.Visible = true
	banner.Scale.Scale = BANNER.POP_FROM
	TweenService:Create(banner.Scale, TweenInfo.new(BANNER.POP_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Scale = 1,
	}):Play()
end

function TutorialBanner.Hide()
	local banner = getParts()
	if not banner or not banner.Group.Visible or fadeTween then
		return
	end
	shownStep, shownSubtitle = nil, nil
	local tween = TweenService:Create(banner.Group, TweenInfo.new(BANNER.FADE_TIME), { GroupTransparency = 1 })
	fadeTween = tween
	tween.Completed:Connect(function(state)
		if state == Enum.PlaybackState.Completed and fadeTween == tween then
			fadeTween = nil
			banner.Group.Visible = false
		end
	end)
	tween:Play()
end

return TutorialBanner
