--[[
	WeaponLadderClient

	This client's view of the weapon ladder (WeaponService): which weapons the
	player owns (Weapons.Owned), which one is in hand (the EquippedWeapon
	attribute), and what the next one on sale is. The shop frame and the weapon
	pads both read it and buy through it, so a purchase from either plays the
	same reveal (WeaponRevealController).
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local WeaponsConfig = require(ReplicatedStorage.Shared.Configs.WeaponsConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Signal = require(ReplicatedStorage.Shared.Packages.Signal)

--//Controllers
local WeaponRevealController = require(script.Parent.WeaponRevealController)

local localPlayer = Players.LocalPlayer

local WeaponLadderClient = {}

-- Fires whenever what's owned or in hand changes.
WeaponLadderClient.Changed = Signal.new()

local owned: { [string]: boolean } = { [WeaponsConfig.STARTER] = true }
local received = false
local buying = false

function WeaponLadderClient.IsReady(): boolean
	return received
end

function WeaponLadderClient.Owns(weaponId: string): boolean
	return owned[weaponId] == true
end

function WeaponLadderClient.GetEquipped(): string
	return localPlayer:GetAttribute("EquippedWeapon") or WeaponsConfig.STARTER
end

-- The next weapon on sale, or nil once every one is owned.
function WeaponLadderClient.GetNext(): string?
	return WeaponsConfig.GetNext(owned)
end

-- The player's Cash as a plain number (it's only compared with prices).
function WeaponLadderClient.GetCash(): number
	local mantissa = localPlayer:GetAttribute("CashMantissa") or 0
	local exponent = localPlayer:GetAttribute("CashExponent") or 0
	return mantissa * 10 ^ exponent
end

-- Buys the weapon (any one not owned; the server checks the Cash); on
-- success its reveal plays, in the middle of the hub when `revealAtHub` (a
-- pad's purchase, WeaponShopConfig.REVEAL.HUB_SPOT).
-- Returns whether it was bought.
function WeaponLadderClient.Buy(weaponId: string, revealAtHub: boolean?): boolean
	if buying then
		return false
	end
	buying = true
	-- Always lets go of `buying`, even if the server's handler errored.
	local invoked, ok = pcall(Net.Invoke, Net, RemoteConfig.Weapons.Buy.Name, weaponId)
	buying = false
	if not invoked then
		warn(`WeaponLadderClient: buying {weaponId} failed: {ok}`)
		return false
	end
	if ok then
		owned[weaponId] = true
		WeaponLadderClient.Changed:Fire()
		task.spawn(WeaponRevealController.Play, weaponId, revealAtHub)
	end
	return ok == true
end

function WeaponLadderClient.Equip(weaponId: string)
	if owned[weaponId] then
		Net:RemoteEvent(RemoteConfig.Weapons.Equip.Name):FireServer(weaponId)
	end
end

function WeaponLadderClient.Start()
	Net:Connect(RemoteConfig.Weapons.Owned.Name, function(list: { string })
		if typeof(list) ~= "table" then
			return
		end
		owned = { [WeaponsConfig.STARTER] = true }
		for _, weaponId in list do
			owned[weaponId] = true
		end
		received = true
		WeaponLadderClient.Changed:Fire()
	end)
	localPlayer:GetAttributeChangedSignal("EquippedWeapon"):Connect(function()
		WeaponLadderClient.Changed:Fire()
	end)
end

return WeaponLadderClient
