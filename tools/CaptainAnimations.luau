--[[
	CaptainAnimations

	The Sunken Captain's animations as pose data (Idle, Walk, AnchorThrow,
	AnchorReel, ShipsSummon, WaveSummon, WhirlpoolSlam, Enrage), built into
	ROOT.KeyframeSequences.SunkenCaptain. Not synced by Rojo: run it in Edit
	mode with tools/PoseAnimations.luau pasted in front of it (one chunk; its
	header explains how poses are written), then save the place.

	While AnimationsConfig points at "kfs:SunkenCaptain/<Name>", ROOT must be
	Shared.Assets, where EnemyAnimations looks (Studio playtests only). Once
	they're published (Open Cloud, see the global CLAUDE.md) and
	AnimationsConfig holds their ids, ROOT stays ServerStorage to keep the
	sources; a rebuilt one must be uploaded again and its id updated.

	Joints (the rig's Motor6Ds, the same names as the Molten Colossus's):
	Hips (the whole body), Chest, Head, UpperArm_R/L (shoulders), Hand_R/L
	(elbows: the forearm and hand), Leg_R/L, Foot_R/L.

	The timings match the attacks' config (EnemiesConfig.SunkenCaptain): the
	anchor leaves the hand at its Windup (0.9s); the ships' hand comes down
	as the first ship sets off (Windup 1.5s); the wave is pushed out at its
	Windup (1.8s); the whirlpool is stirred from PullFrom (0.2s) and slammed
	at its Windup (2s), held HoldTime (0.35s); the rage roars at its Windup
	(1.4s) and settles by the attack's end (Windup + Recovery, 3s).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local RIG = ReplicatedStorage.Shared.Assets.Enemies.SunkenCaptain
-- Where the sequences go: ROOT, then each folder in PATH.
local ROOT: Instance = ServerStorage
local PATH = { "KeyframeSequences", "SunkenCaptain" }

------------------------------------------------------------------------
-- Poses
------------------------------------------------------------------------

-- The right arm swung far back with the anchor, body turned away to throw.
local ANCHOR_BACK = {
	Chest = { X = 8, Y = 30 },
	Head = { Y = -20 },
	UpperArm_R = { X = -55, Z = -35 },
	Hand_R = { X = 30 },
	UpperArm_L = { X = 45, Z = 15 },
	Hand_L = { X = 25 },
	Leg_R = { X = -14 },
	Leg_L = { X = 18 },
	Foot_L = { X = -12 },
}

-- The throw followed through: the right arm flung out ahead, turned into it.
local ANCHOR_OUT = {
	Hips = { Pos = Vector3.new(0, -0.6, 0) },
	Chest = { X = -14, Y = -22 },
	Head = { X = -6, Y = 10 },
	UpperArm_R = { X = 100, Z = -8 },
	Hand_R = { X = 5 },
	UpperArm_L = { X = -20, Z = 25 },
	Hand_L = { X = 20 },
	Leg_R = { X = 24 },
	Leg_L = { X = -14 },
	Foot_R = { X = -20 },
	Foot_L = { X = 12 },
}

-- Leaning back hauling the chain in with both hands.
local HAUL = {
	Hips = { Pos = Vector3.new(0, -0.8, 0) },
	Chest = { X = 22, Y = 10 },
	Head = { X = 6 },
	UpperArm_R = { X = 25, Z = -12 },
	Hand_R = { X = 70 },
	UpperArm_L = { X = 35, Z = 18 },
	Hand_L = { X = 70 },
	Leg_R = { X = -22 },
	Leg_L = { X = 26 },
	Foot_R = { X = 18 },
	Foot_L = { X = -22 },
}

-- The right arm raised straight up, calling the ships in.
local HAND_UP = {
	Chest = { X = 10, Y = 8 },
	Head = { X = 14 },
	UpperArm_R = { X = 172, Z = -8 },
	Hand_R = { X = 5 },
	UpperArm_L = { X = 10, Z = 12 },
	Hand_L = { X = 30 },
}

-- The right arm swept down to point ahead: "fire!".
local HAND_POINT = {
	Hips = { Pos = Vector3.new(0, -0.5, 0) },
	Chest = { X = -12, Y = -8 },
	Head = { X = -4 },
	UpperArm_R = { X = 95, Z = -6 },
	Hand_R = { X = 0 },
	UpperArm_L = { X = -10, Z = 15 },
	Hand_L = { X = 30 },
	Leg_R = { X = 18 },
	Foot_R = { X = -16 },
}

-- Both arms raised high and wide, palms up, lifting the sea.
local ARMS_LIFT = {
	Chest = { X = 16 },
	Head = { X = 20 },
	UpperArm_R = { X = 150, Z = -40 },
	UpperArm_L = { X = 150, Z = 40 },
	Hand_R = { X = 25 },
	Hand_L = { X = 25 },
	Leg_R = { X = -6, Z = 4 },
	Leg_L = { X = 6, Z = -4 },
}

-- Both arms thrust forward, lunging after them: the wave sent off.
local ARMS_PUSH = {
	Hips = { Pos = Vector3.new(0, -1.2, 0) },
	Chest = { X = -24 },
	Head = { X = 10 },
	UpperArm_R = { X = 92, Z = -14 },
	UpperArm_L = { X = 92, Z = 14 },
	Hand_R = { X = 0 },
	Hand_L = { X = 0 },
	Leg_R = { X = 34 },
	Leg_L = { X = -18 },
	Foot_R = { X = -30 },
	Foot_L = { X = 18 },
}

-- Arms out low to one side, stirring the water round (turned to `y`).
local function stir(y: number)
	return {
		Hips = { Pos = Vector3.new(0, -0.8, 0) },
		Chest = { X = -10, Y = y },
		Head = { Y = -y * 0.4 },
		UpperArm_R = { X = 60, Z = -45 },
		UpperArm_L = { X = 60, Z = 45 },
		Hand_R = { X = 30 },
		Hand_L = { X = 30 },
		Leg_R = { X = 10 },
		Leg_L = { X = -6 },
	}
end

-- Both fists raised high behind its head, reared back.
local FISTS_UP = {
	Chest = { X = 16 },
	Head = { X = 12 },
	UpperArm_R = { X = 175, Z = -12 },
	UpperArm_L = { X = 175, Z = 12 },
	Hand_R = { X = 40 },
	Hand_L = { X = 40 },
	Leg_R = { X = -6 },
	Leg_L = { X = 10 },
	Foot_L = { X = -8 },
}

-- Both fists driven into the water in front, bent right over them.
local FISTS_DOWN = {
	Hips = { Pos = Vector3.new(0, -2.2, 0) },
	Chest = { X = -38 },
	Head = { X = 22 },
	UpperArm_R = { X = 80, Z = -10 },
	UpperArm_L = { X = 80, Z = 10 },
	Hand_R = { X = 10 },
	Hand_L = { X = 10 },
	Leg_R = { X = 36 },
	Leg_L = { X = 10 },
	Foot_R = { X = -36 },
	Foot_L = { X = -10 },
}

-- Head thrown back, staring up at the sky, fists clenched at its sides.
local LOOK_UP = {
	Hips = { Pos = Vector3.new(0, 0.2, 0) },
	Chest = { X = 18 },
	Head = { X = 38 },
	UpperArm_R = { X = -12, Z = -20 },
	UpperArm_L = { X = -12, Z = 20 },
	Hand_R = { X = 40 },
	Hand_L = { X = 40 },
}

-- The rage: lurched forward, arms flung wide and down, roaring.
local RAGE = {
	Hips = { Pos = Vector3.new(0, -1.4, 0) },
	Chest = { X = -20 },
	Head = { X = 16 },
	UpperArm_R = { X = 40, Z = -70 },
	UpperArm_L = { X = 40, Z = 70 },
	Hand_R = { X = 20 },
	Hand_L = { X = 20 },
	Leg_R = { X = 24, Z = 8 },
	Leg_L = { X = -18, Z = -8 },
	Foot_R = { X = -20 },
	Foot_L = { X = 16 },
}

local STEP = {
	Chest = { X = -6, Y = 6 },
	Leg_R = { X = 26 },
	Leg_L = { X = -24 },
	Foot_R = { X = -10 },
	Foot_L = { X = 14 },
	UpperArm_R = { X = -20, Z = -8 },
	UpperArm_L = { X = 24, Z = 8 },
	Hand_R = { X = 12 },
	Hand_L = { X = 22 },
}
local STEP_OTHER = {
	Chest = { X = -6, Y = -6 },
	Leg_R = { X = -24 },
	Leg_L = { X = 26 },
	Foot_R = { X = 14 },
	Foot_L = { X = -10 },
	UpperArm_R = { X = 24, Z = -8 },
	UpperArm_L = { X = -20, Z = 8 },
	Hand_R = { X = 22 },
	Hand_L = { X = 12 },
}
local PASSING = { Hips = { Pos = Vector3.new(0, -0.5, 0) }, Chest = { X = -6 }, UpperArm_R = { X = 2, Z = -8 }, UpperArm_L = { X = 2, Z = 8 }, Hand_R = { X = 18 }, Hand_L = { X = 18 } }

local ANIMATIONS = {
	-- Swaying as if on a deck, rolling from side to side.
	Idle = {
		Loop = true,
		Keyframes = {
			{ Time = 0, Pose = { Chest = { Z = 4 }, Head = { Z = -3 }, UpperArm_R = { X = 4, Z = -8 }, UpperArm_L = { X = 4, Z = 8 } } },
			{
				Time = 1.5,
				Pose = {
					Hips = { Pos = Vector3.new(0, -0.3, 0) },
					Chest = { X = -3, Z = -4 },
					Head = { X = -4, Z = 3 },
					UpperArm_R = { X = 8, Z = -10 },
					UpperArm_L = { X = 8, Z = 10 },
					Hand_R = { X = 12 },
					Hand_L = { X = 12 },
				},
			},
			{ Time = 3, Pose = { Chest = { Z = 4 }, Head = { Z = -3 }, UpperArm_R = { X = 4, Z = -8 }, UpperArm_L = { X = 4, Z = 8 } } },
		},
	},

	-- A rolling sailor's stride, arms swinging opposite the legs. In place.
	Walk = {
		Loop = true,
		Keyframes = {
			{ Time = 0, Pose = STEP, Easing = LINEAR },
			{ Time = 0.225, Pose = PASSING, Easing = LINEAR },
			{ Time = 0.45, Pose = STEP_OTHER, Easing = LINEAR },
			{ Time = 0.675, Pose = PASSING, Easing = LINEAR },
			{ Time = 0.9, Pose = STEP, Easing = LINEAR },
		},
	},

	-- Anchor Hook: swung back by 0.6s, wound a little further, flung out at
	-- 0.9s (the chain leaves), held while it flies to 1.4s, back by 2s.
	AnchorThrow = {
		Loop = false,
		Keyframes = {
			{ Time = 0, Pose = {}, Easing = CUBIC, Direction = OUT },
			{ Time = 0.6, Pose = ANCHOR_BACK, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 0.78, Pose = with(ANCHOR_BACK, { Chest = { X = 10, Y = 38 }, UpperArm_R = { X = -65, Z = -40 } }), Easing = CUBIC, Direction = IN },
			{ Time = 0.9, Pose = ANCHOR_OUT, Easing = CUBIC, Direction = OUT },
			{ Time = 1.4, Pose = ANCHOR_OUT, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 2, Pose = {} },
		},
	},

	-- On a catch: hauls the chain in over 0.25s, holds it to 0.9s, back by
	-- 1.4s.
	AnchorReel = {
		Loop = false,
		Keyframes = {
			{ Time = 0, Pose = ANCHOR_OUT, Easing = CUBIC, Direction = OUT },
			{ Time = 0.25, Pose = HAUL, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 0.9, Pose = with(HAUL, { Chest = { X = 26, Y = 6 } }), Easing = CUBIC, Direction = IN_OUT },
			{ Time = 1.4, Pose = {} },
		},
	},

	-- Pirate Ships: the hand raised by 0.4s and held, swept down to point at
	-- 1.5s as the first ship sets off, held to 2s, back by 2.6s.
	ShipsSummon = {
		Loop = false,
		Keyframes = {
			{ Time = 0, Pose = {}, Easing = CUBIC, Direction = OUT },
			{ Time = 0.4, Pose = HAND_UP, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 1.3, Pose = with(HAND_UP, { UpperArm_R = { X = 178, Z = -4 }, Chest = { X = 14, Y = 8 } }), Easing = CUBIC, Direction = IN },
			{ Time = 1.5, Pose = HAND_POINT, Easing = CUBIC, Direction = OUT },
			{ Time = 2, Pose = HAND_POINT, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 2.6, Pose = {} },
		},
	},

	-- Tidal Wave: arms lifted by 0.7s, raised higher as the sea rises,
	-- thrust forward at 1.8s as the wave sets off, held to 2.2s, back by 2.8s.
	WaveSummon = {
		Loop = false,
		Keyframes = {
			{ Time = 0, Pose = {}, Easing = CUBIC, Direction = OUT },
			{ Time = 0.7, Pose = ARMS_LIFT, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 1.6, Pose = with(ARMS_LIFT, { Chest = { X = 22 }, UpperArm_R = { X = 165, Z = -35 }, UpperArm_L = { X = 165, Z = 35 }, Hips = { Pos = Vector3.new(0, 0.4, 0) } }), Easing = CUBIC, Direction = IN },
			{ Time = 1.8, Pose = ARMS_PUSH, Easing = CUBIC, Direction = OUT },
			{ Time = 2.2, Pose = ARMS_PUSH, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 2.8, Pose = {} },
		},
	},

	-- Whirlpool: stirring the water round from 0.2s to 1.45s, fists up by
	-- 1.75s, slammed down at 2s (the ring goes out), held to 2.35s, back up
	-- by 2.85s.
	WhirlpoolSlam = {
		Loop = false,
		Keyframes = {
			{ Time = 0, Pose = {}, Easing = CUBIC, Direction = OUT },
			{ Time = 0.25, Pose = stir(30), Easing = CUBIC, Direction = IN_OUT },
			{ Time = 0.65, Pose = stir(-30), Easing = CUBIC, Direction = IN_OUT },
			{ Time = 1.05, Pose = stir(30), Easing = CUBIC, Direction = IN_OUT },
			{ Time = 1.45, Pose = stir(-30), Easing = CUBIC, Direction = IN_OUT },
			{ Time = 1.75, Pose = FISTS_UP, Easing = CUBIC, Direction = IN },
			{ Time = 2, Pose = FISTS_DOWN, Easing = CUBIC, Direction = OUT },
			{ Time = 2.35, Pose = FISTS_DOWN, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 2.85, Pose = {} },
		},
	},

	-- Enrage (phase 2): looking up at the sky by 0.8s, straining further,
	-- lurching forward to roar at 1.4s, shaking with it to 2.4s, standing
	-- again by 3s.
	Enrage = {
		Loop = false,
		Keyframes = {
			{ Time = 0, Pose = {}, Easing = CUBIC, Direction = OUT },
			{ Time = 0.8, Pose = LOOK_UP, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 1.25, Pose = with(LOOK_UP, { Head = { X = 44 }, Chest = { X = 22 } }), Easing = CUBIC, Direction = IN },
			{ Time = 1.4, Pose = RAGE, Easing = CUBIC, Direction = OUT },
			{ Time = 1.7, Pose = with(RAGE, { Chest = { X = -16, Y = 6 }, Head = { X = 20 } }), Easing = CUBIC, Direction = IN_OUT },
			{ Time = 2.0, Pose = with(RAGE, { Chest = { X = -22, Y = -6 }, Head = { X = 14 } }), Easing = CUBIC, Direction = IN_OUT },
			{ Time = 2.4, Pose = RAGE, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 3, Pose = {} },
		},
	},
}

return buildPoseAnimations({ Rig = RIG, Root = ROOT, Path = PATH, Animations = ANIMATIONS, Label = "SunkenCaptain" })
