--[[
	WorldBossHudController

	Drives the world boss UI, which is authored in Studio under
	StarterGui.HUD.WorldBoss; this only fills in text, shows and hides things,
	and moves the health bar. It also keeps HUD.BossAriveTimer's text counting
	down for everyone (COUNTDOWN_TEXT). Everything it shows comes from
	ReplicatedStorage.WorldBossState, the boss model's attributes, the local
	player's InWorldBoss / WorldBossDamage attributes and the Leaderboard remote.

	  HUD.WorldBoss
	    Invite        not in the fight, while one is coming or running
	      Title, Status, Join
	    BossBar       in the fight
	      BossName, Timer, Bar { Trail, Fill, HealthText }
	    Leaderboard   in the fight
	      Rows { RowTemplate (cloned once per leaderboard place) }, MyDamage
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
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local TimeFormat = require(ReplicatedStorage.Shared.Packages.TimeFormat)
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

--//Combat
local JuiceDirector = require(ReplicatedStorage.Shared.Combat.Juice.JuiceDirector)

--//Controllers
local UIRef = require(script.Parent.Parent.UI.UIRef)

local localPlayer = Players.LocalPlayer

local JUICE = WorldBossConfig.JUICE
local OPEN_PHASES = { Warning = true, Intro = true, Fighting = true }
local TIMER_REFRESH = 0.2

local WorldBossHudController = {}

local function formatTime(seconds: number): string
	seconds = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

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
	local bossValue = state:WaitForChild("Boss") :: ObjectValue
	local bossTrove = Trove.new()

	local root = UIRef.Await({ "HUD", "WorldBoss" })
	local invite = root:WaitForChild("Invite") :: Frame
	local inviteTitle = invite:WaitForChild("Title") :: TextLabel
	local inviteStatus = invite:WaitForChild("Status") :: TextLabel
	local joinButton = invite:WaitForChild("Join") :: GuiButton

	local bossBar = root:WaitForChild("BossBar") :: Frame
	local bossName = bossBar:WaitForChild("BossName") :: TextLabel
	local timer = bossBar:WaitForChild("Timer") :: TextLabel
	local bar = bossBar:WaitForChild("Bar")
	local barTrail = bar:WaitForChild("Trail") :: Frame
	local barFill = bar:WaitForChild("Fill") :: Frame
	local healthText = bar:WaitForChild("HealthText") :: TextLabel

	local board = root:WaitForChild("Leaderboard") :: Frame
	local rowsFrame = board:WaitForChild("Rows")
	local rowTemplate = rowsFrame:WaitForChild("RowTemplate") :: TextLabel
	local myDamage = board:WaitForChild("MyDamage") :: TextLabel

	local leaveButton = root:WaitForChild("Leave") :: GuiButton

	local result = root:WaitForChild("Result") :: Frame
	local resultScale = result:FindFirstChildOfClass("UIScale")
	local resultLabels = {
		Defeated = result:WaitForChild("Defeated") :: GuiObject,
		Escaped = result:WaitForChild("Escaped") :: GuiObject,
	}

	local countdownLabel = UIRef.Await({ "HUD", "BossAriveTimer", "TextLabel" }) :: TextLabel

	local rows = {}
	for i = 1, WorldBossConfig.LEADERBOARD_SIZE do
		local row = rowTemplate:Clone()
		row.Name = `Row{i}`
		row.LayoutOrder = i
		row.Text = ""
		row.Visible = true
		row.Parent = rowsFrame
		rows[i] = row
	end

	local function inFight(): boolean
		return localPlayer:GetAttribute("InWorldBoss") == true
	end

	local function updateHealth(animate: boolean)
		local boss = bossValue.Value
		local maxHealth = (boss and boss:GetAttribute("MaxHealth")) or state:GetAttribute("MaxHealth") or 1
		local health = if boss then boss:GetAttribute("Health") or maxHealth else maxHealth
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

	local function updateVisibility()
		local open = OPEN_PHASES[state:GetAttribute("Phase")] == true
		local joined = inFight()
		invite.Visible = not joined and open
		bossBar.Visible = joined
		board.Visible = joined
		leaveButton.Visible = joined and open
	end

	local function updateTimers()
		local phase = state:GetAttribute("Phase")
		local remaining = (state:GetAttribute("PhaseEndsAt") or 0) - Workspace:GetServerTimeNow()
		local name = state:GetAttribute("BossName") or "World Boss"
		inviteTitle.Text = string.upper(name)
		bossName.Text = name

		if phase == "Warning" then
			inviteStatus.Text = `Arrives in {formatTime(remaining)}`
			timer.Text = `Arrives in {formatTime(remaining)}`
		elseif phase == "Intro" then
			inviteStatus.Text = "Is here! Join the fight!"
			timer.Text = formatTime(WorldBossConfig.FIGHT_TIME)
		elseif phase == "Fighting" then
			inviteStatus.Text = `Is here! {formatTime(remaining)} left`
			timer.Text = formatTime(remaining)
		else
			timer.Text = ""
		end

		-- Time until the boss arrives while it's coming, until it escapes
		-- while it's here.
		local untilNext = remaining
		if phase == "Idle" then
			untilNext += WorldBossConfig.WARNING_TIME
		elseif phase == "Intro" then
			untilNext += WorldBossConfig.FIGHT_TIME
		end
		local template = WorldBossConfig.COUNTDOWN_TEXT[phase] or ""
		countdownLabel.Text = string.gsub(template, "{time}", TimeFormat.FormatDuration(math.ceil(untilNext)))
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

	local function watchBoss()
		bossTrove:Clean()
		local boss = bossValue.Value
		if boss then
			bossTrove:Connect(boss:GetAttributeChangedSignal("Health"), function()
				updateHealth(true)
			end)
		end
		updateHealth(false)
	end

	local function updateMyDamage()
		myDamage.Text = `You: {NumberFormat.Format(localPlayer:GetAttribute("WorldBossDamage") or 0)}`
	end

	bossValue.Changed:Connect(watchBoss)
	state:GetAttributeChangedSignal("Phase"):Connect(function()
		local phase = state:GetAttribute("Phase")
		updateVisibility()
		updateTimers()
		if phase == "Defeated" or phase == "Escaped" then
			showResult(phase)
		elseif phase == "Warning" then
			for _, row in rows do
				row.Text = ""
			end
		end
	end)
	localPlayer:GetAttributeChangedSignal("InWorldBoss"):Connect(updateVisibility)
	localPlayer:GetAttributeChangedSignal("WorldBossDamage"):Connect(updateMyDamage)

	Net:Connect(RemoteConfig.WorldBoss.Leaderboard.Name, function(top)
		for i, row in rows do
			local entry = top[i]
			row.Text = if entry then `{i}. {entry.Name}  {NumberFormat.Format(entry.Damage)}` else ""
		end
	end)

	joinButton.Activated:Connect(function()
		JuiceDirector.PlaySound(JUICE.BUTTON_SOUND)
		Net:RemoteEvent(RemoteConfig.WorldBoss.Join.Name):FireServer()
	end)
	leaveButton.Activated:Connect(function()
		JuiceDirector.PlaySound(JUICE.BUTTON_SOUND)
		Net:RemoteEvent(RemoteConfig.WorldBoss.Leave.Name):FireServer()
	end)

	local sinceTimerUpdate = 0
	RunService.Heartbeat:Connect(function(dt)
		sinceTimerUpdate += dt
		if sinceTimerUpdate >= TIMER_REFRESH then
			sinceTimerUpdate = 0
			updateTimers()
		end
	end)

	watchBoss()
	updateVisibility()
	updateTimers()
	updateMyDamage()
end

return WorldBossHudController
