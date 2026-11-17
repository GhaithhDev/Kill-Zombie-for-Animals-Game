--[[
	SpecialAttackService

	Every weapon's special attack (SpecialAttacksConfig), on the server. A
	player uses one with Combat.Special; it counts when the weapon is the one
	in hand, usable, past EQUIP_DELAY, and its cooldown is over (give or take
	COOLDOWN_TOLERANCE). Then:
	  - its cooldown starts. Cooldowns are kept per weapon, so swapping
	    weapons never resets one
	  - WeaponValidator opens a window for its strikes (the hits the client
	    reports with Strike), which every fight type checks like any attack,
	    measured from where the player stood
	  - the players who draw the user's shots (ShotService.SeesShotsOf) get
	    Combat.SpecialUsed, with what the client sent to draw it, trimmed to
	    sane values

	A use that doesn't count gets Combat.SpecialRefused, so the client calls
	off what it started. Requests closer together than REQUEST_GAP are
	dropped unanswered.

	The special of the weapon in hand is published as two Player attributes
	(SpecialAttacksConfig.READY_AT_ATTRIBUTE, the server time it's ready, and
	COOLDOWN_ATTRIBUTE), refreshed on every use and weapon change, and only
	written when they change; the HUD button reads them.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

--//Configs
local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local SpecialAttacksConfig = require(ReplicatedStorage.Shared.Configs.SpecialAttacksConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Services
local ShotService = require(ServerScriptService.Server.Combat.ShotService)
local WeaponService = require(ServerScriptService.Server.Combat.WeaponService)
local WeaponValidator = require(ServerScriptService.Server.Combat.WeaponValidator)

local SpecialAttackService = {}

-- When each player's special of each weapon is ready again (os.clock).
local readyAt: { [Player]: { [string]: number } } = {}
-- When each player last asked (os.clock), for REQUEST_GAP.
local lastRequest: { [Player]: number } = {}
-- Server times within this many seconds count as the same ready time, so
-- a republish that changes nothing isn't sent to every client.
local READY_MATCH = 0.05

local function livingRoot(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return nil
	end
	return character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- Puts the special of the weapon in hand on the player's attributes.
local function publish(player: Player)
	local weaponId = WeaponService.GetEquipped(player)
	local special = weaponId and SpecialAttacksConfig.Items[weaponId]
	if not special then
		player:SetAttribute(SpecialAttacksConfig.READY_AT_ATTRIBUTE, nil)
		player:SetAttribute(SpecialAttacksConfig.COOLDOWN_ATTRIBUTE, nil)
		return
	end
	local times = readyAt[player]
	local now = Workspace:GetServerTimeNow()
	local remaining = math.max(0, (times and times[weaponId] or 0) - os.clock())
	local current = player:GetAttribute(SpecialAttacksConfig.READY_AT_ATTRIBUTE)
	-- A special that's ready may show any time already past.
	local unchanged = typeof(current) == "number"
		and (
			if remaining > 0 then math.abs(current - (now + remaining)) <= READY_MATCH else current <= now
		)
	if not unchanged then
		player:SetAttribute(SpecialAttacksConfig.READY_AT_ATTRIBUTE, now + remaining)
	end
	if player:GetAttribute(SpecialAttacksConfig.COOLDOWN_ATTRIBUTE) ~= special.Cooldown then
		player:SetAttribute(SpecialAttacksConfig.COOLDOWN_ATTRIBUTE, special.Cooldown)
	end
end

local function validPoint(value: any, root: BasePart): boolean
	return typeof(value) == "Vector3"
		and value == value
		and (value - root.Position).Magnitude <= SpecialAttacksConfig.SHOW_REACH
end

-- What teammates get to draw the special: only fields of the right type,
-- points near the user, at most MAX_SHOW_POINTS of them.
local function readShow(raw: any, root: BasePart): { [string]: any }
	local show = {}
	if typeof(raw) ~= "table" then
		return show
	end
	if validPoint(raw.Point, root) then
		show.Point = raw.Point
	end
	local direction = raw.Direction
	if typeof(direction) == "Vector3" and direction == direction and direction.Magnitude > 0.5 then
		show.Direction = direction.Unit
	end
	if typeof(raw.Seed) == "number" and raw.Seed == raw.Seed then
		show.Seed = math.floor(raw.Seed)
	end
	if typeof(raw.Points) == "table" then
		local points = {}
		for i = 1, math.min(#raw.Points, SpecialAttacksConfig.MAX_SHOW_POINTS) do
			if validPoint(raw.Points[i], root) then
				table.insert(points, raw.Points[i])
			end
		end
		show.Points = points
	end
	return show
end

local function onSpecial(player: Player, weaponId: any, rawShow: any)
	local clock = os.clock()
	if typeof(weaponId) ~= "string" or clock - (lastRequest[player] or 0) < SpecialAttacksConfig.REQUEST_GAP then
		return
	end
	lastRequest[player] = clock
	local special = SpecialAttacksConfig.Items[weaponId]
	local equipped, equippedAt = WeaponService.GetEquipped(player)
	local root = livingRoot(player)
	local times = readyAt[player]
	if
		not special
		or not times
		or not root
		or weaponId ~= equipped
		or not WeaponService.CanAttack(player)
		or clock - equippedAt < CombatConfig.EQUIP_DELAY
		or clock < (times[weaponId] or 0) - SpecialAttacksConfig.COOLDOWN_TOLERANCE
	then
		-- The client started it already: call it off and set the HUD straight.
		Net:RemoteEvent(RemoteConfig.Combat.SpecialRefused.Name):FireClient(player, weaponId)
		publish(player)
		return
	end

	times[weaponId] = clock + special.Cooldown
	WeaponValidator.OpenSpecial(player, weaponId, special.Duration, (root :: BasePart).Position)
	publish(player)

	local show = readShow(rawShow, root :: BasePart)
	local relay = Net:RemoteEvent(RemoteConfig.Combat.SpecialUsed.Name)
	for _, viewer in Players:GetPlayers() do
		if ShotService.SeesShotsOf(viewer, player) then
			relay:FireClient(viewer, player.UserId, weaponId, show)
		end
	end
end

local function onPlayerAdded(player: Player)
	readyAt[player] = {}
	player:GetAttributeChangedSignal("EquippedWeapon"):Connect(function()
		publish(player)
	end)
	publish(player)
end

function SpecialAttackService.Start()
	Net:Connect(RemoteConfig.Combat.Special.Name, onSpecial)
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		readyAt[player] = nil
		lastRequest[player] = nil
	end)
end

return SpecialAttackService
