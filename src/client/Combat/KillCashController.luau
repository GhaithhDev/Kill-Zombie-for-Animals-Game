--!strict
--[[
	KillCashController

	The Cash a kill pays (KillCash on the server, Combat.KillCash here). The
	server has already paid it; this shows it arriving. Gold coins burst out
	where the enemy died and fly into the player (KillOrbs, restyled), and a
	"+720" pops up over the kill and flies into the HUD's Cash counter
	(KillCashPopup). The counter holds the amount back and shows it, with a
	kick, as the popup lands (CashDisplayController.Hold / Release / Kick). Whatever hasn't landed
	after COINS.MAX_HOLD seconds is shown anyway, so a lost popup never hides
	Cash.

	Every party member standing in the fight is paid, so teammates get their
	own coins from every kill.

	Tunables: KillCashConfig.COINS and POPUP, EncounterConfig.JUICE.ORBS (the
	coins' flight).
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local EncounterConfig = require(ReplicatedStorage.Shared.Configs.EncounterConfig)
local KillCashConfig = require(ReplicatedStorage.Shared.Configs.KillCashConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Modules
local KillOrbs = require(ReplicatedStorage.Shared.Combat.Juice.KillOrbs)

--//Controllers
local CashDisplayController = require(script.Parent.Parent.UI.CashDisplayController)
local KillCashPopup = require(script.Parent.KillCashPopup)

local COINS = KillCashConfig.COINS
local ORBS = EncounterConfig.JUICE.ORBS

local localPlayer = Players.LocalPlayer

local KillCashController = {}

local function targetPosition(): Vector3?
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return root and root.Position + Vector3.yAxis * ORBS.TARGET_HEIGHT
end

local function onKillCash(position: Vector3, amount: number, isBoss: boolean)
	if typeof(position) ~= "Vector3" or typeof(amount) ~= "number" or amount <= 0 then
		return
	end
	local count = if isBoss then COINS.BOSS_COUNT else COINS.COUNT
	local unreleased = amount
	CashDisplayController.Hold(amount)

	local function release()
		if unreleased <= 0 then
			return
		end
		CashDisplayController.Release(unreleased)
		unreleased = 0
	end

	-- Armed first, so nothing below failing can leave the Cash hidden.
	task.delay(COINS.MAX_HOLD, release)
	KillOrbs.Spawn(position + Vector3.yAxis * COINS.BURST_HEIGHT, count, targetPosition, true, {
		Color = COINS.COLOR,
	})
	KillCashPopup.Show(position, amount, isBoss == true, release)
end

function KillCashController.Start()
	Net:Connect(RemoteConfig.Combat.KillCash.Name, onKillCash)
end

return KillCashController
