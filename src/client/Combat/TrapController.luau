--[[
	TrapController

	The local player locked in a cage (TrapService, Shared.Combat.Trap): the
	moment it slams shut (a shake, a rattle and a buzz) and the movement lock
	while it lasts (MovementLock key "Trap"); weapons and stuns check
	Trap.IsTrapped themselves. Being let out plays the freed sound; the cage
	opening is LockedCageController's.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local TrapConfig = require(ReplicatedStorage.Shared.Configs.TrapConfig)

--//Packages
local HapticUtils = require(ReplicatedStorage.Shared.Packages.HapticUtils)
local MovementLock = require(ReplicatedStorage.Shared.Packages.MovementLock)

--//Modules
local JuiceDirector = require(ReplicatedStorage.Shared.Combat.Juice.JuiceDirector)
local Stun = require(ReplicatedStorage.Shared.Combat.Stun)
local Trap = require(ReplicatedStorage.Shared.Combat.Trap)

local CLIENT = TrapConfig.CLIENT
local LOCK_KEY = "Trap"

local TrapController = {}

local trapped = false

local function refresh()
	local now = Trap.IsTrapped()
	if now == trapped then
		return
	end
	trapped = now
	if now then
		-- A stun already running would hold them on its own timer; the cage
		-- holds them now.
		Stun.Clear()
		MovementLock.Lock(LOCK_KEY)
		JuiceDirector.Shake(CLIENT.TRAPPED_SHAKE)
		JuiceDirector.PlaySound(CLIENT.TRAPPED_SOUND)
		HapticUtils.Play(CLIENT.TRAPPED_HAPTIC)
	else
		MovementLock.Unlock(LOCK_KEY)
		-- Let go by dying isn't being freed.
		local character = Players.LocalPlayer.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health > 0 then
			JuiceDirector.PlaySound(CLIENT.FREED_SOUND)
		end
	end
end

function TrapController.Start()
	Trap.Changed():Connect(refresh)
	refresh()
end

return TrapController
