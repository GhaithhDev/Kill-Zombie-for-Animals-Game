--!strict
--[[
	BattleController

	Biome checkpoints on the HUD, shown only while the player is home in the
	hub (the AtHome attribute AreaRunService keeps):
	  HUD.BattleBar      a row at the bottom middle holding both buttons:
	  .Battle            a wide red button: one press starts a run at the
	                     player's best biome
	  .BattleBiomes      a gear beside it that opens Main.Frames.Battle (its
	                     ToggleButton ObjectValue; PopupController registers
	                     it), a list above the gear with a row per biome in
	                     AreasConfig.Biomes: its name, its boss ("Boss: Undead
	                     Yeti") and GO, or "Beat <the boss before it> to
	                     unlock" with a LOCKED button in its NotReady look
	Both ask the server (Battle.Start); BattleService checks the party
	(leader, everyone home, everyone reached it), moves everyone and toasts
	the outcome. Leaving the hub hides the buttons and closes the side bar.

	Rows redraw whenever the player's best biome changes (PlayerProgress).

	Reads from StarterGui: HUD.BattleBar{Battle, BattleBiomes}, Main.Frames.Battle.Content
	(a ScrollingFrame with a UIListLayout) and its RowTemplate (a hidden row:
	Title, Hint, GoFrame.Go, the stage warp's row).
	Tunables: BattleConfig.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local BattleConfig = require(ReplicatedStorage.Shared.Configs.BattleConfig)
local EnemiesConfig = require(ReplicatedStorage.Shared.Configs.EnemiesConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local GuiScrollUtils = require(ReplicatedStorage.Shared.Packages.GuiScrollUtils)
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Modules
local PlayerProgress = require(ReplicatedStorage.Shared.Modules.PlayerProgress)

--//Controllers
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)
local RaisedButton = require(script.Parent.RaisedButton)
local UIRef = require(script.Parent.UIRef)

local TEXT = BattleConfig.TEXT

local BattleController = {}

-- The player's best biome (PlayerProgress), kept up to date by Start.
local bestBiome = PlayerProgress.DEFAULT_AREA
local onBestChanged: { () -> () } = {}

local function startAt(biomeName: string)
	Net:RemoteEvent(RemoteConfig.Battle.Start.Name):FireServer(biomeName)
end

type Row = { Biome: string, Hint: TextLabel, Go: GuiButton }

-- The boss at the end of a biome (its last stage's boss), by name.
local function bossNameOf(biomeName: string): string
	local stage = AreasConfig.Items[AreasConfig.StageKey(biomeName, AreasConfig.STAGE_COUNT)]
	local boss = stage and stage.Waves[1].Boss
	local item = boss and EnemiesConfig.Items[boss]
	return if item then item.Name or boss :: string else "?"
end

local format = TextTemplate.Fill

local function redraw(rows: { Row }, bestBiome: string)
	for index, row in rows do
		local open = AreasConfig.IsCheckpointOpen(bestBiome, row.Biome)
		if open then
			row.Hint.Text = format(TEXT.BOSS_HINT, { boss = bossNameOf(row.Biome) })
		else
			local before = AreasConfig.Biomes[index - 1]
			row.Hint.Text = format(TEXT.LOCKED_HINT, { boss = bossNameOf(before.Name) })
		end
		RaisedButton.SetText(row.Go, if open then TEXT.BUTTON else TEXT.LOCKED_BUTTON)
		RaisedButton.SetReady(row.Go, open)
		row.Go.AutoButtonColor = open
	end
end

local function build(frame: Frame, popupController)
	local content = frame:WaitForChild("Content") :: ScrollingFrame
	GuiScrollUtils.PadByWindow(content, content:WaitForChild("UIListLayout") :: UIListLayout)
	local template = content:WaitForChild("RowTemplate") :: Frame
	local rows: { Row } = {}
	for index, biome in AreasConfig.Biomes do
		local row = template:Clone()
		row.Name = biome.Name
		row.LayoutOrder = index
		row.Visible = true
		;(row:FindFirstChild("Title") :: TextLabel).Text = biome.DisplayName
		local go = (row:FindFirstChild("GoFrame") :: Frame):FindFirstChild("Go") :: GuiButton
		go.Activated:Connect(function()
			-- A locked biome only explains itself; the server is the judge.
			if not AreasConfig.IsCheckpointOpen(bestBiome, biome.Name) then
				return
			end
			popupController.Close(frame)
			startAt(biome.Name)
		end)
		row.Parent = content
		table.insert(rows, { Biome = biome.Name, Hint = row:FindFirstChild("Hint") :: TextLabel, Go = go })
	end

	redraw(rows, bestBiome)
	table.insert(onBestChanged, function()
		redraw(rows, bestBiome)
	end)
end

-- Shows the hub-only buttons while the player is home; leaving closes the
-- side bar.
local function watchHome(popupController)
	local bar = UIRef.Await({ "HUD", "BattleBar" }) :: GuiObject
	local battle = bar:WaitForChild("Battle") :: GuiButton
	bar:WaitForChild("BattleBiomes")
	local frame = UIRef.Await({ "Main", "Frames", "Battle" }) :: Frame
	battle.Activated:Connect(function()
		startAt(bestBiome)
	end)
	local localPlayer = Players.LocalPlayer
	local function apply()
		local home = localPlayer:GetAttribute(AreasConfig.RUN.HOME_ATTRIBUTE) == true
		bar.Visible = home
		if not home and frame.Visible then
			popupController.Close(frame)
		end
	end
	localPlayer:GetAttributeChangedSignal(AreasConfig.RUN.HOME_ATTRIBUTE):Connect(apply)
	apply()
end

function BattleController.Start(Controllers)
	UIRef.OnReady({ "Main", "Frames", "Battle" }, function(frame)
		build(frame :: Frame, Controllers.PopupController)
	end)
	task.spawn(watchHome, Controllers.PopupController)
	task.spawn(function()
		local playerData = PlayerDataClient.AwaitFolder()
		local function refresh()
			bestBiome = PlayerProgress.Read(playerData).BestArea
			for _, callback in onBestChanged do
				callback()
			end
		end
		refresh()
		PlayerProgress.OnChanged(playerData, refresh)
	end)
end

return BattleController
