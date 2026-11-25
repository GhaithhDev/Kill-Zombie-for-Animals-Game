--[[
	PlayerWalkSpeed

	A player's normal walk speed: StarterPlayer.CharacterWalkSpeed plus their
	speed upgrades (SpeedUpgradeConfig, the Player attribute it keeps), or the
	admin panel's speed (the AdminWalkSpeed attribute) while one is set.
	Anything that puts WalkSpeed back to normal (a slow ending, the admin
	reset) asks here rather than reading StarterPlayer, so it never takes the
	upgrade away. The same on server and client.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local SpeedUpgradeConfig = require(ReplicatedStorage.Shared.Configs.SpeedUpgradeConfig)

local PlayerWalkSpeed = {}

-- Studs a second the upgrades add.
function PlayerWalkSpeed.Bonus(player: Player): number
	local count = player:GetAttribute(SpeedUpgradeConfig.ATTRIBUTE)
	return (if typeof(count) == "number" then count else 0) * SpeedUpgradeConfig.PER_PURCHASE
end

function PlayerWalkSpeed.Base(player: Player): number
	local admin = player:GetAttribute("AdminWalkSpeed")
	if typeof(admin) == "number" then
		return admin
	end
	return StarterPlayer.CharacterWalkSpeed + PlayerWalkSpeed.Bonus(player)
end

return PlayerWalkSpeed
