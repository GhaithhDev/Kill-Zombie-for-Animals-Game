--[[
	SolidWhenClear

	Turns a part an attack leaves in the world solid to players (FenceLine's
	fences, DropRain's coffins), but only once the local player isn't inside
	it: each client turns only its own copy solid, so only its own character
	could be wedged, and this makes sure it never is. Gives up on a part
	that's gone or has started fading (its "Fading" attribute).

	Shots, shells and enemy footing still pass through it, because it lives
	in WorldFilter's props folder.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

-- Seconds between checks of whether the local player has stepped out.
local RETRY = 0.2

local SolidWhenClear = {}

-- Sets the "Fading" attribute that stops a pending Turn, and makes the part
-- passable again; call it as the part starts to fade or sink.
function SolidWhenClear.Release(part: BasePart)
	part:SetAttribute("Fading", true)
	part.CanCollide = false
end

-- Makes `part` solid as soon as the local player is out of it.
function SolidWhenClear.Turn(part: BasePart)
	if not part.Parent or part:GetAttribute("Fading") then
		return
	end
	local character = Players.LocalPlayer.Character
	if character then
		local params = OverlapParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { character }
		if #Workspace:GetPartsInPart(part, params) > 0 then
			task.delay(RETRY, SolidWhenClear.Turn, part)
			return
		end
	end
	part.CanCollide = true
end

return SolidWhenClear
