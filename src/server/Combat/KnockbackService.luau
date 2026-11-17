--[[
	KnockbackService

	The server's "throw this player away from something and stun them", for
	the hits the server applies itself: the world boss's attacks
	(WorldBossService) and the older enemy attacks that hit through Hits
	(EncounterService). Each caller passes its own force and stun numbers.

	A player's own client runs their character's physics, so the throw is
	sent to it (Combat.Thrown) and played there by LocalKnockback, the same
	throw a hazard hit gets: the slide, the dazed sit with stars, and the
	stun bar (Shared.Combat.Stun).
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

local KnockbackService = {}

-- Throws the player whose character `rig` is away from sourcePosition (flat)
-- at `force` studs a second, `upwardForce` up, stunned for stunDuration.
function KnockbackService.Throw(rig: Model, sourcePosition: Vector3, force: number, upwardForce: number, stunDuration: number)
	local player = Players:GetPlayerFromCharacter(rig)
	local humanoid = rig:FindFirstChildOfClass("Humanoid")
	if not player or not humanoid or humanoid.Health <= 0 then
		return
	end
	Net:RemoteEvent(RemoteConfig.Combat.Thrown.Name)
		:FireClient(player, sourcePosition.X, sourcePosition.Z, force, upwardForce, stunDuration)
end

return KnockbackService
