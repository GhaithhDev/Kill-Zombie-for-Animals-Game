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

	While the player fights (SetFighting) it slides to the right side of the
	screen and shrinks (BANNER.FIGHT_LAYOUT), out of the fight's way, and
	slides back to where it was authored when the fight ends.

	Reads from Studio: StarterGui.Tutorial.Banner (a hidden CanvasGroup with a
	UIScale, Title and Subtitle TextLabels, StepBadge.Counter (TextLabel) and
	StepIcon (ImageLabel); a clone of the old Main.RecommendedWeapon). The badge and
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

type Layout = { AnchorPoint: Vector2, Position: UDim2, Scale: number }

type Parts = {
	Group: CanvasGroup,
	Scale: UIScale,
	Title: TextLabel,
	Subtitle: TextLabel,
	Counter: TextLabel?,
	Icon: ImageLabel?,
	Home: Layout, -- where it was authored in Studio
}

local parts: Parts? = nil
local shownStep: TutorialConfig.Step? = nil
local shownSubtitle: string? = nil
local shownIcon: string? = nil
local fadeTween: Tween? = nil
local fighting = false
-- The slide between the two places, while it runs.
local moveTweens: { Tween } = {}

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
		Home = { AnchorPoint = group.AnchorPoint, Position = group.Position, Scale = 1 },
	}
	return parts
end

local function stopFade()
	if fadeTween then
		fadeTween:Cancel()
		fadeTween = nil
	end
end

local function moving(): boolean
	for _, tween in moveTweens do
		if tween.PlaybackState == Enum.PlaybackState.Playing then
			return true
		end
	end
	return false
end

local function stopMove()
	for _, tween in moveTweens do
		tween:Cancel()
	end
	table.clear(moveTweens)
end

local function layoutNow(banner: Parts): Layout
	return if fighting then BANNER.FIGHT_LAYOUT else banner.Home
end

-- The step badge, the icon and where the title sits.
local function fillStep(banner: Parts, step: TutorialConfig.Step, hasSubtitle: boolean, icon: string?)
	if banner.Counter then
		local index = table.find(TutorialConfig.Steps, step) or 1
		banner.Counter.Text = TextTemplate.Fill(BANNER.STEP_TEXT, { index = index, count = #TutorialConfig.Steps })
	end
	if banner.Icon then
		banner.Icon.Image = icon or BANNER.KIND_ICONS[step.Kind] or ""
	end
	local layout = if hasSubtitle then BANNER.TITLE_WITH_HINT else BANNER.TITLE_ALONE
	banner.Title.Position = layout.Position
	banner.Title.Size = layout.Size
end

-- `icon` replaces the step kind's icon (an image id).
function TutorialBanner.Show(step: TutorialConfig.Step, subtitle: string?, icon: string?)
	local banner = getParts()
	if not banner then
		return
	end
	local changed = step ~= shownStep or subtitle ~= shownSubtitle or icon ~= shownIcon or not banner.Group.Visible
	shownStep, shownSubtitle, shownIcon = step, subtitle, icon
	if not changed then
		return
	end
	stopFade()
	local appearing = not banner.Group.Visible
	fillStep(banner, step, subtitle ~= nil, icon)
	banner.Title.Text = step.Text
	banner.Subtitle.Text = subtitle or ""
	banner.Subtitle.Visible = subtitle ~= nil
	banner.Group.GroupTransparency = 0
	banner.Group.Visible = true
	local layout = layoutNow(banner)
	if appearing then
		-- Appears straight where it belongs now, not sliding from the last place.
		stopMove()
		banner.Group.AnchorPoint = layout.AnchorPoint
		banner.Group.Position = layout.Position
	elseif moving() then
		-- New text as it slides (a fight starting brings its own hint): the
		-- slide is the movement, a pop on top of it would jolt.
		return
	end
	banner.Scale.Scale = BANNER.POP_FROM * layout.Scale
	TweenService:Create(banner.Scale, TweenInfo.new(BANNER.POP_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Scale = layout.Scale,
	}):Play()
end

-- Slides it to the fight's place (true) or back home (false).
function TutorialBanner.SetFighting(isFighting: boolean)
	if isFighting == fighting then
		return
	end
	fighting = isFighting
	local banner = getParts()
	if not banner then
		return
	end
	local layout = layoutNow(banner)
	stopMove()
	if not banner.Group.Visible or fadeTween then
		-- Nobody sees it move: Show puts it in place as it appears.
		return
	end
	local info = TweenInfo.new(BANNER.MOVE_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
	moveTweens = {
		TweenService:Create(banner.Group, info, { AnchorPoint = layout.AnchorPoint, Position = layout.Position }),
		TweenService:Create(banner.Scale, info, { Scale = layout.Scale }),
	}
	for _, tween in moveTweens do
		tween:Play()
	end
end

function TutorialBanner.Hide()
	local banner = getParts()
	if not banner or not banner.Group.Visible or fadeTween then
		return
	end
	shownStep, shownSubtitle, shownIcon = nil, nil, nil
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
