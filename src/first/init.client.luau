--[[
	The intro: the loading screen, then (only with IntroConfig.Presents.Enabled)
	the studio logo and "Press to Start".

	Runs from ReplicatedFirst, so it is on screen before the rest of the game has
	replicated. The steps:

	  1. Loading screen until every stage in IntroConfig.Stages is done, or until
	     the player presses Skip.
	  2. Whatever happens, the game waits for the essential stages (data,
	     controllers, UI), so nobody walks into a HUD that doesn't work yet. A
	     skip shows "Getting ready..." meanwhile; assets and the map keep loading
	     behind it.
	  3. With Presents off (the default), it then fades straight into the game.
	     With it on, the logo screen shows and waits for a press first.
	  4. Handing over sets the IntroFinished attribute, which IntroGate reads to
	     hold back popups and attacks until now.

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
local savedMovement = nil
local hiddenCoreGui = {}

for _, coreGuiType in IntroConfig.HiddenCoreGui do
	if StarterGui:GetCoreGuiEnabled(coreGuiType) then
		StarterGui:SetCoreGuiEnabled(coreGuiType, false)
		table.insert(hiddenCoreGui, coreGuiType)
	end
end

-- The same lock the game's own cutscenes use, so nobody walks off behind the
-- screen. Applied to each character, in case one respawns during the intro.
local function lockMovement(character: Model)
	local humanoid = character:WaitForChild("Humanoid", 30)
	if finished or not humanoid then
		return
	end
	savedMovement = {
		Humanoid = humanoid,
		WalkSpeed = humanoid.WalkSpeed,
		JumpPower = humanoid.JumpPower,
		JumpHeight = humanoid.JumpHeight,
	}
	humanoid.WalkSpeed = 0
	humanoid.JumpPower = 0
	humanoid.JumpHeight = 0
end

local characterAdded = player.CharacterAdded:Connect(lockMovement)
if player.Character then
	task.spawn(lockMovement, player.Character)
end

local function finish()
	if finished then
		return
	end
	finished = true
	characterAdded:Disconnect()
	if savedMovement and savedMovement.Humanoid.Parent then
		savedMovement.Humanoid.WalkSpeed = savedMovement.WalkSpeed
		savedMovement.Humanoid.JumpPower = savedMovement.JumpPower
		savedMovement.Humanoid.JumpHeight = savedMovement.JumpHeight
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

	-- Set once the loading screen is only waiting on the essential stages.
	local holding = false
	local ticker = RunService.Heartbeat:Connect(function()
		tracker:Tick()
		view:SetProgress(tracker:Overall())
		view:SetStatus(if holding then IntroConfig.Text.GettingReady else tracker:Status())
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

	if not IntroConfig.Presents.Enabled then
		holding = true
		while not tracker:EssentialsReady() do
			RunService.Heartbeat:Wait()
		end
		ticker:Disconnect()
		view:Close(finish)
		return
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
