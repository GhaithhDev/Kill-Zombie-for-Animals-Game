--[[
	CombatDevController

	Test keys for combat. Q works only for devs (AdminConfig.IsAdmin: the
	whitelist in a live game, anyone in Studio while it's off), checked on both
	sides. B, U and H fire from any client, but the server ignores them outside
	Studio. J and V are local and Studio only.
	  Q  cycle the equipped weapon
	  B  spawn the world boss now, skipping the schedule and countdown
	  U  open every boss fight on your run: every stage before each boss
	     counts as cleared (teleport past the walls of later biomes). Press
	     it away from the safe zone: a run with everyone home resets at once.
	  H  the bosses in your fights drop to 45% health, starting their phase 2
	  J  throws you as if hit from in front: the knockback slide, the stun
	     bar, the dazed sit and the stars (CombatConfig.DEV_STUN). Pressed
	     while stunned, it adds another stun's length. Local only, and only
	     in Studio.
	  V  replays the new-weapon reveal of the weapon in hand
	     (WeaponShopConfig.REVEAL.DEV_KEY). Local only, and only in Studio.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

--//Configs
local AdminConfig = require(ReplicatedStorage.Shared.Configs.AdminConfig)
local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Modules
local LocalKnockback = require(ReplicatedStorage.Shared.Combat.Hazards.LocalKnockback)
local Stun = require(ReplicatedStorage.Shared.Combat.Stun)

local WeaponShopConfig = require(ReplicatedStorage.Shared.Configs.WeaponShopConfig)
local WeaponRevealController = require(script.Parent.WeaponRevealController)

local DEV_STUN = CombatConfig.DEV_STUN

local CombatDevController = {}

-- J: a throw from DEV_STUN.DISTANCE in front of the character. Pressed
-- while stunned, it adds a whole stun on top of what's left, so each press
-- extends it (a real hit only pushes the end out to its own length).
local function throwSelf()
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local _, endsAt = Stun.Window()
	local remaining = math.max(endsAt - os.clock(), 0)
	local seconds = remaining + math.max(DEV_STUN.STUN, CombatConfig.STUN.MIN_SECONDS)
	local from = root.Position + root.CFrame.LookVector * DEV_STUN.DISTANCE
	LocalKnockback.Apply(from, DEV_STUN.FORCE, DEV_STUN.UP, seconds)
end

local KEYS = {
	[Enum.KeyCode.Q] = RemoteConfig.Combat.CycleWeapon.Name,
	[Enum.KeyCode.B] = RemoteConfig.WorldBoss.SpawnNow.Name,
	[Enum.KeyCode.U] = RemoteConfig.Areas.DevOpenBossFights.Name,
	[Enum.KeyCode.H] = RemoteConfig.Combat.DevHurtBosses.Name,
}

function CombatDevController.Start()
	--[[if not RunService:IsStudio() then
		return
	end]]

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if not gameProcessed and input.KeyCode == DEV_STUN.KEY and RunService:IsStudio() then
			throwSelf()
			return
		end
		if not gameProcessed and input.KeyCode == WeaponShopConfig.REVEAL.DEV_KEY and RunService:IsStudio() then
			local weaponId = Players.LocalPlayer:GetAttribute("EquippedWeapon")
			if weaponId then
				task.spawn(WeaponRevealController.Play, weaponId)
			end
			return
		end
		local remoteName = not gameProcessed and KEYS[input.KeyCode]
		if remoteName == RemoteConfig.Combat.CycleWeapon.Name and not AdminConfig.IsAdmin(Players.LocalPlayer) then
			return
		end
		if remoteName then
			Net:RemoteEvent(remoteName):FireServer()
		end
	end)
end

return CombatDevController
