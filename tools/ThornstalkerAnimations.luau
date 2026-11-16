--[[
	ThornstalkerAnimations

	The Thornstalker's animations as pose data (Idle, Walk, Stomp,
	RampageWindup, RampageCharge, RampageTurn, RampageStop, LogThrow), built
	into ROOT.KeyframeSequences.Thornstalker. Not synced by Rojo: run it in
	Edit mode with tools/PoseAnimations.luau pasted in front of it (one chunk;
	its header explains how poses are written), then save the place.

	While AnimationsConfig points at "kfs:Thornstalker/<Name>", ROOT must be
	Shared.Assets, where EnemyAnimations looks (Studio playtests only). Once
	they're published (Open Cloud, see the global CLAUDE.md) and
	AnimationsConfig holds their ids, set ROOT back to ServerStorage to keep
	the sources; a rebuilt one must be uploaded again and its id updated.

	Joints (the rig's Motor6Ds, the same names as the Pharaoh Mummy's): Hips
	(the whole body), Chest, Head, UpperArm_R/L (shoulders), Hand_R/L (elbows:
	the forearm and claws), Leg_R/L, Foot_R/L.

	The timings match the attacks' config (EnemiesConfig.Thornstalker): the
	stomps land as the spokes' waves erupt (Windup 1.2s, then 1s later); the
	rampage's crouch fills its Windup (1s), each turn its TurnTime (0.8s) and
	the stop its SettleTime (0.5s), and a charge loops; the log lands on the
	lane at the throw's Windup (1.6s), lifted overhead by LiftTime (0.6s) and
	bowled over ThrowTime (0.3s).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local RIG = ReplicatedStorage.Shared.Assets.Enemies.Thornstalker
-- Where the sequences go: ROOT, then each folder in PATH.
local ROOT: Instance = ServerStorage
local PATH = { "KeyframeSequences", "Thornstalker" }

------------------------------------------------------------------------
-- Poses
------------------------------------------------------------------------

-- Reared up with the claws high and the right foot lifted: before a stomp.
local REAR_RIGHT = {
	Chest = { X = 12 },
	Head = { X = 10 },
	UpperArm_R = { X = 140, Z = -15 },
	UpperArm_L = { X = 140, Z = 15 },
	Hand_R = { X = 25 },
	Hand_L = { X = 25 },
	Leg_R = { X = 55 },
	Foot_R = { X = -35 },
	Leg_L = { X = -5 },
}

-- The right foot slammed down, crouched over it, claws driven low.
local STOMP_RIGHT = {
	Hips = { Pos = Vector3.new(0, -1.5, 0) },
	Chest = { X = -16 },
	Head = { X = 8 },
	UpperArm_R = { X = 30, Z = -25 },
	UpperArm_L = { X = 30, Z = 25 },
	Hand_R = { X = 20 },
	Hand_L = { X = 20 },
	Leg_R = { X = 22 },
	Foot_R = { X = -22 },
	Leg_L = { X = -14 },
	Foot_L = { X = 14 },
}

-- The left foot lifted for the second stomp.
local REAR_LEFT = with(STOMP_RIGHT, {
	Hips = { Pos = Vector3.new(0, -0.6, 0) },
	Chest = { X = 4 },
	UpperArm_R = { X = 90, Z = -20 },
	UpperArm_L = { X = 90, Z = 20 },
	Leg_L = { X = 50 },
	Foot_L = { X = -35 },
	Leg_R = { X = 8 },
	Foot_R = { X = -8 },
})

local STOMP_LEFT = with(STOMP_RIGHT, {
	Leg_R = { X = -14 },
	Foot_R = { X = 14 },
	Leg_L = { X = 22 },
	Foot_L = { X = -22 },
})

-- Head down, antlers forward, crouched to charge.
local CROUCH = {
	Hips = { Pos = Vector3.new(0, -1.4, 0) },
	Chest = { X = -28 },
	Head = { X = -22 },
	UpperArm_R = { X = -15, Z = -20 },
	UpperArm_L = { X = -15, Z = 20 },
	Hand_R = { X = 35 },
	Hand_L = { X = 35 },
	Leg_R = { X = 30 },
	Leg_L = { X = 12 },
	Foot_R = { X = -20 },
	Foot_L = { X = -12 },
}

-- Running, head down: one stride each way.
local RUN_A = {
	Hips = { Pos = Vector3.new(0, -0.9, 0) },
	Chest = { X = -30, Y = 5 },
	Head = { X = -20 },
	UpperArm_R = { X = -40, Z = -15 },
	UpperArm_L = { X = 45, Z = 15 },
	Hand_R = { X = 40 },
	Hand_L = { X = 40 },
	Leg_R = { X = 50 },
	Leg_L = { X = -40 },
	Foot_R = { X = -10 },
	Foot_L = { X = 30 },
}
local RUN_B = {
	Hips = { Pos = Vector3.new(0, -0.9, 0) },
	Chest = { X = -30, Y = -5 },
	Head = { X = -20 },
	UpperArm_R = { X = 45, Z = -15 },
	UpperArm_L = { X = -40, Z = 15 },
	Hand_R = { X = 40 },
	Hand_L = { X = 40 },
	Leg_R = { X = -40 },
	Leg_L = { X = 50 },
	Foot_R = { X = 30 },
	Foot_L = { X = -10 },
}
local RUN_MID = { Hips = { Pos = Vector3.new(0, -0.3, 0) }, Chest = { X = -30 }, Head = { X = -20 }, Hand_R = { X = 40 }, Hand_L = { X = 40 } }

-- Braced and leaning back, digging its feet in: a skid.
local SKID = {
	Hips = { Pos = Vector3.new(0, -1.6, 0) },
	Chest = { X = 14 },
	Head = { X = 6 },
	UpperArm_R = { X = 40, Z = -45 },
	UpperArm_L = { X = 40, Z = 45 },
	Hand_R = { X = 20 },
	Hand_L = { X = 20 },
	Leg_R = { X = 35 },
	Leg_L = { X = -15 },
	Foot_R = { X = -35 },
	Foot_L = { X = 15 },
}

-- Bent down, claws on the log at its feet.
local GRAB = {
	Hips = { Pos = Vector3.new(0, -2.2, 0) },
	Chest = { X = -38 },
	Head = { X = 10 },
	UpperArm_R = { X = 70, Z = -10 },
	UpperArm_L = { X = 70, Z = 10 },
	Hand_R = { X = 15 },
	Hand_L = { X = 15 },
	Leg_R = { X = 30 },
	Leg_L = { X = 30 },
	Foot_R = { X = -30 },
	Foot_L = { X = -30 },
}

-- The log held overhead, leaning back under it.
local OVERHEAD = {
	Chest = { X = 10 },
	Head = { X = 12 },
	UpperArm_R = { X = 170, Z = -12 },
	UpperArm_L = { X = 170, Z = 12 },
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

local ANIMATIONS = {
	-- Heavy breathing, antlers swaying, claws flexing.
	Idle = {
		Loop = true,
		Keyframes = {
			{ Time = 0, Pose = { Chest = { X = 2 }, UpperArm_R = { X = 4, Z = -4 }, UpperArm_L = { X = 4, Z = 4 } } },
			{
				Time = 1.4,
				Pose = {
					Hips = { Pos = Vector3.new(0, -0.3, 0) },
					Chest = { X = -3 },
					Head = { X = -5, Z = 3 },
					UpperArm_R = { X = 8, Z = -7 },
					UpperArm_L = { X = 8, Z = 7 },
					Hand_R = { X = 12 },
					Hand_L = { X = 12 },
				},
			},
			{ Time = 2.8, Pose = { Chest = { X = 2 }, UpperArm_R = { X = 4, Z = -4 }, UpperArm_L = { X = 4, Z = 4 } } },
		},
	},

	-- A heavy, hunched stride, claws swinging opposite the legs. In place.
	Walk = {
		Loop = true,
		Keyframes = {
			{
				Time = 0,
				Pose = {
					Chest = { X = -8, Y = 6 },
					Leg_R = { X = 28 },
					Leg_L = { X = -26 },
					Foot_R = { X = -10 },
					Foot_L = { X = 16 },
					UpperArm_R = { X = -22, Z = -6 },
					UpperArm_L = { X = 26, Z = 6 },
					Hand_R = { X = 15 },
					Hand_L = { X = 25 },
				},
				Easing = LINEAR,
			},
			{ Time = 0.225, Pose = { Hips = { Pos = Vector3.new(0, -0.5, 0) }, Chest = { X = -8 }, Hand_R = { X = 20 }, Hand_L = { X = 20 } }, Easing = LINEAR },
			{
				Time = 0.45,
				Pose = {
					Chest = { X = -8, Y = -6 },
					Leg_R = { X = -26 },
					Leg_L = { X = 28 },
					Foot_R = { X = 16 },
					Foot_L = { X = -10 },
					UpperArm_R = { X = 26, Z = -6 },
					UpperArm_L = { X = -22, Z = 6 },
					Hand_R = { X = 25 },
					Hand_L = { X = 15 },
				},
				Easing = LINEAR,
			},
			{ Time = 0.675, Pose = { Hips = { Pos = Vector3.new(0, -0.5, 0) }, Chest = { X = -8 }, Hand_R = { X = 20 }, Hand_L = { X = 20 } }, Easing = LINEAR },
			{
				Time = 0.9,
				Pose = {
					Chest = { X = -8, Y = 6 },
					Leg_R = { X = 28 },
					Leg_L = { X = -26 },
					Foot_R = { X = -10 },
					Foot_L = { X = 16 },
					UpperArm_R = { X = -22, Z = -6 },
					UpperArm_L = { X = 26, Z = 6 },
					Hand_R = { X = 15 },
					Hand_L = { X = 25 },
				},
				Easing = LINEAR,
			},
		},
	},

	-- Bramble Spokes: rears up by 0.55s, stomps the right foot at 1.2s (the
	-- first wave), lifts the left and stomps it at 2.2s (the second), holds,
	-- then straightens up.
	Stomp = {
		Loop = false,
		Keyframes = {
			{ Time = 0, Pose = {}, Easing = CUBIC, Direction = OUT },
			{ Time = 0.55, Pose = REAR_RIGHT, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 1.05, Pose = with(REAR_RIGHT, { Leg_R = { X = 62 }, Chest = { X = 14 } }), Easing = CUBIC, Direction = IN },
			{ Time = 1.2, Pose = STOMP_RIGHT, Easing = CUBIC, Direction = OUT },
			{ Time = 1.45, Pose = STOMP_RIGHT, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 1.95, Pose = REAR_LEFT, Easing = CUBIC, Direction = IN },
			{ Time = 2.2, Pose = STOMP_LEFT, Easing = CUBIC, Direction = OUT },
			{ Time = 2.5, Pose = STOMP_LEFT, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 3.0, Pose = {} },
		},
	},

	-- Antler Rampage, 1: lowers its head and crouches, scraping the right
	-- foot back twice like a bull; crouched to charge at 1s.
	RampageWindup = {
		Loop = false,
		Keyframes = {
			{ Time = 0, Pose = {}, Easing = CUBIC, Direction = OUT },
			{ Time = 0.3, Pose = with(CROUCH, { Leg_R = { X = -25 }, Foot_R = { X = 10 } }), Easing = CUBIC, Direction = IN_OUT },
			{ Time = 0.5, Pose = with(CROUCH, { Leg_R = { X = 20 } }), Easing = CUBIC, Direction = IN_OUT },
			{ Time = 0.7, Pose = with(CROUCH, { Leg_R = { X = -25 }, Foot_R = { X = 10 } }), Easing = CUBIC, Direction = IN_OUT },
			{ Time = 1.0, Pose = CROUCH },
		},
	},

	-- Antler Rampage, 2: the charge, looped through each dash.
	RampageCharge = {
		Loop = true,
		Keyframes = {
			{ Time = 0, Pose = RUN_A, Easing = LINEAR },
			{ Time = 0.1, Pose = RUN_MID, Easing = LINEAR },
			{ Time = 0.2, Pose = RUN_B, Easing = LINEAR },
			{ Time = 0.3, Pose = RUN_MID, Easing = LINEAR },
			{ Time = 0.4, Pose = RUN_A, Easing = LINEAR },
		},
	},

	-- Antler Rampage, 3: between dashes it skids, braced, then lowers its
	-- head again, crouched for the next charge by 0.8s.
	RampageTurn = {
		Loop = false,
		Keyframes = {
			{ Time = 0, Pose = RUN_MID, Easing = CUBIC, Direction = OUT },
			{ Time = 0.15, Pose = SKID, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 0.4, Pose = with(SKID, { Chest = { X = 6 } }), Easing = CUBIC, Direction = IN_OUT },
			{ Time = 0.8, Pose = CROUCH },
		},
	},

	-- Antler Rampage, 4: the last skid, then straightening up by 0.5s.
	RampageStop = {
		Loop = false,
		Keyframes = {
			{ Time = 0, Pose = RUN_MID, Easing = CUBIC, Direction = OUT },
			{ Time = 0.15, Pose = SKID, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 0.5, Pose = {} },
		},
	},

	-- Rolling Log: bends to the log by 0.2s, heaves it overhead by 0.6s,
	-- strains under it, swings it down over 1.3 to 1.6s, then straightens up.
	LogThrow = {
		Loop = false,
		Keyframes = {
			{ Time = 0, Pose = {}, Easing = CUBIC, Direction = OUT },
			{ Time = 0.2, Pose = GRAB, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 0.6, Pose = OVERHEAD, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 0.95, Pose = with(OVERHEAD, { Chest = { X = 14 }, Hips = { Pos = Vector3.new(0, -0.4, 0) } }), Easing = CUBIC, Direction = IN_OUT },
			{ Time = 1.3, Pose = with(OVERHEAD, { Chest = { X = 16 }, UpperArm_R = { X = 175, Z = -12 }, UpperArm_L = { X = 175, Z = 12 } }), Easing = CUBIC, Direction = IN },
			{ Time = 1.6, Pose = BOWLED, Easing = CUBIC, Direction = OUT },
			{ Time = 1.8, Pose = BOWLED, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 2.2, Pose = {} },
		},
	},
}

return buildPoseAnimations({ Rig = RIG, Root = ROOT, Path = PATH, Animations = ANIMATIONS, Label = "Thornstalker" })
