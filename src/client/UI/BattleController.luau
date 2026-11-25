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

	The bar moves up to stay clear of the hotbar on short (phone) screens,
	where the viewport-sized hotbar is taller than the room under it
	(BattleConfig.HOTBAR_CLEARANCE).

	The button also shows what a reset keeps: its second line (Main.Biome)
	names the biome one press starts at. A new checkpoint (the BestStage
	Player attribute moving into a later biome) lights the button's Notice
	and its line reads "NEW: <biome>!" until it's pressed.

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
local SoundController = require(script.Parent.Parent.Sound.SoundController)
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

------------------------------------------------------------------------
-- What a reset keeps: the button's biome line
------------------------------------------------------------------------

-- Set by watchProgress once the button is found.
local clearNew: (() -> ())? = nil

local function watchProgress(battle: GuiButton)
	local main = battle:WaitForChild("Main")
	local biomeLabel = main:WaitForChild("Biome") :: TextLabel
	local notice = main:FindFirstChild("Notice") :: GuiObject?

	local isNew = false
	local function redraw()
		local biome = AreasConfig.BiomeDisplayName(bestBiome)
		biomeLabel.Text = format(if isNew then TEXT.BUTTON_NEW else TEXT.BUTTON_BIOME, { biome = biome })
		if notice then
			notice.Visible = isNew
		end
	end

	-- A new checkpoint: the best stage moved into a later biome. Its first
	-- value is the saved progress arriving on join, not a new one.
	local localPlayer = Players.LocalPlayer
	local function biomeIndexOf(key: any): number?
		return if typeof(key) == "string" then AreasConfig.BiomeIndex(AreasConfig.BiomeOf(key)) else nil
	end
	local lastBest = biomeIndexOf(localPlayer:GetAttribute(AreasConfig.RUN.BEST_STAGE_ATTRIBUTE))
	localPlayer:GetAttributeChangedSignal(AreasConfig.RUN.BEST_STAGE_ATTRIBUTE):Connect(function()
		local now = biomeIndexOf(localPlayer:GetAttribute(AreasConfig.RUN.BEST_STAGE_ATTRIBUTE))
		if lastBest and now and now > lastBest then
			isNew = true
			SoundController.PlayLocalSound(BattleConfig.NEW_CHECKPOINT_SOUND)
		end
		lastBest = now or lastBest
		redraw()
	end)
	table.insert(onBestChanged, redraw)
	redraw()

	clearNew = function()
		if isNew then
			isNew = false
			redraw()
		end
	end
end

------------------------------------------------------------------------
-- Clear of the hotbar on every screen
------------------------------------------------------------------------

-- Keeps the bar's bottom edge BattleConfig.HOTBAR_CLEARANCE above the
-- hotbar's top, through resizes and rotation; where there's already room it
-- stays at its authored position.
local function keepAboveHotbar(bar: GuiObject)
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local backpackGui = playerGui:WaitForChild("BackpackGui", 30)
	local backpack = backpackGui and backpackGui:WaitForChild("Backpack", 30)
	local hotbar = backpack and backpack:WaitForChild("Hotbar", 30) :: GuiObject?
	if not hotbar then
		return
	end
	local container = bar.Parent :: GuiBase2d
	local authored = bar.Position
	local clearance = BattleConfig.HOTBAR_CLEARANCE

	local function update()
		-- The bar's bottom at its authored position, in screen pixels.
		local height = bar.AbsoluteSize.Y
		local authoredBottom = container.AbsolutePosition.Y
			+ authored.Y.Scale * container.AbsoluteSize.Y
			+ authored.Y.Offset
			+ (1 - bar.AnchorPoint.Y) * height
		local gap = math.max(clearance.MIN, math.floor(hotbar.AbsoluteSize.Y * clearance.SHARE + 0.5))
		local shift = math.min(0, hotbar.AbsolutePosition.Y - gap - authoredBottom)
		bar.Position = UDim2.new(authored.X.Scale, authored.X.Offset, authored.Y.Scale, authored.Y.Offset + shift)
	end

	hotbar:GetPropertyChangedSignal("AbsolutePosition"):Connect(update)
	hotbar:GetPropertyChangedSignal("AbsoluteSize"):Connect(update)
	container:GetPropertyChangedSignal("AbsolutePosition"):Connect(update)
	container:GetPropertyChangedSignal("AbsoluteSize"):Connect(update)
	bar:GetPropertyChangedSignal("AbsoluteSize"):Connect(update)
	update()
end

-- Shows the hub-only buttons while the player is home; leaving closes the
-- side bar.
local function watchHome(popupController)
	local bar = UIRef.Await({ "HUD", "BattleBar" }) :: GuiObject
	local battle = bar:WaitForChild("Battle") :: GuiButton
	bar:WaitForChild("BattleBiomes")
	task.spawn(keepAboveHotbar, bar)
	local frame = UIRef.Await({ "Main", "Frames", "Battle" }) :: Frame
	task.spawn(watchProgress, battle)
	battle.Activated:Connect(function()
		if clearNew then
			clearNew()
		end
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
