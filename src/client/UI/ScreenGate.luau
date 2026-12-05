--!strict
--[[
	ScreenGate

	Whether something already holds the player's screen: a panel (the HUD
	hidden), the intro, a cutscene's camera (the cage drop, the weapon
	reveal, a boss phase) or a live fight (an area fight that isn't cleared
	yet, or the world boss, and a moment after it ends). Anything that pops up on its own (playtime and
	daily rewards, offline earnings, the new-item popup, the starter pack, the
	notifications opt-in) waits for it to clear, so it never lands on top of a
	moment and shows after the fight instead. Tunables: ScreenGateConfig.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local ScreenGateConfig = require(ReplicatedStorage.Shared.Configs.ScreenGateConfig)

--//Packages
local ScriptedCamera = require(ReplicatedStorage.Shared.Packages.ScriptedCamera)

--//Controllers
local EncounterController = require(script.Parent.Parent.Combat.EncounterController)
local HideHUDController = require(script.Parent.HideHUDController)
local IntroGate = require(script.Parent.IntroGate)

local localPlayer = Players.LocalPlayer

local ScreenGate = {}

--//Cache
local inFight = false -- a live fight right now (see liveFight)
local leftFightAt = -math.huge -- os.clock() when the player last left one

-- A live area fight where the player stands (its encounter still exists:
-- cleared, it's gone, so a cleared stage doesn't count), or the world boss.
local function liveFight(): boolean
	if localPlayer:GetAttribute(ScreenGateConfig.WORLD_BOSS_ATTRIBUTE) then
		return true
	end
	local area = localPlayer:GetAttribute(ScreenGateConfig.AREA_ATTRIBUTE)
	if typeof(area) ~= "string" or area == "" then
		return false
	end
	return EncounterController.GetContext():GetEncounterIn(area) ~= nil
end

-- Rechecked on every change that can start or end one, so the delay counts
-- from the moment the fight ended (cleared, or the player left).
local function refresh()
	local now = liveFight()
	if inFight and not now then
		leftFightAt = os.clock()
	end
	inFight = now
end

-- In a live fight, or out of one for less than AFTER_FIGHT_DELAY.
function ScreenGate.IsInFight(): boolean
	refresh()
	return inFight or os.clock() - leftFightAt < ScreenGateConfig.AFTER_FIGHT_DELAY
end

function ScreenGate.IsBusy(): boolean
	return HideHUDController.IsHidden() or IntroGate.IsActive() or ScriptedCamera.IsHeld() or ScreenGate.IsInFight()
end

-- Yields until nothing holds the screen.
function ScreenGate.WaitUntilClear()
	while ScreenGate.IsBusy() do
		task.wait(ScreenGateConfig.POLL_INTERVAL)
	end
end

function ScreenGate.Start()
	local context = EncounterController.GetContext()
	context.EncounterChanged:Connect(refresh)
	context.EncounterEnded:Connect(refresh)
	localPlayer:GetAttributeChangedSignal(ScreenGateConfig.AREA_ATTRIBUTE):Connect(refresh)
	localPlayer:GetAttributeChangedSignal(ScreenGateConfig.WORLD_BOSS_ATTRIBUTE):Connect(refresh)
end

return ScreenGate
