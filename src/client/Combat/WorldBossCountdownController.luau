--!strict
--[[
	WorldBossCountdownController

	The row at the top middle that tells everyone when the next world boss
	fight is: "Next BOSS FIGHT in: 4:35" (the words in their own colour), a
	green Skip button with its Robux price beside it, and the boss's name
	underneath. Once the fight is on it reads "BOSS FIGHT in progress!" and the
	Skip button goes away. Skip asks the server to sell the SkipBossWait
	product, which opens the join window for the whole server at once.

	The row hides while the player is in an area fight (HUD.TopCenter.Encounter
	is on screen), in the world boss fight, or during the join window (the
	Invite takes its place). It pops in each time it comes back.

	Reads from Studio: HUD.TopCenter.WorldBossTimer (a Frame with a UIScale):
	  Line
	    Countdown   rich text, COUNTDOWN_TEXT
	    Skip        raised button, Main{TextLabel, RobuxIcon, Price}
	  BossName      the boss's name, under its own UIGradient
	HUD.TopCenter.Encounter is read for Visible. State comes from
	ReplicatedStorage.WorldBossState and the InWorldBoss Player attribute.
	Tunables: WorldBossConfig (COUNTDOWN_TEXT, BOSS_FIGHT_*, SKIP, JUICE).
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

--//Configs
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local WorldBossConfig = require(ReplicatedStorage.Shared.Configs.WorldBossConfig)

--//Packages
local GuiScaleUtils = require(ReplicatedStorage.Shared.Packages.GuiScaleUtils)
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local ProductPrice = require(ReplicatedStorage.Shared.Packages.ProductPrice)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)
local TimeFormat = require(ReplicatedStorage.Shared.Packages.TimeFormat)

--//Combat
local JuiceDirector = require(ReplicatedStorage.Shared.Combat.Juice.JuiceDirector)

--//Controllers
local HUDGate = require(script.Parent.Parent.UI.HUDGate)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local localPlayer = Players.LocalPlayer

local JUICE = WorldBossConfig.JUICE
local SKIP = WorldBossConfig.SKIP
local PRODUCT_ID = MonetizationConfig.DevProducts.SkipBossWait

local WorldBossCountdownController = {}

-- "BOSS FIGHT" in its colour, as rich text for {bossFight}.
local function highlightedWords(): string
	return `<font color="#{WorldBossConfig.BOSS_FIGHT_COLOR:ToHex()}">{WorldBossConfig.BOSS_FIGHT_WORDS}</font>`
end

-- Skip is sold only with a real product, except in Studio, where a 0 is free.
local function canSkip(): boolean
	return PRODUCT_ID > 0 or RunService:IsStudio()
end

function WorldBossCountdownController.Start()
	local state = ReplicatedStorage:WaitForChild("WorldBossState")
	local row = UIRef.Await({ "HUD", "TopCenter", "WorldBossTimer" }) :: GuiObject
	local line = row:WaitForChild("Line")
	local countdown = line:WaitForChild("Countdown") :: TextLabel
	local skip = line:WaitForChild("Skip") :: GuiButton
	local skipMain = skip:WaitForChild("Main")
	local bossName = row:WaitForChild("BossName") :: TextLabel
	local encounter = UIRef.Await({ "HUD", "TopCenter", "Encounter" }) :: GuiObject
	local robuxIcon = skipMain:WaitForChild("RobuxIcon") :: GuiObject
	local priceLabel = skipMain:WaitForChild("Price") :: TextLabel
	local words = highlightedWords()

	-- The price shows once it's known; until then only "SKIP". A failed
	-- lookup (ProductPrice retries the next time it's asked) is tried again
	-- whenever the button comes back.
	local priced = false
	local looking = false
	robuxIcon.Visible = false
	priceLabel.Visible = false
	local function fillPrice()
		if priced or looking then
			return
		end
		looking = true
		task.spawn(function()
			local price = ProductPrice.Get(PRODUCT_ID)
			looking = false
			if not price then
				return
			end
			priced = true
			priceLabel.Text = TextTemplate.Fill(SKIP.PRICE_TEXT, { price = price })
			robuxIcon.Visible = true
			priceLabel.Visible = true
		end)
	end

	local function refreshText()
		local phase = state:GetAttribute("Phase")
		local remaining = (state:GetAttribute("PhaseEndsAt") or 0) - Workspace:GetServerTimeNow()
		local template = WorldBossConfig.COUNTDOWN_TEXT[phase] or ""
		countdown.Text = TextTemplate.Fill(template, { bossFight = words, time = TimeFormat.FormatCountdown(remaining) })
		bossName.Text = string.upper(state:GetAttribute("BossName") or "")
	end

	local function refreshVisibility()
		local phase = state:GetAttribute("Phase")
		local visible = localPlayer:GetAttribute("InWorldBoss") ~= true
			and not encounter.Visible
			and WorldBossConfig.COUNTDOWN_TEXT[phase] ~= nil
		if visible and not HUDGate.IsVisible(row) then
			GuiScaleUtils.Pop(row, JUICE.INVITE_POP_FROM, JUICE.INVITE_POP_TIME)
		end
		HUDGate.SetVisible(row, visible)
		-- Skipping only makes sense while it counts down. The text hugs the
		-- button while it's there and sits centred without it.
		skip.Visible = phase == "Idle" and canSkip()
		if skip.Visible and HUDGate.IsVisible(row) then
			fillPrice()
		end
		countdown.TextXAlignment = if skip.Visible then Enum.TextXAlignment.Right else Enum.TextXAlignment.Center
	end

	local function refresh()
		refreshVisibility()
		refreshText()
	end

	state:GetAttributeChangedSignal("Phase"):Connect(refresh)
	state:GetAttributeChangedSignal("BossName"):Connect(refreshText)
	localPlayer:GetAttributeChangedSignal("InWorldBoss"):Connect(refreshVisibility)
	encounter:GetPropertyChangedSignal("Visible"):Connect(refreshVisibility)

	skip.Activated:Connect(function()
		JuiceDirector.PlaySound(JUICE.BUTTON_SOUND)
		Net:RemoteEvent(RemoteConfig.WorldBoss.RequestSkip.Name):FireServer()
	end)

	local sinceRefresh = 0
	RunService.Heartbeat:Connect(function(dt)
		sinceRefresh += dt
		if sinceRefresh >= WorldBossConfig.COUNTDOWN_REFRESH then
			sinceRefresh = 0
			refreshText()
		end
	end)

	refresh()
end

return WorldBossCountdownController
