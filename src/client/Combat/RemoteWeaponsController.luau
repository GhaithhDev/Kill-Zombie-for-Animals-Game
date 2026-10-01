--[[
	RemoteWeaponsController

	Every other member of the local player's party, and while the local player
	is in the world boss fight every other participant, gets a WeaponInstance
	for their weapon on this client (IsLocal = false), so their world juice
	(the swing trail) shows here too. Camera and sound juice skip themselves on
	non-local weapons.

	It costs no network traffic: swing animations played on a character already
	replicate, so a swing is detected when one of that weapon's
	SwingAnimations starts playing on their Animator.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local AnimationsConfig = require(ReplicatedStorage.Shared.Configs.Animations.AnimationsConfig)
local WeaponsConfig = require(ReplicatedStorage.Shared.Configs.WeaponsConfig)

--//Packages
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

--//Combat
local WeaponInstance = require(ReplicatedStorage.Shared.Combat.WeaponInstance)

local localPlayer = Players.LocalPlayer

local IN_WORLD_BOSS_ATTRIBUTE = "InWorldBoss"
local PARTY_ID_ATTRIBUTE = "PartyId"
local WEAPON_ID_ATTRIBUTE = "WeaponId"
-- A remote swing's trail turns off when its animation stops, or after this
-- long if the Stopped signal never comes.
local MAX_SWING_TIME = 0.5

local RemoteWeaponsController = {}

local watched: { [Player]: any } = {} -- [player] = Trove
local swingIdCache: { [string]: { [string]: true } } = {}

-- The numeric asset ids of a weapon's SwingAnimations, however they're nested.
local function swingIdsFor(weaponId: string): { [string]: true }
	local cached = swingIdCache[weaponId]
	if cached then
		return cached
	end

	local ids = {}
	local function add(value: any)
		if typeof(value) == "table" then
			for _, entry in value do
				add(entry)
			end
		elseif typeof(value) == "string" then
			local id = AnimationsConfig[value]
			local digits = id and string.match(id, "%d+")
			if digits then
				ids[digits] = true
			end
		end
	end
	local config = WeaponsConfig.Items[weaponId]
	add(config and config.SwingAnimations)

	swingIdCache[weaponId] = ids
	return ids
end

local function bindCharacter(character: Model, trove)
	local weapon = nil
	trove:Add(function()
		if weapon then
			weapon:Destroy()
			weapon = nil
		end
	end)

	local function onChildAdded(child: Instance)
		local weaponId = child:IsA("Model") and child:GetAttribute(WEAPON_ID_ATTRIBUTE)
		if not weaponId or not WeaponsConfig.Items[weaponId] then
			return
		end
		if weapon then
			weapon:Destroy()
		end
		weapon = WeaponInstance.new(weaponId, child, character, false)
	end
	trove:Connect(character.ChildAdded, onChildAdded)
	trove:Connect(character.ChildRemoved, function(child)
		if weapon and child == weapon.Model then
			weapon:Destroy()
			weapon = nil
		end
	end)
	for _, child in character:GetChildren() do
		onChildAdded(child)
	end

	local humanoid = character:WaitForChild("Humanoid", 10)
	local animator = humanoid and humanoid:WaitForChild("Animator", 10) :: Animator?
	if not animator or not character.Parent then
		return
	end
	trove:Connect(animator.AnimationPlayed, function(track: AnimationTrack)
		local current = weapon
		local animation = track.Animation
		local digits = animation and string.match(animation.AnimationId, "%d+")
		if not current or not digits or not swingIdsFor(current.Id)[digits] then
			return
		end

		local attack = { ChainStep = 1 }
		current.Events.Swing:Fire(attack)
		local ended = false
		local function finish()
			if not ended then
				ended = true
				current.Events.SwingEnd:Fire(attack)
			end
		end
		track.Stopped:Once(finish)
		task.delay(MAX_SWING_TIME, finish)
	end)
end

local function watch(player: Player)
	if watched[player] then
		return
	end
	local trove = Trove.new()
	watched[player] = trove

	local characterTrove = trove:Extend()
	local function onCharacter(character: Model)
		characterTrove:Clean()
		task.spawn(bindCharacter, character, characterTrove)
	end
	trove:Connect(player.CharacterAdded, onCharacter)
	if player.Character then
		onCharacter(player.Character)
	end
end

local function unwatch(player: Player)
	local trove = watched[player]
	if trove then
		watched[player] = nil
		trove:Destroy()
	end
end

local function refresh(player: Player)
	local bothInBoss = localPlayer:GetAttribute(IN_WORLD_BOSS_ATTRIBUTE) == true
		and player:GetAttribute(IN_WORLD_BOSS_ATTRIBUTE) == true
	local partyId = localPlayer:GetAttribute(PARTY_ID_ATTRIBUTE)
	local sameParty = partyId ~= nil and player:GetAttribute(PARTY_ID_ATTRIBUTE) == partyId
	local shouldWatch = player ~= localPlayer and (bothInBoss or sameParty)
	if shouldWatch then
		watch(player)
	else
		unwatch(player)
	end
end

local function refreshAll()
	for _, player in Players:GetPlayers() do
		refresh(player)
	end
end

local function onPlayerAdded(player: Player)
	local function onChanged()
		if player == localPlayer then
			refreshAll()
		else
			refresh(player)
		end
	end
	player:GetAttributeChangedSignal(IN_WORLD_BOSS_ATTRIBUTE):Connect(onChanged)
	player:GetAttributeChangedSignal(PARTY_ID_ATTRIBUTE):Connect(onChanged)
	refresh(player)
end

function RemoteWeaponsController.Start()
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(unwatch)
end

return RemoteWeaponsController
