--[[
	WorldBossResultsController

	The results screen after a world boss fight (WorldBoss.Results, sent to
	everyone who fought): RESULTS_DELAY after the fight ends (the
	Defeated/Escaped banner shows first), Main.Frames.BossResults opens with
	the top damage dealer on its TopDamage card and a row per player, ranked
	by damage (damage to the boss, animals freed, enemies killed and the Boss
	Tokens it earned them), the local player's row highlighted, and
	"You earned +N" counting up from 0. Continue or the X closes it.

	Reads from StarterGui.Main.Frames.BossResults (Studio, a clone of the
	Boss Shop's shell): Header.Main.Title, Columns,
	TopDamage{Avatar, Emblem, Caption, Winner, Total},
	List{RowTemplate{Rank, PlayerName, Damage, Rescued, Kills, Tokens}},
	Earned, Continue.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

--//Configs
local BossShopConfig = require(ReplicatedStorage.Shared.Configs.BossShopConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local WorldBossConfig = require(ReplicatedStorage.Shared.Configs.WorldBossConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Controllers
local PopupController = require(script.Parent.Parent.UI.PopupController)
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local RESULTS = WorldBossConfig.RESULTS
local TOP_DAMAGE = RESULTS.TOP_DAMAGE

local WorldBossResultsController = {}

-- Bumped by each new result, so an old count-up stops.
local generation = 0

local function fillRow(row: Frame, data)
	(row:FindFirstChild("PlayerName") :: TextLabel).Text = data.Name
	;(row:FindFirstChild("Damage") :: TextLabel).Text = NumberFormat.Format(data.Damage)
	;(row:FindFirstChild("Rescued") :: TextLabel).Text = tostring(data.Rescued)
	;(row:FindFirstChild("Kills") :: TextLabel).Text = tostring(data.Kills)
	;(row:FindFirstChild("Tokens") :: TextLabel).Text = `+{NumberFormat.Format(data.Tokens)}`
end

-- `label` counts from 0 up to `target` over RESULTS.COUNT_TIME.
local function countUp(label: TextLabel, template: string, target: number, mine: number)
	local elapsed = 0
	local connection
	connection = RunService.RenderStepped:Connect(function(dt)
		elapsed += dt
		local alpha = math.clamp(elapsed / RESULTS.COUNT_TIME, 0, 1)
		local eased = 1 - (1 - alpha) ^ 2
		label.Text = TextTemplate.Fill(template, {
			amount = NumberFormat.Format(math.floor(target * eased + 0.5)),
			currency = BossShopConfig.CURRENCY_NAME,
		})
		if alpha >= 1 or generation ~= mine then
			connection:Disconnect()
		end
	end)
end

-- Most damage first; ties by tokens earned, then by UserId so every client
-- orders them alike.
local function rankByDamage(rows)
	local ranked = table.clone(rows)
	table.sort(ranked, function(a, b)
		if a.Damage ~= b.Damage then
			return a.Damage > b.Damage
		end
		if a.Tokens ~= b.Tokens then
			return a.Tokens > b.Tokens
		end
		return a.UserId < b.UserId
	end)
	return ranked
end

-- The TopDamage card: who did the most damage to the boss, or how many tied.
local function fillSpotlight(panel, ranked)
	local card = panel.TopDamage
	local first = ranked[1]
	local damage = if first then first.Damage else 0
	local winners = 0
	for _, row in ranked do
		if row.Damage ~= damage then
			break
		end
		winners += 1
	end
	local solo = damage > 0 and winners == 1
	local size = TOP_DAMAGE.HEADSHOT_SIZE
	card.Avatar.Image = if solo then `rbxthumb://type=AvatarHeadShot&id={first.UserId}&w={size}&h={size}` else ""
	card.Emblem.Visible = not solo
	card.Caption.Text = if damage > 0 then TOP_DAMAGE.CAPTION else TOP_DAMAGE.CAPTION_NONE
	local values = { name = if first then first.Name else "", count = winners, damage = NumberFormat.Format(damage) }
	local winner = if damage == 0 then TOP_DAMAGE.NONE elseif solo then TOP_DAMAGE.WINNER else TOP_DAMAGE.TIED
	card.Winner.Text = TextTemplate.Fill(winner, values)
	card.Total.Text = TextTemplate.Fill(TOP_DAMAGE.TOTAL, values)
end

local function show(panel: Frame, result: string, rows: { any }, earned: number)
	generation += 1
	local mine = generation
	local main = panel:WaitForChild("Header"):WaitForChild("Main")
	;(main:WaitForChild("Title") :: TextLabel).Text = RESULTS.TITLES[result] or RESULTS.TITLES.Defeated

	local list = panel:WaitForChild("List")
	local template = list:WaitForChild("RowTemplate") :: Frame
	for _, child in list:GetChildren() do
		if child:IsA("Frame") and child ~= template then
			child:Destroy()
		end
	end
	local ranked = rankByDamage(rows)
	fillSpotlight(panel, ranked)
	list.CanvasPosition = Vector2.zero
	local rank = 0
	for index, data in ranked do
		if index == 1 or data.Damage ~= ranked[index - 1].Damage then
			rank = index
		end
		local row = template:Clone()
		row.Name = `Row{index}`
		row.LayoutOrder = index
		row.Visible = true
		fillRow(row, data)
		row.Rank.Text = if data.Damage > 0 then TextTemplate.Fill(RESULTS.RANK_TEXT, { rank = rank }) else RESULTS.NO_RANK_TEXT
		if data.UserId == Players.LocalPlayer.UserId then
			row.BackgroundColor3 = RESULTS.MY_ROW_COLOR
		end
		row.Parent = list
	end

	local earnedLabel = panel:WaitForChild("Earned") :: TextLabel
	countUp(earnedLabel, RESULTS.EARNED_TEXT, earned, mine)
	PopupController.Open(panel)
	SoundController.PlayLocalSound(RESULTS.SOUND)
end

function WorldBossResultsController.Start()
	UIRef.OnReady({ "Main", "Frames", "BossResults" }, function(resolved)
		local panel = resolved :: Frame
		local continueButton = panel:WaitForChild("Continue") :: GuiButton
		continueButton.Activated:Connect(function()
			PopupController.Close(panel)
		end)
		Net:Connect(RemoteConfig.WorldBoss.Results.Name, function(result: string, rows: { any }, earned: number)
			if typeof(rows) ~= "table" then
				return
			end
			task.delay(WorldBossConfig.RESULTS_DELAY, function()
				-- A player on the death popup sees it out first: two popups
				-- would close each other.
				local deathOffer = panel.Parent and panel.Parent:FindFirstChild("DeathOffer") :: GuiObject?
				while deathOffer and deathOffer.Visible do
					task.wait(WorldBossConfig.RESULTS_WAIT_STEP)
				end
				show(panel, result, rows, tonumber(earned) or 0)
			end)
		end)
	end)
end

return WorldBossResultsController
