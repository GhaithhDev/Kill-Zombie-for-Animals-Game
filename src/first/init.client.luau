--[[
	The intro: the loading screen, then the studio logo and "Press to Start".

	Runs from ReplicatedFirst, so it is on screen before the rest of the game has
	replicated. The steps:

	  1. Loading screen until every stage in IntroConfig.Stages is done, or until
	     the player presses Skip.
	  2. Logo screen. Skip jumps here at once; assets and the map keep loading
	     behind it, but Press to Start waits for the essential stages (data,
	     controllers, UI), so nobody walks into a HUD that doesn't work yet.
	  3. A press fades into the game and sets the IntroFinished attribute, which
	     IntroGate reads to hold back popups and attacks until now.

	Whatever goes wrong, finish() hands the game back: a broken intro must never
	lock a player out.
]]

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local IntroConfig = require(script:WaitForChild("IntroConfig"))
local LoadTracker = require(script:WaitForChild("LoadTracker"))
local IntroView = require(script:WaitForChild("IntroView"))

local player = Players.LocalPlayer
local attributes = IntroConfig.Attributes

player:SetAttribute(attributes.Finished, false)

if RunService:IsStudio() and not IntroConfig.ShowInStudio then
	player:SetAttribute(attributes.Finished, true)
	return
end

ReplicatedFirst:RemoveDefaultLoadingScreen()

------------------------------------------------------------------------
-- Holding the game back, and handing it over
------------------------------------------------------------------------

local finished = false
local controls = nil
local hiddenCoreGui = {}

for _, coreGuiType in IntroConfig.HiddenCoreGui do
	if StarterGui:GetCoreGuiEnabled(coreGuiType) then
		StarterGui:SetCoreGuiEnabled(coreGuiType, false)
		table.insert(hiddenCoreGui, coreGuiType)
	end
end

-- PlayerModule replicates a moment after this script starts.
task.spawn(function()
	local playerScripts = player:WaitForChild("PlayerScripts")
	local module = playerScripts:WaitForChild("PlayerModule", 60)
	if not module or finished then
		return
	end
	local ok, playerModule = pcall(require, module)
	if ok and not finished then
		controls = playerModule:GetControls()
		controls:Disable()
	end
end)

local function finish()
	if finished then
		return
	end
	finished = true
	if controls then
		controls:Enable()
	end
	for _, coreGuiType in hiddenCoreGui do
		StarterGui:SetCoreGuiEnabled(coreGuiType, true)
	end
	player:SetAttribute(attributes.Finished, true)
end

------------------------------------------------------------------------
-- Input
------------------------------------------------------------------------

local SKIP_KEYS = {}
for _, keyCode in IntroConfig.Skip.Keys do
	SKIP_KEYS[keyCode] = true
end

-- Any real press: a key, a click, a tap or a gamepad button (not a thumbstick).
local function isPress(input: InputObject): boolean
	local inputType = input.UserInputType
	if inputType == Enum.UserInputType.Keyboard or inputType == Enum.UserInputType.Touch then
		return true
	end
	if inputType == Enum.UserInputType.MouseButton1 or inputType == Enum.UserInputType.MouseButton2 then
		return true
	end
	if inputType.Name:sub(1, 7) == "Gamepad" then
		return input.KeyCode.Name:sub(1, 7) ~= "Thumbst"
	end
	return false
end

local function waitForPress()
	local pressed = false
	local connection = UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if not gameProcessed and isPress(input) then
			pressed = true
		end
	end)
	while not pressed do
		RunService.Heartbeat:Wait()
	end
	connection:Disconnect()
end

------------------------------------------------------------------------
-- The intro
------------------------------------------------------------------------

local function run()
	local playerGui = player:WaitForChild("PlayerGui")
	local gui = ReplicatedFirst:WaitForChild("IntroScreen")
	gui.Parent = playerGui

	local view = IntroView.new(gui, IntroConfig)
	local tracker = LoadTracker.new(IntroConfig, player, playerGui)

	-- Started early so the logo is ready when its screen comes up.
	local logoLoaded = false
	if IntroConfig.Logo.Image ~= "" then
		task.spawn(function()
			pcall(ContentProvider.PreloadAsync, ContentProvider, { view.Logo })
			logoLoaded = true
		end)
	else
		logoLoaded = true
	end

	local ticker = RunService.Heartbeat:Connect(function()
		tracker:Tick()
		view:SetProgress(tracker:Overall())
		view:SetStatus(tracker:Status())
	end)

	local skipped = false
	view:OnSkip(function()
		skipped = true
	end)
	local skipKeys = UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if not gameProcessed and SKIP_KEYS[input.KeyCode] then
			view:TriggerSkip()
		end
	end)

	local startedAt = os.clock()
	while not skipped do
		local elapsed = os.clock() - startedAt
		if elapsed >= IntroConfig.Skip.Delay then
			view:ShowSkip()
		end
		if tracker:AllDone() and elapsed >= IntroConfig.Loading.MinimumSeconds then
			break
		end
		RunService.Heartbeat:Wait()
	end
	skipKeys:Disconnect()

	if not skipped then
		view:SettleBar()
	end

	local logoDeadline = os.clock() + IntroConfig.Logo.PreloadTimeout
	while not logoLoaded and os.clock() < logoDeadline do
		RunService.Heartbeat:Wait()
	end

	view:ShowPresents(tracker:EssentialsReady())

	while not tracker:EssentialsReady() do
		RunService.Heartbeat:Wait()
	end
	view:ShowPromptReady()
	task.wait(IntroConfig.Presents.PromptDelay)

	waitForPress()
	view:Close(finish)
	ticker:Disconnect()
end

local ok, err = xpcall(run, debug.traceback)
if not ok then
	warn(`[Intro] failed, handing the game back: {err}`)
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	local gui = playerGui and playerGui:FindFirstChild("IntroScreen")
	if gui then
		gui:Destroy()
	end
	finish()
end
