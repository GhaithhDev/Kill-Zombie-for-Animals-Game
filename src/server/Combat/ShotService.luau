--[[
	ShotService

	Guns announce each shot as it fires (Combat.Shot). WeaponValidator checks
	it and keeps it open for the hits its projectiles bring in later. Shots
	that count are passed on to the players who can see the shooter's fight,
	so they draw it too (RemoteWeaponsController): the rest of the shooter's
	party, or everyone else fighting the world boss alongside them. That's the
	same rule RemoteWeaponsController watches players by. An Explosive shot's
	Landing goes with it, when it's within the gun's reach, so they draw the
	shell to the same place.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Services
local WeaponValidator = require(ServerScriptService.Server.Combat.WeaponValidator)

local FireModes = {}
for _, module in ReplicatedStorage.Shared.Combat.FireModes:GetChildren() do
	FireModes[module.Name] = require(module)
end

local IN_WORLD_BOSS_ATTRIBUTE = "InWorldBoss"
local PARTY_ID_ATTRIBUTE = "PartyId"

local ShotService = {}

local function seesShotsOf(viewer: Player, shooter: Player): boolean
	if viewer == shooter then
		return false
	end
	if viewer:GetAttribute(IN_WORLD_BOSS_ATTRIBUTE) == true and shooter:GetAttribute(IN_WORLD_BOSS_ATTRIBUTE) == true then
		return true
	end
	local partyId = shooter:GetAttribute(PARTY_ID_ATTRIBUTE)
	return partyId ~= nil and viewer:GetAttribute(PARTY_ID_ATTRIBUTE) == partyId
end

local function onShot(player: Player, record: any)
	if typeof(record) ~= "table" or typeof(record.Direction) ~= "Vector3" or typeof(record.Seed) ~= "number" then
		return
	end
	local direction = record.Direction
	if direction.Magnitude < 0.5 or direction.Magnitude > 1.5 or direction ~= direction then
		return
	end
	local shot = WeaponValidator.OpenShot(player, record)
	if not shot then
		return
	end
	local landing = record.Landing
	local reach = FireModes[shot.Config.FireMode].Reach(shot.Config, shot.Step)
	if typeof(landing) ~= "Vector3" or landing ~= landing or shot:DistanceTo(landing) > reach then
		landing = nil
	end

	local relay = Net:UnreliableRemoteEvent(RemoteConfig.Combat.ShotFired.Name)
	local data = {
		UserId = player.UserId,
		WeaponId = record.WeaponId,
		Direction = direction.Unit,
		Seed = record.Seed,
		Landing = landing,
	}
	for _, viewer in Players:GetPlayers() do
		if seesShotsOf(viewer, player) then
			relay:FireClient(viewer, data)
		end
	end
end

function ShotService.Start()
	Net:Connect(RemoteConfig.Combat.Shot.Name, onShot)
end

return ShotService
