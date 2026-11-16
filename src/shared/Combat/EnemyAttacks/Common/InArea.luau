--[[
	InArea

	Whether the local player is standing in the area an enemy is fighting
	in. Every party member draws every one of the party's fights, from
	anywhere, so a client-side effect that grabs the player (a phase's
	camera, a whirlpool's pull) checks this first: it's only for players in
	that fight's area.

	Reads the Player attribute "CombatArea" (AreaPresence).
]]

local Players = game:GetService("Players")

local AREA_ATTRIBUTE = "CombatArea"

local InArea = {}

function InArea.LocalPlayerIn(enemy): boolean
	local encounter = enemy.Context.Encounters[enemy.EncounterId]
	return encounter ~= nil and Players.LocalPlayer:GetAttribute(AREA_ATTRIBUTE) == encounter.Area
end

return InArea
