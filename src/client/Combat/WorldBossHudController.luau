--[[
	WorldBossHudController

	Drives the world boss UI, which is authored in Studio under
	StarterGui.HUD.WorldBoss and HUD.TopCenter; this only fills in text, shows and hides things,
	and moves the health bar. Everything it shows comes from
	ReplicatedStorage.WorldBossState (its phase, the boss's health, shield and
	objective) and the local player's InWorldBoss attribute. Who did what is
	shown after the fight (WorldBossResultsController), not during it.

	The top middle of the screen is HUD.TopCenter, a UIListLayout stack, so a
	hidden piece takes no room and the Invite pushes HUD.TopCenter.Encounter
	down under it. During the join window the Invite shows whatever the player
	is doing; the countdown row above it is WorldBossCountdownController's.

	  HUD.TopCenter
	    Invite          not in the fight, during the join window (Warning)
	      Title, Status, Join, BossRibbon.CountdownTrack.TimeLeft (shrinks
	      from full to empty over the join window, every frame)
	  HUD.WorldBoss
	    BossBar       in the fight
	      BossName, Timer, Bar { Trail, Fill, HealthText }
	    Objective     in the fight, from the intro: what to do (free the
	                  animals, then attack), with a UIScale
	    Leave         in the fight, until it ends
	    Result        in the fight, when it ends
	      Defeated, Escaped
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

--//Configs
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local WorldBossConfig = require(ReplicatedStorage.Shared.Configs.WorldBossConfig)

--//Packages
local GuiScaleUtils = require(ReplicatedStorage.Shared.Packages.GuiScaleUtils)
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)
local TimeFormat = require(ReplicatedStorage.Shared.Packages.TimeFormat)

--//Combat
local JuiceDirector = require(ReplicatedStorage.Shared.Combat.Juice.JuiceDirector)

--//Controllers
local HUDGate = require(script.Parent.Parent.UI.HUDGate)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local localPlayer = Players.LocalPlayer

local JUICE = WorldBossConfig.JUICE
local OPEN_PHASES = { Warning = true, Intro = true, Fighting = true }

local WorldBossHudController = {}

local formatTime = TimeFormat.FormatCountdown

local function withCommas(value: number): string
	local formatted = tostring(math.floor(value))
	while true do
		local replaced, count = string.gsub(formatted, "^(-?%d+)(%d%d%d)", "%1,%2")
		formatted = replaced
		if count == 0 then
			return formatted
		end
	end
end

function WorldBossHudController.Start()
	local state = ReplicatedStorage:WaitForChild("WorldBossState")

	local root = UIRef.Await({ "HUD", "WorldBoss" })
	local invite = UIRef.Await({ "HUD", "TopCenter", "Invite" }) :: Frame
	local inviteTitle = invite:WaitForChild("Title") :: TextLabel
	local inviteStatus = invite:WaitForChild("Status") :: TextLabel
	local joinButton = invite:WaitForChild("Join") :: GuiButton
	local bossRibbon = invite:FindFirstChild("BossRibbon")
	local countdownTrack = bossRibbon and bossRibbon:FindFirstChild("CountdownTrack")
	local timeLeftBar = countdownTrack and countdownTrack:FindFirstChild("TimeLeft") :: Frame?

	local bossBar = root:WaitForChild("BossBar") :: Frame
	local bossName = bossBar:WaitForChild("BossName") :: TextLabel
	local timer = bossBar:WaitForChild("Timer") :: TextLabel
	local bar = bossBar:WaitForChild("Bar")
	local barTrail = bar:WaitForChild("Trail") :: Frame
	local barFill = bar:WaitForChild("Fill") :: Frame
	local healthText = bar:WaitForChild("HealthText") :: TextLabel
	local fillColor = barFill.BackgroundColor3
	local objective = root:WaitForChild("Objective") :: TextLabel


	local leaveButton = root:WaitForChild("Leave") :: GuiButton

	local result = root:WaitForChild("Result") :: Frame
	local resultScale = result:FindFirstChildOfClass("UIScale")
	local resultLabels = {
		Defeated = result:WaitForChild("Defeated") :: GuiObject,
		Escaped = result:WaitForChild("Escaped") :: GuiObject,
	}



	local function inFight(): boolean
		return localPlayer:GetAttribute("InWorldBoss") == true
	end

	local function updateHealth(animate: boolean)
		local maxHealth = math.max(state:GetAttribute("BossMaxHealth") or 1, 1)
		local health = state:GetAttribute("BossHealth") or maxHealth
		barFill.BackgroundColor3 = if state:GetAttribute("Shielded") then JUICE.SHIELDED_BAR_COLOR else fillColor
		local size = UDim2.fromScale(math.clamp(health / maxHealth, 0, 1), 1)
		healthText.Text = `{withCommas(health)} / {withCommas(maxHealth)}`

		if animate then
			TweenService:Create(barFill, TweenInfo.new(JUICE.HEALTH_FILL_TIME), { Size = size }):Play()
			TweenService:Create(barTrail, TweenInfo.new(
				JUICE.HEALTH_TRAIL_TIME,
				Enum.EasingStyle.Quad,
				Enum.EasingDirection.Out,
				0,
				false,
				JUICE.HEALTH_TRAIL_DELAY
			), { Size = size }):Play()
		else
			barFill.Size = size
			barTrail.Size = size
		end
	end

	-- Pops the Invite in as it appears. The stack follows its UIScale, so
	-- Encounter slides down as it grows in.
	local function showInvite(visible: boolean)
		if visible and not HUDGate.IsVisible(invite) then
			GuiScaleUtils.Pop(invite, JUICE.INVITE_POP_FROM, JUICE.INVITE_POP_TIME)
		end
		HUDGate.SetVisible(invite, visible)
	end

	local function updateVisibility()
		local phase = state:GetAttribute("Phase")
		local joined = inFight()
		showInvite(phase == "Warning" and not joined)
		bossBar.Visible = joined
		leaveButton.Visible = joined and OPEN_PHASES[phase] == true
		objective.Visible = joined and (phase == "Intro" or phase == "Fighting") and state:GetAttribute("ObjectiveTotal") ~= nil
	end

	-- The objective's line: cages left while shielded, then the call to
	-- attack. It pops whenever its text changes.
	local function updateObjective()
		local text = if state:GetAttribute("Shielded")
			then TextTemplate.Fill(WorldBossConfig.OBJECTIVE.RESCUE_TEXT, {
				done = state:GetAttribute("ObjectiveDone") or 0,
				total = state:GetAttribute("ObjectiveTotal") or 0,
			})
			else WorldBossConfig.OBJECTIVE.ATTACK_TEXT
		if objective.Text ~= text then
			objective.Text = text
			if objective.Visible then
				GuiScaleUtils.Pop(objective, 1 + JUICE.OBJECTIVE_POP, JUICE.OBJECTIVE_POP_TIME)
			end
		end
		updateVisibility()
	end

	local function updateTimers()
		local phase = state:GetAttribute("Phase")
		local remaining = (state:GetAttribute("PhaseEndsAt") or 0) - Workspace:GetServerTimeNow()
		local name = state:GetAttribute("BossName") or "World Boss"
		inviteTitle.Text = string.upper(name)
		bossName.Text = name

		if phase == "Warning" then
			local left = { time = formatTime(remaining) }
			inviteStatus.Text = TextTemplate.Fill(WorldBossConfig.INVITE_STATUS_TEXT, left)
			timer.Text = TextTemplate.Fill(WorldBossConfig.WAITING_TIMER_TEXT, left)
		elseif phase == "Intro" then
			local boss = WorldBossConfig.Bosses[state:GetAttribute("BossKey") or ""]
			timer.Text = if boss then formatTime(boss.FightTime) else ""
		elseif phase == "Fighting" then
			timer.Text = formatTime(remaining)
		else
			timer.Text = ""
		end
	end

	local function showResult(phase: string)
		if not inFight() then
			return
		end
		for outcome, label in resultLabels do
			label.Visible = outcome == phase
		end
		result.Visible = true
		if resultScale then
			resultScale.Scale = 0.4
			TweenService:Create(resultScale, TweenInfo.new(JUICE.RESULT_POP_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		end
		if phase == "Defeated" then
			JuiceDirector.PlaySound(JUICE.DEFEATED_SOUND)
		end
		task.delay(WorldBossConfig.END_TIME, function()
			result.Visible = false
		end)
	end

	state:GetAttributeChangedSignal("BossHealth"):Connect(function()
		updateHealth(true)
	end)
	state:GetAttributeChangedSignal("BossMaxHealth"):Connect(function()
		updateHealth(false)
	end)
	for _, name in { "Shielded", "ObjectiveDone", "ObjectiveTotal" } do
		state:GetAttributeChangedSignal(name):Connect(function()
			updateObjective()
			updateHealth(false)
		end)
	end
	state:GetAttributeChangedSignal("Phase"):Connect(function()
		local phase = state:GetAttribute("Phase")
		updateVisibility()
		updateTimers()
		if phase == "Defeated" or phase == "Escaped" then
			showResult(phase)
		end
	end)
	localPlayer:GetAttributeChangedSignal("InWorldBoss"):Connect(updateVisibility)

	joinButton.Activated:Connect(function()
		JuiceDirector.PlaySound(JUICE.BUTTON_SOUND)
		Net:RemoteEvent(RemoteConfig.WorldBoss.Join.Name):FireServer()
	end)
	leaveButton.Activated:Connect(function()
		JuiceDirector.PlaySound(JUICE.BUTTON_SOUND)
		Net:RemoteEvent(RemoteConfig.WorldBoss.Leave.Name):FireServer()
	end)

	-- The Invite's bar: the share of the join window still left.
	local function updateInviteBar()
		if not timeLeftBar then
			return
		end
		local share = 0
		if state:GetAttribute("Phase") == "Warning" then
			local remaining = (state:GetAttribute("PhaseEndsAt") or 0) - Workspace:GetServerTimeNow()
			share = math.clamp(remaining / WorldBossConfig.WARNING_TIME, 0, 1)
		end
		timeLeftBar.Size = UDim2.new(share, 0, timeLeftBar.Size.Y.Scale, timeLeftBar.Size.Y.Offset)
	end

	local sinceTimerUpdate = 0
	RunService.Heartbeat:Connect(function(dt)
		if invite.Visible then
			updateInviteBar()
		end
		sinceTimerUpdate += dt
		if sinceTimerUpdate >= WorldBossConfig.COUNTDOWN_REFRESH then
			sinceTimerUpdate = 0
			updateTimers()
		end
	end)

	updateHealth(false)
	updateObjective()
	updateVisibility()
	updateTimers()
end

return WorldBossHudController
