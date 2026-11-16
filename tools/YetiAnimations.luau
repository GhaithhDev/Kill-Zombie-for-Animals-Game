--[[
	YetiAnimations

	The Undead Yeti's animations as pose data (Idle, Walk, BoulderThrow,
	FrostStomp, CrystalSlam), built into ROOT.KeyframeSequences.UndeadYeti.
	Not synced by Rojo: run it in Edit mode with tools/PoseAnimations.luau
	pasted in front of it (one chunk; its header explains how poses are
	written), then save the place.

	While AnimationsConfig points at "kfs:UndeadYeti/<Name>", ROOT must be
	Shared.Assets, where EnemyAnimations looks (Studio playtests only). Once
	they're published (Open Cloud, see the global CLAUDE.md) and
	AnimationsConfig holds their ids, set ROOT back to ServerStorage to keep
	the sources; a rebuilt one must be uploaded again and its id updated.

	Joints (the rig's Motor6Ds, the same names as the Thornstalker's): Hips
	(the whole body), Chest, Head, UpperArm_R/L (shoulders), Hand_R/L (elbows:
	the forearm and fist), Leg_R/L, Foot_R/L.

	The timings match the attacks' config (EnemiesConfig.UndeadYeti): the
	boulder lands on the lane at the throw's Windup (1.6s), lifted overhead by
	LiftTime (0.6s) and bowled over ThrowTime (0.3s); the frost stomp's foot
	lands at its Windup (1.2s) after RaiseTime (0.5s), held HoldTime (0.35s)
	and settled over SettleTime (0.5s); the crystal slam's fists hit the
	ground at its Windup (1.2s), held HoldTime (0.3s), settled over
	SettleTime (0.5s).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local RIG = ReplicatedStorage.Shared.Assets.Enemies.UndeadYeti
-- Where the sequences go: ROOT, then each folder in PATH.
local ROOT: Instance = ServerStorage
local PATH = { "KeyframeSequences", "UndeadYeti" }

------------------------------------------------------------------------
-- Poses
------------------------------------------------------------------------

-- Bent down, fists on the boulder at its feet.
local GRAB = {
	Hips = { Pos = Vector3.new(0, -2.2, 0) },
	Chest = { X = -38 },
	Head = { X = 10 },
	UpperArm_R = { X = 70, Z = -12 },
	UpperArm_L = { X = 70, Z = 12 },
	Hand_R = { X = 15 },
	Hand_L = { X = 15 },
	Leg_R = { X = 30 },
	Leg_L = { X = 30 },
	Foot_R = { X = -30 },
	Foot_L = { X = -30 },
}

-- The boulder held overhead, leaning back under it.
local OVERHEAD = {
	Chest = { X = 10 },
	Head = { X = 12 },
	UpperArm_R = { X = 170, Z = -14 },
	UpperArm_L = { X = 170, Z = 14 },
	Hand_R = { X = 20 },
	Hand_L = { X = 20 },
	Leg_R = { X = -8 },
	Leg_L = { X = 14 },
	Foot_L = { X = -10 },
}

-- Bowled: arms swung down in front, lunging into it.
local BOWLED = {
	Hips = { Pos = Vector3.new(0, -1.2, 0) },
	Chest = { X = -26 },
	Head = { X = 6 },
	UpperArm_R = { X = 55, Z = -10 },
	UpperArm_L = { X = 55, Z = 10 },
	Hand_R = { X = 5 },
	Hand_L = { X = 5 },
	Leg_R = { X = 35 },
	Leg_L = { X = -20 },
	Foot_R = { X = -30 },
	Foot_L = { X = 20 },
}

-- Reared up on the left leg, the right knee high, arms flung up and out:
-- before the frost stomp.
local REAR_STOMP = {
	Hips = { Pos = Vector3.new(0, 0.4, 0) },
	Chest = { X = 14 },
	Head = { X = 14 },
	UpperArm_R = { X = 150, Z = -40 },
	UpperArm_L = { X = 150, Z = 40 },
	Hand_R = { X = 30 },
	Hand_L = { X = 30 },
	Leg_R = { X = 70 },
	Foot_R = { X = -40 },
	Leg_L = { X = -6 },
}

-- The right foot slammed down, crouched over it, arms thrown down and out.
local STOMPED = {
	Hips = { Pos = Vector3.new(0, -1.8, 0) },
	Chest = { X = -18 },
	Head = { X = 10 },
	UpperArm_R = { X = 25, Z = -55 },
	UpperArm_L = { X = 25, Z = 55 },
	Hand_R = { X = 20 },
	Hand_L = { X = 20 },
	Leg_R = { X = 26 },
	Foot_R = { X = -26 },
	Leg_L = { X = -16 },
	Foot_L = { X = 16 },
}

-- Both fists raised high behind its head, reared back: before the slam.
local FISTS_UP = {
	Chest = { X = 16 },
	Head = { X = 12 },
	UpperArm_R = { X = 175, Z = -10 },
	UpperArm_L = { X = 175, Z = 10 },
	Hand_R = { X = 45 },
	Hand_L = { X = 45 },
	Leg_R = { X = -6 },
	Leg_L = { X = 10 },
	Foot_L = { X = -8 },
}

-- Both fists driven into the ground in front, bent right over them.
local FISTS_DOWN = {
	Hips = { Pos = Vector3.new(0, -2.4, 0) },
	Chest = { X = -42 },
	Head = { X = 22 },
	UpperArm_R = { X = 80, Z = -8 },
	UpperArm_L = { X = 80, Z = 8 },
	Hand_R = { X = 10 },
	Hand_L = { X = 10 },
	Leg_R = { X = 38 },
	Leg_L = { X = 10 },
	Foot_R = { X = -38 },
	Foot_L = { X = -10 },
}

local ANIMATIONS = {
	-- Heavy breathing, shoulders heaving, fists flexing.
	Idle = {
		Loop = true,
		Keyframes = {
			{ Time = 0, Pose = { Chest = { X = 2 }, UpperArm_R = { X = 4, Z = -5 }, UpperArm_L = { X = 4, Z = 5 } } },
			{
				Time = 1.5,
				Pose = {
					Hips = { Pos = Vector3.new(0, -0.35, 0) },
					Chest = { X = -4 },
					Head = { X = -6, Z = 4 },
					UpperArm_R = { X = 9, Z = -8 },
					UpperArm_L = { X = 9, Z = 8 },
					Hand_R = { X = 14 },
					Hand_L = { X = 14 },
				},
			},
			{ Time = 3, Pose = { Chest = { X = 2 }, UpperArm_R = { X = 4, Z = -5 }, UpperArm_L = { X = 4, Z = 5 } } },
		},
	},

	-- A lumbering, hunched stride, arms swinging wide opposite the legs. In place.
	Walk = {
		Loop = true,
		Keyframes = {
			{
				Time = 0,
				Pose = {
					Chest = { X = -10, Y = 7 },
					Leg_R = { X = 28 },
					Leg_L = { X = -26 },
					Foot_R = { X = -10 },
					Foot_L = { X = 16 },
					UpperArm_R = { X = -24, Z = -10 },
					UpperArm_L = { X = 28, Z = 10 },
					Hand_R = { X = 15 },
					Hand_L = { X = 25 },
				},
				Easing = LINEAR,
			},
			{ Time = 0.225, Pose = { Hips = { Pos = Vector3.new(0, -0.55, 0) }, Chest = { X = -10 }, UpperArm_R = { X = 0, Z = -10 }, UpperArm_L = { X = 0, Z = 10 }, Hand_R = { X = 20 }, Hand_L = { X = 20 } }, Easing = LINEAR },
			{
				Time = 0.45,
				Pose = {
					Chest = { X = -10, Y = -7 },
					Leg_R = { X = -26 },
					Leg_L = { X = 28 },
					Foot_R = { X = 16 },
					Foot_L = { X = -10 },
					UpperArm_R = { X = 28, Z = -10 },
					UpperArm_L = { X = -24, Z = 10 },
					Hand_R = { X = 25 },
					Hand_L = { X = 15 },
				},
				Easing = LINEAR,
			},
			{ Time = 0.675, Pose = { Hips = { Pos = Vector3.new(0, -0.55, 0) }, Chest = { X = -10 }, UpperArm_R = { X = 0, Z = -10 }, UpperArm_L = { X = 0, Z = 10 }, Hand_R = { X = 20 }, Hand_L = { X = 20 } }, Easing = LINEAR },
			{
				Time = 0.9,
				Pose = {
					Chest = { X = -10, Y = 7 },
					Leg_R = { X = 28 },
					Leg_L = { X = -26 },
					Foot_R = { X = -10 },
					Foot_L = { X = 16 },
					UpperArm_R = { X = -24, Z = -10 },
					UpperArm_L = { X = 28, Z = 10 },
					Hand_R = { X = 15 },
					Hand_L = { X = 25 },
				},
				Easing = LINEAR,
			},
		},
	},

	-- Ice Boulder: bends to the boulder by 0.2s, heaves it overhead by 0.6s,
	-- strains under it, swings it down over 1.3 to 1.6s, then straightens up.
	BoulderThrow = {
		Loop = false,
		Keyframes = {
			{ Time = 0, Pose = {}, Easing = CUBIC, Direction = OUT },
			{ Time = 0.2, Pose = GRAB, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 0.6, Pose = OVERHEAD, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 0.95, Pose = with(OVERHEAD, { Chest = { X = 14 }, Hips = { Pos = Vector3.new(0, -0.4, 0) } }), Easing = CUBIC, Direction = IN_OUT },
			{ Time = 1.3, Pose = with(OVERHEAD, { Chest = { X = 18 }, UpperArm_R = { X = 178, Z = -14 }, UpperArm_L = { X = 178, Z = 14 } }), Easing = CUBIC, Direction = IN },
			{ Time = 1.6, Pose = BOWLED, Easing = CUBIC, Direction = OUT },
			{ Time = 1.8, Pose = BOWLED, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 2.2, Pose = {} },
		},
	},

	-- Frost Stomp: rears up on one leg with its arms flung up by 0.5s, holds
	-- it a beat, stomps the right foot down at 1.2s (the ring goes out),
	-- holds to 1.55s, then straightens up by 2.05s.
	FrostStomp = {
		Loop = false,
		Keyframes = {
			{ Time = 0, Pose = {}, Easing = CUBIC, Direction = OUT },
			{ Time = 0.5, Pose = REAR_STOMP, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 1.05, Pose = with(REAR_STOMP, { Leg_R = { X = 78 }, Chest = { X = 17 }, Hips = { Pos = Vector3.new(0, 0.6, 0) } }), Easing = CUBIC, Direction = IN },
			{ Time = 1.2, Pose = STOMPED, Easing = CUBIC, Direction = OUT },
			{ Time = 1.55, Pose = STOMPED, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 2.05, Pose = {} },
		},
	},

	-- Crystal Lanes: raises both fists behind its head by 0.55s, winds back
	-- further, hammers them into the ground ahead at 1.2s (the crystals race
	-- out), holds to 1.5s, then straightens up by 2s.
	CrystalSlam = {
		Loop = false,
		Keyframes = {
			{ Time = 0, Pose = {}, Easing = CUBIC, Direction = OUT },
			{ Time = 0.55, Pose = FISTS_UP, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 1.05, Pose = with(FISTS_UP, { Chest = { X = 20 }, Hips = { Pos = Vector3.new(0, 0.3, 0) } }), Easing = CUBIC, Direction = IN },
			{ Time = 1.2, Pose = FISTS_DOWN, Easing = CUBIC, Direction = OUT },
			{ Time = 1.5, Pose = FISTS_DOWN, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 2, Pose = {} },
		},
	},
}

return buildPoseAnimations({ Rig = RIG, Root = ROOT, Path = PATH, Animations = ANIMATIONS, Label = "UndeadYeti" })
