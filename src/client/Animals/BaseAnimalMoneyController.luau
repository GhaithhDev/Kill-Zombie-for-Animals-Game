--[[
	BaseAnimalMoneyController

	Purely cosmetic: once per CurrencyConfig.CASH_TICK_INTERVAL, spawns a
	disposable "+$X" popup (GeneratedMoneyGui) above every one of the local
	player's own base animals, showing exactly what that animal just earned.
	The amount is read straight off the model's own MoneyPerSecond attribute
	(written by AnimalsService.SpawnBaseAnimal from GetAnimalMoneyPerSecond, so
	it already carries both that animal's size multiplier and the owner's
	Money2x pass, and is rewritten by RefreshMoneyPerSecond when that pass is
	bought) times CurrencyConfig.CASH_TICK_INTERVAL - the same number
	CurrencyService's server-side tick already sums into Cash - so no
	remote/server round trip is needed here, just a local timer.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local CurrencyConfig = require(ReplicatedStorage.Shared.Configs.CurrencyConfig)
local PlotConfig = require(ReplicatedStorage.Shared.Configs.PlotConfig)

--//Packages
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

--//Modules
local BigNumber = require(ReplicatedStorage.Shared.Modules.BigNumber)

local MoneyGuiTemplate = ReplicatedStorage.Shared.Assets.BillBoards.GeneratedMoneyGui

local localPlayer = Players.LocalPlayer

local BaseAnimalMoneyController = {}

local trackedAnimals: { [Model]: boolean } = {}

-- reused across plot (re)assignments: :Clean()'d at the top of every Refresh
-- so only the current BaseAnimals folder's connections are ever live
local plotTrove = Trove.new()

local function untrackAnimal(model: Model)
	trackedAnimals[model] = nil
end

local function trackAnimal(model: Model)
	if trackedAnimals[model] or not model:GetAttribute("AnimalId") then
		return
	end
	trackedAnimals[model] = true
	model.Destroying:Connect(function()
		untrackAnimal(model)
	end)
end

local function showMoneyPopup(model: Model, amount: number)
	local billboard = MoneyGuiTemplate:Clone()
	local textLabel = billboard:FindFirstChild("GeneratedText") :: TextLabel
	textLabel.Text = `+ ${BigNumber.Format(BigNumber.New(amount))}`

	billboard.Adornee = model
	billboard.Parent = model

	local size = model:GetExtentsSize()
	local tweenInfo = TweenInfo.new(AnimalsConfig.MONEY_POPUP_LIFETIME, Enum.EasingStyle.Linear)
	billboard.Size = UDim2.fromScale(size.X, size.Z)
	TweenService:Create(billboard, tweenInfo, {
		StudsOffset = billboard.StudsOffset + Vector3.new(0, AnimalsConfig.MONEY_POPUP_RISE_HEIGHT, 0),
	}):Play()
	TweenService:Create(textLabel, tweenInfo, { TextTransparency = 1 }):Play()

	local stroke = textLabel:FindFirstChildWhichIsA("UIStroke")
	if stroke then
		TweenService:Create(stroke, tweenInfo, { Transparency = 1 }):Play()
	end

	task.delay(AnimalsConfig.MONEY_POPUP_LIFETIME, function()
		billboard:Destroy()
	end)
end

local function TrackBaseAnimalsFolder(baseAnimalsFolder: Folder)
	for _, model in baseAnimalsFolder:GetChildren() do
		if model:IsA("Model") then
			trackAnimal(model)
		end
	end
	plotTrove:Connect(baseAnimalsFolder.ChildAdded, function(child)
		if child:IsA("Model") then
			trackAnimal(child)
		end
	end)
end

local function SetupPlot(plotFolder: Instance)
	local isOwner = plotFolder:GetAttribute(PlotConfig.OWNER_ATTRIBUTE) == localPlayer.UserId
	plotTrove:Clean()
	if not isOwner then
		return
	end

	local baseAnimalsFolder = plotFolder:FindFirstChild("BaseAnimals")
	if baseAnimalsFolder then
		TrackBaseAnimalsFolder(baseAnimalsFolder :: Folder)
	end
end

function BaseAnimalMoneyController.Start()
	local plotsFolder = Workspace:WaitForChild("Functional"):WaitForChild("Spawns"):WaitForChild("Plots")

	local function ListenToPlot(plotFolder: Instance)
		local function Refresh()
			SetupPlot(plotFolder)
		end

		Refresh()
		plotFolder:GetAttributeChangedSignal(PlotConfig.OWNER_ATTRIBUTE):Connect(Refresh)
		plotFolder.ChildAdded:Connect(Refresh)
	end

	for _, plotFolder in plotsFolder:GetChildren() do
		ListenToPlot(plotFolder)
	end
	plotsFolder.ChildAdded:Connect(ListenToPlot)

	task.spawn(function()
		while true do
			task.wait(CurrencyConfig.CASH_TICK_INTERVAL)
			for model in trackedAnimals do
				if not model.Parent then
					untrackAnimal(model)
					continue
				end

				local moneyPerSecond = model:GetAttribute("MoneyPerSecond")
				if moneyPerSecond then
					showMoneyPopup(model, moneyPerSecond * CurrencyConfig.CASH_TICK_INTERVAL)
				end
			end
		end
	end)
end

return BaseAnimalMoneyController
