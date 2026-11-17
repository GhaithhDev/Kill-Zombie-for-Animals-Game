--[[
	StunPoseController

	While the local player is stunned by a throw (a Shared.Combat.Stun with
	Pose), the character sits dazed on its backside, swaying: the looping
	STUN.ANIMATION, at Action4 so it's above the weapon's hold, shots and
	specials. It blends in as the stun starts and out as the player gets up.
	The animation replicates, and StunStarsController puts the stars on
	whoever plays it, here and on every other client.

	Tunables: CombatConfig.STUN (ANIMATION, ANIMATION_FADE_IN/OUT).
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)

--//Controllers
local AnimationController = require(script.Parent.Parent.Parent.Animation.AnimationController)

--//Modules
local Stun = require(ReplicatedStorage.Shared.Combat.Stun)

local STUN = CombatConfig.STUN

local localPlayer = Players.LocalPlayer

local StunPoseController = {}

local track: AnimationTrack? = nil
-- Whether the stun running wants the pose (Stun.Changed's last word).
local wanted = false

local function stopPose()
	if track then
		track:Stop(STUN.ANIMATION_FADE_OUT)
		track = nil
	end
end

local function startPose()
	if track and track.IsPlaying then
		return
	end
	local character = localPlayer.Character
	local started = AnimationController.Play(
		character,
		STUN.ANIMATION,
		true,
		Enum.AnimationPriority.Action4,
		STUN.ANIMATION_FADE_IN
	)
	-- Loading can yield: the stun may be over, or the character gone.
	if started and (not wanted or localPlayer.Character ~= character) then
		started:Stop(STUN.ANIMATION_FADE_OUT)
		return
	end
	track = started
end

function StunPoseController.Start()
	Stun.Changed:Connect(function(_startedAt: number, endsAt: number, _barHidden: boolean, posed: boolean)
		wanted = endsAt ~= 0 and posed
		if wanted then
			startPose()
		else
			stopPose()
		end
	end)
end

return StunPoseController
