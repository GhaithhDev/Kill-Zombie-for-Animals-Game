--[[
	PullZone

	Drags the local player toward a point while they stand within a radius
	of it (the Sunken Captain's whirlpool), by moving their character a
	little each frame. Each client pulls only its own character, so it's safe
	for the client to own it: a pull only ever puts a player in more danger.
	Walking away at full speed still beats it when the pull is slower than
	the player's walk.

	A character held still by something else (a stun, a cutscene: WalkSpeed
	0) or knocked down (PlatformStand) isn't pulled. Its caller decides
	whether the player is in that fight's area at all (Common/InArea).
]]

--!strict

local Players = game:GetService("Players")

local FLAT = Vector3.new(1, 0, 1)

local PullZone = {}

-- One frame of the pull: `speed` studs a second toward `center` (flat) for
-- `dt` seconds, while the local player is within `radius` studs of it and
-- further than `stopShort`.
function PullZone.Step(center: Vector3, radius: number, speed: number, stopShort: number, dt: number)
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or not root or humanoid.Health <= 0 or humanoid.WalkSpeed <= 0 or humanoid.PlatformStand then
		return
	end
	local toward = (center - root.Position) * FLAT
	local distance = toward.Magnitude
	if distance > radius or distance <= stopShort then
		return
	end
	local step = math.min(speed * dt, distance - stopShort)
	root.CFrame += toward.Unit * step
end

return PullZone
