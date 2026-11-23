--!strict
--[[
	TutorialController

	Plays the guided first run out for a new player: once the opening (intro and
	cutscene) is over, the banner says what to do and the arrow, beam or
	spotlight shows where, step after step, until the server says it's complete.

	The server (TutorialService) owns progress and finishes every step; this
	only shows the first step not done. Each refresh asks that step's kind
	(Kinds/<Kind>.Guide) what to show, so targets that stream in, cages that
	land and the player walking between the hub and the areas are all picked
	up. Everything steps aside while something else has the camera (a cage
	drop, a weapon reveal, a boss's phase shot) or the character is dead.

	A step done inside a popup (the weapon shop) leaves its close button
	spotlit while it stays open, so the next step isn't hidden behind it.

	The banner steps aside (the arrow and spotlight stay) while a popup is open
	or, outside a fight, another banner sits where it does
	(TutorialConfig.BANNER.YIELD_TO). In a fight it moves to the right side
	and shrinks, clear of those, and comes back when the fight ends.

	Until the last step is done the HUD is cut down to what a new player needs
	(TutorialHUD, TutorialConfig.HUD).

	Reads from Studio: StarterGui.Tutorial.Banner (TutorialBanner), the
	ObjectiveIndicator gui and Shared.Assets.Tutorial.TutorialBeam
	(TutorialPointer), Main.Frames and the YIELD_TO guis.
	Tunables: TutorialConfig.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

--//Configs
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local TutorialConfig = require(ReplicatedStorage.Shared.Configs.TutorialConfig)

--//Packages
local InputDevice = require(ReplicatedStorage.Shared.Packages.InputDevice)
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local ScriptedCamera = require(ReplicatedStorage.Shared.Packages.ScriptedCamera)

--//Controllers
local IntroGate = require(script.Parent.Parent.UI.IntroGate)
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local UIRef = require(script.Parent.Parent.UI.UIRef)

--//Modules
local TutorialBanner = require(script.Parent.TutorialBanner)
local TutorialHUD = require(script.Parent.TutorialHUD)
local TutorialPointer = require(script.Parent.TutorialPointer)
local TutorialWorld = require(script.Parent.TutorialWorld)

type Progress = { Completed: boolean, Done: { [string]: boolean } }

local TutorialController = {}

local kinds: { [string]: any } = {}
for _, module in script.Parent.Kinds:GetChildren() do
	if module:IsA("ModuleScript") and module.Name ~= "Kind" then
		kinds[module.Name] = require(module) :: any
	end
end

local progress: Progress? = nil
local opened = false -- the opening is over, so the tutorial may show
local refreshConnection: RBXScriptConnection? = nil
local nextRefresh = 0
-- The popup a finished step happened in, while it stays open.
local lingering: Frame? = nil

local function currentStep(): TutorialConfig.Step?
	if not progress or progress.Completed then
		return nil
	end
	for _, step in TutorialConfig.Steps do
		if not progress.Done[step.Id] then
			return step
		end
	end
	return nil
end

local function closeButtonOf(frame: Frame): GuiObject?
	local value = frame:FindFirstChild("CloseButton")
	local button = if value and value:IsA("ObjectValue") then value.Value else nil
	return if button and button:IsA("GuiObject") then button else nil
end

local function frameNamed(name: string?): Frame?
	local frames = name and UIRef.Main():FindFirstChild("Frames")
	local frame = frames and frames:FindFirstChild(name :: string)
	return if frame and frame:IsA("Frame") then frame else nil
end

-- A GuiObject showing, or for a folder, any GuiObject in it showing.
local function showing(instance: Instance?): boolean
	if not instance then
		return false
	elseif instance:IsA("GuiObject") then
		return instance.Visible
	end
	for _, child in instance:GetChildren() do
		if child:IsA("GuiObject") and child.Visible then
			return true
		end
	end
	return false
end

-- Whether the banner should step aside: a popup is open, or (outside a
-- fight, where it sits in the middle) another banner is up.
local function bannerYields(): boolean
	local frames = UIRef.Main():FindFirstChild("Frames")
	if frames and showing(frames) then
		return true
	end
	if TutorialWorld.FightingIn() then
		return false
	end
	for _, path in TutorialConfig.BANNER.YIELD_TO do
		if showing(UIRef.Find(path)) then
			return true
		end
	end
	return false
end

local function showBanner(step: TutorialConfig.Step, hint: string?, icon: string?)
	TutorialBanner.SetFighting(TutorialWorld.FightingIn() ~= nil)
	if bannerYields() then
		TutorialBanner.Hide()
	else
		TutorialBanner.Show(step, hint, icon)
	end
end

local function standAside()
	TutorialBanner.Hide()
	TutorialPointer.Clear()
end

local function refresh()
	local step = currentStep()
	TutorialHUD.Apply(step)
	if not step or not opened or IntroGate.IsActive() or ScriptedCamera.IsHeld() or not TutorialWorld.Root() then
		standAside()
		return
	end

	if lingering and lingering.Visible then
		showBanner(step)
		TutorialPointer.Point(nil)
		TutorialPointer.Spotlight(closeButtonOf(lingering))
		return
	end
	lingering = nil

	local guide = kinds[step.Kind].Guide(step, InputDevice.Current())
	showBanner(step, guide.Hint, guide.Icon)
	TutorialPointer.Point(guide.Target, guide.Label, guide.ShowBox)
	TutorialPointer.Spotlight(guide.Button)
end

local function stop()
	if refreshConnection then
		refreshConnection:Disconnect()
		refreshConnection = nil
	end
	TutorialBanner.Hide()
	TutorialPointer.Destroy()
	TutorialHUD.Apply(nil)
end

local function onProgress(newProgress: Progress)
	local before = currentStep()
	progress = newProgress
	if newProgress.Completed then
		stop()
		return
	end
	local after = currentStep()
	if before and before ~= after then
		SoundController.PlayLocalSound(TutorialConfig.STEP_SOUND)
		local frame = frameNamed(before.Frame)
		lingering = if frame and frame.Visible then frame else nil
	end
	nextRefresh = 0
end

local function onHeartbeat()
	local now = os.clock()
	if now >= nextRefresh then
		nextRefresh = now + TutorialConfig.POINTER.REFRESH_INTERVAL
		refresh()
	end
end

function TutorialController.Start()
	task.spawn(function()
		-- Asked straight away, so the server logs the start before the cutscene's end.
		local ok, result = pcall(Net.Invoke, Net, RemoteConfig.Tutorial.GetProgress.Name)
		if not ok or type(result) ~= "table" then
			if not ok then
				warn(`TutorialController: couldn't get tutorial progress: {result}`)
			end
			return
		end
		progress = result :: Progress
		if progress.Completed then
			return
		end
		Net:Connect(RemoteConfig.Tutorial.Progress.Name, onProgress)
		refreshConnection = RunService.Heartbeat:Connect(onHeartbeat)
		IntroGate.WhenFinished(function()
			opened = true
			nextRefresh = 0
		end)
	end)
end

return TutorialController
