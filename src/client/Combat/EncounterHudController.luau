--[[
	EncounterHudController

	Drives HUD.TopCenter.Encounter, which is authored in Studio; this only fills in
	text, shows and hides things and moves the boss bar. It follows the fight
	in the area the local player counts as inside (their CombatArea attribute,
	set by the server's AreaPresence).

	  HUD.TopCenter.Encounter  (a UIListLayout stack: the world boss Invite
	                           sits above it during the join window)
	    AreaName
	    Status        the wave or boss line (HUD_TEXT), popped on change;
	                  during a wave, how many of its zombies are left
	    BossBar       while the wave's boss is up
	      BossName, Bar { Fill, HealthText }
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

--//Configs
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local EncounterConfig = require(ReplicatedStorage.Shared.Configs.EncounterConfig)
local EnemiesConfig = require(ReplicatedStorage.Shared.Configs.EnemiesConfig)

--//Packages
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Combat
local JuiceDirector = require(ReplicatedStorage.Shared.Combat.Juice.JuiceDirector)

--//Controllers
local EncounterController = require(script.Parent.EncounterController)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local localPlayer = Players.LocalPlayer

local AREA_ATTRIBUTE = "CombatArea"
local TEXT = EncounterConfig.HUD_TEXT
local JUICE = EncounterConfig.JUICE

local EncounterHudController = {}

local fill = TextTemplate.Fill

local function bossName(areaName: string, wave: number): string
	local area = AreasConfig.Items[areaName]
	local waveConfig = area and area.Waves[wave]
	local boss = waveConfig and waveConfig.Boss and EnemiesConfig.Items[waveConfig.Boss]
	return if boss then boss.Name else ""
end

local function statusText(encounter): string
	local area = AreasConfig.Items[encounter.Area]
	local template = TEXT[encounter.Phase] or ""
	local left = 0
	if encounter.Phase == "Wave" then
		left = EncounterController.GetContext():GetAliveCount(encounter.Id)
		-- None yet: the phase arrives just before its enemies spawn, and
		-- after the last kill until the next phase.
		if left == 0 then
			template = TEXT.WaveStarting
		elseif left == 1 then
			template = TEXT.WaveOneLeft
		end
	end
	return fill(template, {
		wave = encounter.Wave,
		waves = if area then #area.Waves else 0,
		boss = bossName(encounter.Area, encounter.Wave),
		left = left,
	})
end

function EncounterHudController.Start()
	local context = EncounterController.GetContext()

	local root = UIRef.Await({ "HUD", "TopCenter", "Encounter" }) :: Frame
	local areaLabel = root:WaitForChild("AreaName") :: TextLabel
	local status = root:WaitForChild("Status") :: TextLabel
	local statusScale = status:FindFirstChildOfClass("UIScale")
	local bossBar = root:WaitForChild("BossBar") :: Frame
	local bossLabel = bossBar:WaitForChild("BossName") :: TextLabel
	local bar = bossBar:WaitForChild("Bar")
	local barFill = bar:WaitForChild("Fill") :: Frame
	local healthText = bar:WaitForChild("HealthText") :: TextLabel

	local shown = nil -- the encounter on screen
	local clearedUntil = 0
	local lastFraction = nil

	local function pop()
		if statusScale then
			statusScale.Scale = JUICE.STATUS_POP_SCALE
			TweenService:Create(statusScale, TweenInfo.new(JUICE.STATUS_POP_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
				Scale = 1,
			}):Play()
		end
	end

	-- Returns whether the text changed.
	local function setStatus(text: string, juicy: boolean): boolean
		if status.Text == text then
			return false
		end
		status.Text = text
		if juicy then
			pop()
		end
		return true
	end

	local function currentArea(): string?
		return localPlayer:GetAttribute(AREA_ATTRIBUTE)
	end

	-- Returns whether the status line changed.
	local function refresh(juicy: boolean): boolean
		local areaName = currentArea()
		local encounter = areaName and context:GetEncounterIn(areaName)
		shown = encounter
		if not encounter then
			root.Visible = os.clock() < clearedUntil
			return false
		end
		clearedUntil = 0
		root.Visible = true
		local area = AreasConfig.Items[encounter.Area]
		areaLabel.Text = if area then area.DisplayName else encounter.Area
		return setStatus(statusText(encounter), juicy)
	end

	local function updateBossBar()
		local boss = shown and context:GetBoss(shown.Id)
		bossBar.Visible = boss ~= nil
		if not boss then
			lastFraction = nil
			return
		end
		bossLabel.Text = boss.Config.Name
		local health = math.max(0, boss:GetHealth())
		local fraction = math.clamp(health / boss.MaxHealth, 0, 1)
		healthText.Text = `{NumberFormat.Format(math.ceil(health))} / {NumberFormat.Format(math.ceil(boss.MaxHealth))}`
		if fraction ~= lastFraction then
			local size = UDim2.fromScale(fraction, 1)
			if lastFraction then
				TweenService:Create(barFill, TweenInfo.new(JUICE.HEALTH_FILL_TIME), { Size = size }):Play()
			else
				barFill.Size = size
			end
			lastFraction = fraction
		end
	end

	context.EncounterChanged:Connect(function(encounter)
		if encounter.Area ~= currentArea() then
			return
		end
		if not refresh(true) then
			return
		end
		if encounter.Phase == "Wave" then
			JuiceDirector.PlaySound(JUICE.WAVE_SOUND)
		elseif encounter.Phase == "BossIncoming" then
			JuiceDirector.PlaySound(JUICE.BOSS_SOUND)
		end
	end)

	context.EncounterEnded:Connect(function(encounter, reason)
		if encounter.Area ~= currentArea() then
			return
		end
		if reason == "Cleared" then
			clearedUntil = os.clock() + EncounterConfig.HUD_CLEARED_TIME
			setStatus(TEXT.Cleared, true)
			JuiceDirector.PlaySound(JUICE.CLEARED_SOUND)
		end
		refresh(false)
	end)

	localPlayer:GetAttributeChangedSignal(AREA_ATTRIBUTE):Connect(function()
		refresh(false)
	end)

	-- The zombies-left count is redrawn on a timer: kills don't fire
	-- EncounterChanged.
	local countClock = 0
	RunService.Heartbeat:Connect(function(dt)
		countClock += dt
		if countClock >= EncounterConfig.HUD_COUNT_INTERVAL then
			countClock = 0
			if shown and shown.Phase == "Wave" then
				setStatus(statusText(shown), false)
			end
		end
		if root.Visible and not shown and os.clock() >= clearedUntil then
			root.Visible = false
		end
		updateBossBar()
	end)

	refresh(false)
end

return EncounterHudController
