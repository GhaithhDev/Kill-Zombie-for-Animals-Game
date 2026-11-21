--[[
	Trap

	Whether the local player is locked in a cage (TrapService sets the Player
	attribute TrapConfig.ATTRIBUTE). While trapped they can't attack
	(WeaponController), and throws, pulls and stuns pass them by
	(LocalKnockback, Stun): a caged player can only be hurt. TrapController
	holds their movement and plays the moment. Client only.
]]

--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TrapConfig = require(ReplicatedStorage.Shared.Configs.TrapConfig)

local Trap = {}

function Trap.IsTrapped(): boolean
	return Players.LocalPlayer:GetAttribute(TrapConfig.ATTRIBUTE) == true
end

-- Fires (trapped: boolean) when it changes.
function Trap.Changed(): RBXScriptSignal
	return Players.LocalPlayer:GetAttributeChangedSignal(TrapConfig.ATTRIBUTE)
end

return Trap
