--[[
	StageWarpController

	The stage warp's list, a test tool: Main.Frames.StageWarp shows every stage
	in AreasConfig.Order ("Cherry Blossom III", its boss or "Zombie wave"
	under it) with a GO button. Pressing one closes the panel and asks the
	server (Admin.WarpToStage) to start a run there; StageWarpService decides,
	moves the player and toasts the outcome.

	It opens from the admin panel's Server.WarpToStage row (its OpensFrame
	attribute; AdminController opens it). For a player who may not warp
	(StageWarpConfig.IsAllowed) that row is hidden and the list never built.

	Reads from StarterGui.Main: Frames.StageWarp.Content (a ScrollingFrame that
	scrolls up and down, with a UIListLayout) and its RowTemplate (a hidden
	row: Title, Hint, GoFrame.Go) and Frames.AdminPanel.Server.WarpToStage.
	Tunables: StageWarpConfig.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local EnemiesConfig = require(ReplicatedStorage.Shared.Configs.EnemiesConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local StageWarpConfig = require(ReplicatedStorage.Shared.Configs.StageWarpConfig)

--//Packages
local GuiScrollUtils = require(ReplicatedStorage.Shared.Packages.GuiScrollUtils)
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Controllers
local RaisedButton = require(script.Parent.RaisedButton)
local UIRef = require(script.Parent.UIRef)

local TEXT = StageWarpConfig.TEXT

local StageWarpController = {}

-- The hint under a stage's name: its boss, or that it's a zombie wave.
local function hintOf(areaName: string): string
	local boss = AreasConfig.Items[areaName].Waves[1].Boss
	local bossItem = boss and EnemiesConfig.Items[boss]
	if bossItem then
		return (TEXT.BOSS_HINT:gsub("{boss}", bossItem.Name or boss))
	end
	return TEXT.WAVE_HINT
end

local function buildRows(frame: Frame, popupController)
	local content = frame:WaitForChild("Content") :: ScrollingFrame
	GuiScrollUtils.PadByWindow(content, content:WaitForChild("UIListLayout") :: UIListLayout)
	local template = content:WaitForChild("RowTemplate") :: Frame
	for index, areaName in AreasConfig.Order do
		local row = template:Clone()
		row.Name = areaName
		row.LayoutOrder = index
		row.Visible = true
		;(row:FindFirstChild("Title") :: TextLabel).Text = AreasConfig.Items[areaName].DisplayName
		;(row:FindFirstChild("Hint") :: TextLabel).Text = hintOf(areaName)
		local go = row:FindFirstChild("GoFrame"):FindFirstChild("Go") :: GuiButton
		RaisedButton.SetText(go, TEXT.BUTTON)
		go.Activated:Connect(function()
			popupController.Close(frame)
			Net:RemoteEvent(RemoteConfig.Admin.WarpToStage.Name):FireServer(areaName)
		end)
		row.Parent = content
	end
end

function StageWarpController.Start(Controllers)
	local allowed = StageWarpConfig.IsAllowed(Players.LocalPlayer)
	UIRef.OnReady({ "Main", "Frames", "AdminPanel", "Server", StageWarpConfig.ADMIN_ROW_NAME }, function(row)
		(row :: GuiObject).Visible = allowed
	end)
	if not allowed then
		return
	end
	UIRef.OnReady({ "Main", "Frames", "StageWarp" }, function(frame)
		buildRows(frame :: Frame, Controllers.PopupController)
	end)
end

return StageWarpController
