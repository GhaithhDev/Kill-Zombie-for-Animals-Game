--[[
	RemoteWeaponsController

	Every other member of the local player's party, and while the local player
	is in the world boss fight every other participant, gets a WeaponInstance
	for their weapon on this client (IsLocal = false), so their world juice
	(the swing trail) shows here too. Camera and sound juice skip themselves on
	non-local weapons.

	A melee swing costs no network traffic: swing animations played on a
	character already replicate, so a swing is detected when one of that
	weapon's SwingAnimations starts playing on their Animator. Which animation
	it is gives the chain step, and Fired follows at that step's HitTime, so
	step-by-step juice (the slash effects) matches what they swung. A gun's shots
	come from the server instead (Combat.ShotFired), and are drawn from the
	gun's muzzle here (its fire mode's Replay). A Stream's or Beam's ticks draw
	nothing there: its spray or beam is its juice (FlameStream, LaserBeam), on
	the Fired fired here.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local AnimationsConfig = require(ReplicatedStorage.Shared.Configs.Animations.AnimationsConfig)
local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local WeaponsConfig = require(ReplicatedStorage.Shared.Configs.WeaponsConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

--//Combat
local Combat = ReplicatedStorage.Shared.Combat
local AttackConfig = require(Combat.AttackConfig)
local WeaponInstance = require(Combat.WeaponInstance)
local WeaponStats = require(Combat.WeaponStats)

local FireModes = {}
for _, module in Combat.FireModes:GetChildren() do
	FireModes[module.Name] = require(module)
end

local localPlayer = Players.LocalPlayer

local IN_WORLD_BOSS_ATTRIBUTE = "InWorldBoss"
local PARTY_ID_ATTRIBUTE = "PartyId"
local WEAPON_ID_ATTRIBUTE = "WeaponId"
-- A remote swing's trail turns off when its animation stops, or after this
-- long if the Stopped signal never comes.
local MAX_SWING_TIME = 0.5

local RemoteWeaponsController = {}

local watched: { [Player]: any } = {} -- [player] = Trove
-- Each watched player's weapon, while they have one.
local weapons: { [Player]: any } = {}
local swingIdCache: { [string]: { [string]: number } } = {}

-- The numeric asset ids of a weapon's SwingAnimations, however they're nested,
-- each to the chain step it plays (1 on a weapon that doesn't chain).
local function swingIdsFor(weaponId: string): { [string]: number }
	local cached = swingIdCache[weaponId]
	if cached then
		return cached
	end

	local ids = {}
	local function add(value: any, step: number)
		if typeof(value) == "table" and value.Name ~= nil then
			add(value.Name, step) -- { Name, Speed }
		elseif typeof(value) == "table" then
			for _, entry in value do
				add(entry, step)
			end
		elseif typeof(value) == "string" then
			local id = AnimationsConfig[value]
			local digits = id and string.match(id, "%d+")
			if digits and not ids[digits] then
				ids[digits] = step
			end
		end
	end
	local config = WeaponsConfig.Items[weaponId]
	local animations = config and config.SwingAnimations
	if config and config.ChainAttack and typeof(animations) == "table" and animations.Name == nil then
		-- One entry per step, each maybe a set of variants.
		for step, entry in animations do
			add(entry, step)
		end
	else
		add(animations, 1)
	end

	swingIdCache[weaponId] = ids
	return ids
end

local function dropWeapon(player: Player)
	local weapon = weapons[player]
	if weapon then
		weapons[player] = nil
		weapon:Destroy()
	end
end

local function bindCharacter(player: Player, character: Model, trove)
	trove:Add(function()
		dropWeapon(player)
	end)

	local function onChildAdded(child: Instance)
		local weaponId = child:IsA("Model") and child:GetAttribute(WEAPON_ID_ATTRIBUTE)
		if not weaponId or not WeaponsConfig.Items[weaponId] then
			return
		end
		dropWeapon(player)
		weapons[player] = WeaponInstance.new(weaponId, child, character, false)
	end
	trove:Connect(character.ChildAdded, onChildAdded)
	trove:Connect(character.ChildRemoved, function(child)
		local weapon = weapons[player]
		if weapon and child == weapon.Model then
			dropWeapon(player)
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
		local current = weapons[player]
		local animation = track.Animation
		local digits = animation and string.match(animation.AnimationId, "%d+")
		local step = current and digits and swingIdsFor(current.Id)[digits]
		if not current or not step then
			return
		end
		-- A gun's shots arrive from the server (onShotFired).
		if FireModes[current.Config.FireMode].AnnouncesShots then
			return
		end

		local attack = { ChainStep = step }
		current.Events.Swing:Fire(attack)
		task.delay(WeaponStats.Get(current.Config, "HitTime", step), function()
			-- Still the same weapon in hand: a swap or death destroys it.
			if weapons[player] == current then
				current.Events.Fired:Fire({ ChainStep = step })
			end
		end)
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
		task.spawn(bindCharacter, player, character, characterTrove)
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

-- Another player's gun fired: its muzzle flashes, it kicks, and its shot is
-- drawn here. Only for players being watched (same party, or both fighting
-- the world boss), which is also who the server sends shots to.
local function onShotFired(data: any)
	if typeof(data) ~= "table" or typeof(data.Direction) ~= "Vector3" or typeof(data.Seed) ~= "number" then
		return
	end
	local player = Players:GetPlayerByUserId(data.UserId)
	local weapon = player and weapons[player]
	if not weapon or weapon.Id ~= data.WeaponId then
		return
	end
	-- A special attack's strike flies on its own config.
	local config = if AttackConfig.HasStrike(data.WeaponId, data.Strike)
		then AttackConfig.Of(data.WeaponId, data.Strike)
		else weapon.Config
	local fireMode = FireModes[config.FireMode]
	if not fireMode.Replay then
		return
	end

	local muzzle = weapon.Model:FindFirstChild("Muzzle", true)
	local root = weapon.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local origin = if muzzle and muzzle:IsA("Attachment") then muzzle.WorldPosition elseif root then root.Position else nil
	if not origin then
		return
	end

	local attack = { ChainStep = 1 }
	weapon.Events.Swing:Fire(attack)
	weapon.Events.Fired:Fire(attack)
	local landing = if typeof(data.Landing) == "Vector3" then data.Landing else nil
	-- A Chain bolt's points (the server checked them).
	local path = if typeof(data.Path) == "table" then data.Path else nil
	fireMode.Replay(config, origin, data.Direction.Unit, data.Seed, weapon, landing, path)
	task.delay(CombatConfig.SWING_FOLLOW_THROUGH, function()
		weapon.Events.SwingEnd:Fire(attack)
	end)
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

-- The WeaponInstance of a watched player's weapon, if they have one here
-- (SpecialAttackController draws their specials from it).
function RemoteWeaponsController.WeaponOf(player: Player): any?
	return weapons[player]
end

function RemoteWeaponsController.Start()
	Net:ConnectUnreliable(RemoteConfig.Combat.ShotFired.Name, onShotFired)

	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(unwatch)
end

return RemoteWeaponsController
