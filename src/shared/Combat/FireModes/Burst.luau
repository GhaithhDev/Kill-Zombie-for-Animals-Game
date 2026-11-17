--[[
	Burst

	A blast at a point with no shell to fly there: a special attack's strike
	round the player (Whirlwind, Flash Freeze, Ring of Fire) or at a point it
	picked (Earthsplitter's landing, a Singularity, an Armageddon shell, a
	Storm Field zap). Every target within BlastRadius of the point is struck,
	nearest first and at most MaxTargets, the way an Explosive shell's burst
	strikes (Explosive.StrikeAt), and its damage falls off the same way unless
	the config sets Falloff = false.

	The point is shot.Center, else the attacker. The server holds it to
	within Offset studs (default 0) of the attacker (ReadBlast) and checks
	every target against it, as for a shell's burst.

	Needs BlastRadius; reads Offset and Falloff. Fire mode interface: see
	Melee's header.
]]

local Explosive = require(script.Parent.Explosive)

local Burst = {}

Burst.AnnouncesShots = false
Burst.AimsAtClick = false
Burst.Falloff = Explosive.Falloff

-- How far from the attacker the centre may be.
local function offsetOf(weaponConfig): number
	return weaponConfig.Offset or 0
end

function Burst.Reach(weaponConfig, _step: number): number
	return offsetOf(weaponConfig) + weaponConfig.BlastRadius
end

-- Server: the centre a hit record names, if it's within Offset (plus
-- `tolerance`) of the attacker and the same as the strike's other hits.
function Burst.ReadBlast(shot, record: any, tolerance: number): Vector3?
	local point = if typeof(record) == "table" then record.Blast else nil
	if typeof(point) ~= "Vector3" or point ~= point then
		return nil
	end
	if shot:DistanceTo(point) > offsetOf(shot.Config) + tolerance then
		return nil
	end
	return if shot:PinBlast(point) then point else nil
end

function Burst.Fire(shot)
	local root: CFrame = shot.Root
	Explosive.StrikeAt(shot, shot.Center or root.Position)
end

return Burst
