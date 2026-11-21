--[[
	InArea

	Whether the local player is standing in the area an enemy is fighting
	in. Every party member draws every one of the party's fights, from
	anywhere, so a client-side effect that grabs the player (a phase's
	camera, a whirlpool's pull) checks this first: it's only for players in
	that fight's area.

	An area fight goes by the Player attribute "CombatArea" (AreaPresence);
	an event fight (the world boss's arena) has no such area, so it goes by
	whether the player stands in the fight's box.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)

local AREA_ATTRIBUTE = "CombatArea"

local InArea = {}

function InArea.LocalPlayerIn(enemy): boolean
	local encounter = enemy.Context.Encounters[enemy.EncounterId]
	if not encounter then
		return false
	end
	if AreasConfig.Items[encounter.Area] == nil then
		return enemy.Context:StandsIn(enemy.EncounterId)
	end
	return Players.LocalPlayer:GetAttribute(AREA_ATTRIBUTE) == encounter.Area
end

return InArea
