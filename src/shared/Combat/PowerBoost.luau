--[[
	PowerBoost

	A player's damage multiplier, the same on client and server: the timed x2
	Power boost (the PowerBoostEndsAt Player attribute, against server time),
	the 2x Power pass (Power2xPass) and the Server Power Boost (its Workspace
	attribute), multiplied together (PowerBoostConfig). PowerBoostService and
	ServerBoostService keep the attributes. A hit landing on the very edge of
	a boost may be judged differently by the two sides; the server's health
	updates settle it.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local BoostPassesConfig = require(ReplicatedStorage.Shared.Configs.BoostPassesConfig)
local PowerBoostConfig = require(ReplicatedStorage.Shared.Configs.PowerBoostConfig)
local ServerBoostConfig = require(ReplicatedStorage.Shared.Configs.ServerBoostConfig)

local SERVER_POWER = ServerBoostConfig.Kinds.Power

local PowerBoost = {}

function PowerBoost.MultiplierOf(player: Player?): number
	local multiplier = 1
	if player then
		local endsAt = player:GetAttribute(PowerBoostConfig.ENDS_AT_ATTRIBUTE)
		if type(endsAt) == "number" and Workspace:GetServerTimeNow() < endsAt then
			multiplier *= PowerBoostConfig.MULTIPLIER
		end
		if player:GetAttribute(PowerBoostConfig.PASS_ATTRIBUTE) == true then
			multiplier *= BoostPassesConfig.Power2x.Multiplier
		end
	end
	local server = Workspace:GetAttribute(SERVER_POWER.MultiplierAttribute)
	if type(server) == "number" and server > 1 then
		multiplier *= server
	end
	return multiplier
end

return PowerBoost
