--[[
	StunPoses

	The player's dazed sit while stunned by a throw (CombatConfig.STUN,
	StunPoseController), built by PlayerPoses: run this file with
	PlayerPoses.luau pasted in front of it, one chunk, in the Edit DataModel.
	It builds into ReplicatedStorage.Shared.Assets.KeyframeSequences.Player,
	where the AnimationsConfig value "kfs:Player/Stunned" previews it in
	Studio playtests; once published, the source moves to
	ServerStorage.KeyframeSequences.Player.

	  Stunned   Sitting on the ground, knees up, hands resting on the knees,
	            the upper body and head swaying round in a slow dizzy circle.
	            Loops (STUN.ANIMATION blends it in and out), at Action4, above
	            the weapon's hold, shots and specials.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- No weapon pose: the hands go where the sit puts them, and whatever is in
-- the right hand rides along.
local WEAPONS = { Hands = { Free = true } }

-- The sit: the hips dropped to the ground (standing, the hip joints are 2
-- studs up), leaning back a little, feet flat and close enough that the
-- knees come up, hands resting on the knees.
local SIT = {
	Hips = { Drop = 1.75, Pitch = -12 },
	Feet = { Right = { X = 0.7, Z = -1.1, Yaw = -20 }, Left = { X = -0.7, Z = -1.0, Yaw = 20 } },
	Knees = { Right = V(0.4, 1, -0.3), Left = V(-0.4, 1, -0.3) },
	RightHand = V(0.7, -2.15, -0.75),
	LeftHand = V(-0.7, -2.15, -0.7),
	RightPole = V(1, -0.3, 0.3),
	LeftPole = V(-1, -0.3, 0.3),
	Style = CUBIC,
	Direction = IN_OUT,
}

-- One turn of the sway, a quarter at a time: the body leans round in a
-- circle and the head lolls the other way, drooping.
local PERIOD = 1.2
local SWAY = {
	{ Waist = { Roll = 8, Pitch = -3 }, Neck = { Roll = -12, Pitch = 10 } },
	{ Waist = { Pitch = 5 }, Neck = { Pitch = 16, Yaw = 6 } },
	{ Waist = { Roll = -8, Pitch = -3 }, Neck = { Roll = 12, Pitch = 10 } },
	{ Waist = { Pitch = -7 }, Neck = { Pitch = 2, Yaw = -6 } },
}
local STUNNED = {}
for i = 0, #SWAY do
	local sway = SWAY[i % #SWAY + 1]
	table.insert(STUNNED, with(SIT, { Time = PERIOD * i / #SWAY, Waist = sway.Waist, Neck = sway.Neck }))
end

return buildPlayerPoses({
	Label = "StunPoses",
	Root = ReplicatedStorage.Shared.Assets,
	Path = { "KeyframeSequences", "Player" },
	Weapons = WEAPONS,
	Sequences = {
		{ Name = "Stunned", Weapon = "Hands", Frames = STUNNED, Loop = true, Priority = Enum.AnimationPriority.Action4 },
	},
})
