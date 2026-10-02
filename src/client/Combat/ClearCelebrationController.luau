--[[
	ClearCelebrationController

	The moment an area is cleared (EncounterConfig.JUICE.CLEAR), for players
	standing in it. On the kill that clears it (EncounterContext.FinalKill,
	predicted, so it's on time): time slows, the camera pushes in and shakes,
	and the screen flashes white (Main.ClearFlash). When the server confirms
	the clear, Main.ClearedBanner slams in, holds and fades, with confetti.
	Both are authored in Studio:

	  Main.ClearFlash       a full-screen white Frame, hidden
	  Main.ClearedBanner    a CanvasGroup, hidden, with a UIScale
	    Title, Subtitle     TextLabels
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

--//Configs
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local EncounterConfig = require(ReplicatedStorage.Shared.Configs.EncounterConfig)

--//Combat
local JuiceDirector = require(ReplicatedStorage.Shared.Combat.Juice.JuiceDirector)

--//Controllers
local ConfettiController = require(script.Parent.Parent.Confetti.ConfettiController)
local EncounterController = require(script.Parent.EncounterController)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local localPlayer = Players.LocalPlayer

local AREA_ATTRIBUTE = "CombatArea"
local CLEAR = EncounterConfig.JUICE.CLEAR

local ClearCelebrationController = {}

local function fill(template: string, values: { [string]: any }): string
	return (string.gsub(template, "{(%w+)}", function(key)
		local value = values[key]
		return if value ~= nil then tostring(value) else nil
	end))
end

local function isHere(encounter): boolean
	return encounter.Area == localPlayer:GetAttribute(AREA_ATTRIBUTE)
end

function ClearCelebrationController.Start()
	local context = EncounterController.GetContext()
	local flash = UIRef.Await({ "Main", "ClearFlash" }) :: Frame
	local banner = UIRef.Await({ "Main", "ClearedBanner" }) :: CanvasGroup
	local bannerScale = banner:FindFirstChildOfClass("UIScale")
	local title = banner:WaitForChild("Title") :: TextLabel
	local subtitle = banner:WaitForChild("Subtitle") :: TextLabel

	local finalKillAt = 0
	-- Bumped by each banner, so an older one's fade can't hide a newer one.
	local bannerShown = 0

	context.FinalKill:Connect(function(encounter)
		if not isHere(encounter) then
			return
		end
		finalKillAt = os.clock()
		JuiceDirector.SlowMo(CLEAR.SLOW_SCALE, CLEAR.SLOW_HOLD, CLEAR.SLOW_EASE)
		JuiceDirector.Push(CLEAR.PUSH, CLEAR.PUSH_IN, CLEAR.PUSH_HOLD, CLEAR.PUSH_OUT)
		JuiceDirector.Shake(CLEAR.SHAKE)
		JuiceDirector.PlaySound(CLEAR.KILL_SOUND)

		flash.BackgroundTransparency = CLEAR.FLASH_TRANSPARENCY
		flash.Visible = true
		local fade = TweenService:Create(flash, TweenInfo.new(CLEAR.FLASH_FADE, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			BackgroundTransparency = 1,
		})
		fade.Completed:Once(function(state)
			if state == Enum.PlaybackState.Completed then
				flash.Visible = false
			end
		end)
		fade:Play()
	end)

	local function showBanner(areaName: string)
		bannerShown += 1
		local shown = bannerShown
		local area = AreasConfig.Items[areaName]
		title.Text = CLEAR.BANNER_TITLE
		subtitle.Text = fill(CLEAR.BANNER_SUBTITLE, { area = if area then area.DisplayName else areaName })

		banner.GroupTransparency = 0
		banner.Visible = true
		if bannerScale then
			bannerScale.Scale = CLEAR.BANNER_SLAM_SCALE
			TweenService:Create(bannerScale, TweenInfo.new(CLEAR.BANNER_SLAM_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
				Scale = 1,
			}):Play()
		end
		task.delay(CLEAR.BANNER_SLAM_TIME * 0.5, function()
			if bannerShown == shown then
				JuiceDirector.Shake(CLEAR.BANNER_SHAKE)
				JuiceDirector.PlaySound(CLEAR.BANNER_SOUND)
			end
		end)
		if CLEAR.CONFETTI then
			ConfettiController.Play()
		end

		task.delay(CLEAR.BANNER_SLAM_TIME + CLEAR.BANNER_HOLD, function()
			if bannerShown ~= shown then
				return
			end
			local fade = TweenService:Create(banner, TweenInfo.new(CLEAR.BANNER_FADE), { GroupTransparency = 1 })
			fade.Completed:Once(function()
				if bannerShown == shown then
					banner.Visible = false
				end
			end)
			fade:Play()
		end)
	end

	context.EncounterEnded:Connect(function(encounter, reason)
		if reason ~= "Cleared" or not isHere(encounter) then
			return
		end
		-- After the slow motion has had its moment.
		local delay = math.max(0, finalKillAt + CLEAR.BANNER_DELAY - os.clock())
		task.delay(delay, showBanner, encounter.Area)
	end)
end

return ClearCelebrationController
