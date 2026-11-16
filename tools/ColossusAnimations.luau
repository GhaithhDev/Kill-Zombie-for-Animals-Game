--[[
	ColossusAnimations

	The Molten Colossus's animations as pose data (Idle, Walk, QuakeSlam,
	LanesSlam, CoreBlast, FissureStrike, VolcanoSummon), built into
	ROOT.KeyframeSequences.MoltenColossus. Not synced by Rojo: run it in Edit
	mode with tools/PoseAnimations.luau pasted in front of it (one chunk; its
	header explains how poses are written), then save the place.

	While AnimationsConfig points at "kfs:MoltenColossus/<Name>", ROOT must be
	Shared.Assets, where EnemyAnimations looks (Studio playtests only). Once
	they're published (Open Cloud, see the global CLAUDE.md) and
	AnimationsConfig holds their ids, set ROOT back to ServerStorage to keep
	the sources; a rebuilt one must be uploaded again and its id updated.

	Joints (the rig's Motor6Ds, the same names as the Thornstalker's and the
	Undead Yeti's): Hips (the whole body), Chest, Head, UpperArm_R/L
	(shoulders), Hand_R/L (elbows: the forearm and fist), Leg_R/L, Foot_R/L,
	and Core (the glowing chest core, never keyed: Blast swells it in code).

	The timings match the attacks' config (EnemiesConfig.MoltenColossus):
	the quake's fists land at its Windup (1.2s), held HoldTime (0.35s) and
	settled over SettleTime (0.5s); the lanes' punch lands at its Windup
	(1.2s); the core blast fires at its Windup (1.3s); the fissure's fist
	strikes at its Windup (1s); the volcano slam lands at its Windup (0.9s)
	and it holds a roar while the volcano rises (RiseTime 2s), straightening
	up by the attack's end (Windup + Recovery, 3.7s).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local RIG = ReplicatedStorage.Shared.Assets.Enemies.MoltenColossus
-- Where the sequences go: ROOT, then each folder in PATH.
local ROOT: Instance = ServerStorage
local PATH = { "KeyframeSequences", "MoltenColossus" }

------------------------------------------------------------------------
-- Poses
------------------------------------------------------------------------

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

-- Both fists driven into the ground in front, bent right over them.
local FISTS_DOWN = {
	Hips = { Pos = Vector3.new(0, -2.4, 0) },
	Chest = { X = -40 },
	Head = { X = 22 },
	UpperArm_R = { X = 80, Z = -10 },
	UpperArm_L = { X = 80, Z = 10 },
	Hand_R = { X = 10 },
	Hand_L = { X = 10 },
	Leg_R = { X = 38 },
	Leg_L = { X = 10 },
	Foot_R = { X = -38 },
	Foot_L = { X = -10 },
}

-- The right fist drawn back and up, the left braced forward: before a punch.
local PUNCH_BACK = {
	Chest = { X = 8, Y = 25 },
	Head = { X = 6, Y = -15 },
	UpperArm_R = { X = 150, Z = -30 },
	Hand_R = { X = 50 },
	UpperArm_L = { X = 40, Z = 20 },
	Hand_L = { X = 30 },
	Leg_R = { X = -10 },
	Leg_L = { X = 20 },
	Foot_L = { X = -15 },
}

-- The right fist driven into the ground in front, crouched over it.
local PUNCH_DOWN = {
	Hips = { Pos = Vector3.new(0, -2, 0) },
	Chest = { X = -35, Y = -15 },
	Head = { X = 20 },
	UpperArm_R = { X = 75, Z = -5 },
	Hand_R = { X = 5 },
	UpperArm_L = { X = 20, Z = 35 },
	Hand_L = { X = 25 },
	Leg_R = { X = 35 },
	Leg_L = { X = -10 },
	Foot_R = { X = -35 },
	Foot_L = { X = 10 },
}

-- Braced to fire: feet wide and planted, arms flung back, chest thrust
-- out so the core leads.
local BRACE = {
	Hips = { Pos = Vector3.new(0, -1.2, 0) },
	Chest = { X = 14 },
	Head = { X = 8 },
	UpperArm_R = { X = -35, Z = -30 },
	UpperArm_L = { X = -35, Z = 30 },
	Hand_R = { X = 20 },
	Hand_L = { X = 20 },
	Leg_R = { X = 22, Z = 8 },
	Leg_L = { X = -18, Z = -8 },
	Foot_R = { X = -20 },
	Foot_L = { X = 18 },
}

-- Firing: thrust forward, arms swept further back by the recoil of it.
local FIRE = with(BRACE, {
	Chest = { X = -18 },
	Head = { X = -6 },
	UpperArm_R = { X = -55, Z = -40 },
	UpperArm_L = { X = -55, Z = 40 },
	Hips = { Pos = Vector3.new(0, -1.6, 0) },
})

-- Standing tall with its arms flung wide and head back: a roar.
local ROAR = {
	Chest = { X = 14 },
	Head = { X = 22 },
	UpperArm_R = { X = 110, Z = -70 },
	UpperArm_L = { X = 110, Z = 70 },
	Hand_R = { X = 30 },
	Hand_L = { X = 30 },
	Leg_R = { X = -6, Z = 6 },
	Leg_L = { X = 6, Z = -6 },
}

local ANIMATIONS = {
	-- Heavy breathing, shoulders heaving, fists flexing.
	Idle = {
		Loop = true,
		Keyframes = {
			{ Time = 0, Pose = { Chest = { X = 2 }, UpperArm_R = { X = 4, Z = -6 }, UpperArm_L = { X = 4, Z = 6 } } },
			{
				Time = 1.6,
				Pose = {
					Hips = { Pos = Vector3.new(0, -0.4, 0) },
					Chest = { X = -4 },
					Head = { X = -6, Z = 3 },
					UpperArm_R = { X = 9, Z = -9 },
					UpperArm_L = { X = 9, Z = 9 },
					Hand_R = { X = 15 },
					Hand_L = { X = 15 },
				},
			},
			{ Time = 3.2, Pose = { Chest = { X = 2 }, UpperArm_R = { X = 4, Z = -6 }, UpperArm_L = { X = 4, Z = 6 } } },
		},
	},

	-- A heavy, stomping stride, arms swinging opposite the legs. In place.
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
					UpperArm_R = { X = -22, Z = -10 },
					UpperArm_L = { X = 26, Z = 10 },
					Hand_R = { X = 15 },
					Hand_L = { X = 25 },
				},
				Easing = LINEAR,
			},
			{ Time = 0.225, Pose = { Hips = { Pos = Vector3.new(0, -0.6, 0) }, Chest = { X = -8 }, UpperArm_R = { X = 0, Z = -10 }, UpperArm_L = { X = 0, Z = 10 }, Hand_R = { X = 20 }, Hand_L = { X = 20 } }, Easing = LINEAR },
			{
				Time = 0.45,
				Pose = {
					Chest = { X = -8, Y = -6 },
					Leg_R = { X = -26 },
					Leg_L = { X = 28 },
					Foot_R = { X = 16 },
					Foot_L = { X = -10 },
					UpperArm_R = { X = 26, Z = -10 },
					UpperArm_L = { X = -22, Z = 10 },
					Hand_R = { X = 25 },
					Hand_L = { X = 15 },
				},
				Easing = LINEAR,
			},
			{ Time = 0.675, Pose = { Hips = { Pos = Vector3.new(0, -0.6, 0) }, Chest = { X = -8 }, UpperArm_R = { X = 0, Z = -10 }, UpperArm_L = { X = 0, Z = 10 }, Hand_R = { X = 20 }, Hand_L = { X = 20 } }, Easing = LINEAR },
			{
				Time = 0.9,
				Pose = {
					Chest = { X = -8, Y = 6 },
					Leg_R = { X = 28 },
					Leg_L = { X = -26 },
					Foot_R = { X = -10 },
					Foot_L = { X = 16 },
					UpperArm_R = { X = -22, Z = -10 },
					UpperArm_L = { X = 26, Z = 10 },
					Hand_R = { X = 15 },
					Hand_L = { X = 25 },
				},
				Easing = LINEAR,
			},
		},
	},

	-- Magma Quake: fists up behind its head by 0.5s, wound further back,
	-- slammed down at 1.2s (the ring goes out), held to 1.55s, then back up by
	-- 2.05s.
	QuakeSlam = {
		Loop = false,
		Keyframes = {
			{ Time = 0, Pose = {}, Easing = CUBIC, Direction = OUT },
			{ Time = 0.5, Pose = FISTS_UP, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 1.05, Pose = with(FISTS_UP, { Chest = { X = 20 }, Hips = { Pos = Vector3.new(0, 0.3, 0) } }), Easing = CUBIC, Direction = IN },
			{ Time = 1.2, Pose = FISTS_DOWN, Easing = CUBIC, Direction = OUT },
			{ Time = 1.55, Pose = FISTS_DOWN, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 2.05, Pose = {} },
		},
	},

	-- Explosive Lanes: the right fist drawn back by 0.6s, punched into the
	-- ground at 1.2s (the explosions set off), held to 1.6s, back by 2.1s.
	LanesSlam = {
		Loop = false,
		Keyframes = {
			{ Time = 0, Pose = {}, Easing = CUBIC, Direction = OUT },
			{ Time = 0.6, Pose = PUNCH_BACK, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 1.05, Pose = with(PUNCH_BACK, { UpperArm_R = { X = 165, Z = -30 }, Chest = { X = 12, Y = 30 } }), Easing = CUBIC, Direction = IN },
			{ Time = 1.2, Pose = PUNCH_DOWN, Easing = CUBIC, Direction = OUT },
			{ Time = 1.6, Pose = PUNCH_DOWN, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 2.1, Pose = {} },
		},
	},

	-- Core Blast: braces by 0.5s, strains as the core charges, fires at 1.3s
	-- (thrust forward), holds the recoil to 1.7s, back by 2.2s.
	CoreBlast = {
		Loop = false,
		Keyframes = {
			{ Time = 0, Pose = {}, Easing = CUBIC, Direction = OUT },
			{ Time = 0.5, Pose = BRACE, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 1.15, Pose = with(BRACE, { Chest = { X = 22 }, Head = { X = 14 } }), Easing = CUBIC, Direction = IN },
			{ Time = 1.3, Pose = FIRE, Easing = CUBIC, Direction = OUT },
			{ Time = 1.7, Pose = FIRE, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 2.2, Pose = {} },
		},
	},

	-- Magma Fissure: the right fist raised high by 0.5s, driven into the
	-- ground at 1s (the cracks race out), held to 1.4s, back by 1.9s.
	FissureStrike = {
		Loop = false,
		Keyframes = {
			{ Time = 0, Pose = {}, Easing = CUBIC, Direction = OUT },
			{ Time = 0.5, Pose = with(PUNCH_BACK, { UpperArm_R = { X = 170, Z = -15 }, Chest = { X = 12, Y = 10 } }), Easing = CUBIC, Direction = IN_OUT },
			{ Time = 0.85, Pose = with(PUNCH_BACK, { UpperArm_R = { X = 178, Z = -15 }, Chest = { X = 16, Y = 12 }, Hips = { Pos = Vector3.new(0, 0.3, 0) } }), Easing = CUBIC, Direction = IN },
			{ Time = 1, Pose = PUNCH_DOWN, Easing = CUBIC, Direction = OUT },
			{ Time = 1.4, Pose = PUNCH_DOWN, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 1.9, Pose = {} },
		},
	},

	-- Volcano (phase 2): fists up by 0.45s, slammed down at 0.9s, held
	-- crouched as the ground splits to 1.5s, then rising into a roar with its
	-- arms flung wide by 2.3s as the volcano comes up, held to 3.2s, standing
	-- again by 3.7s.
	VolcanoSummon = {
		Loop = false,
		Keyframes = {
			{ Time = 0, Pose = {}, Easing = CUBIC, Direction = OUT },
			{ Time = 0.45, Pose = FISTS_UP, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 0.75, Pose = with(FISTS_UP, { Chest = { X = 22 }, Hips = { Pos = Vector3.new(0, 0.4, 0) } }), Easing = CUBIC, Direction = IN },
			{ Time = 0.9, Pose = FISTS_DOWN, Easing = CUBIC, Direction = OUT },
			{ Time = 1.5, Pose = FISTS_DOWN, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 2.3, Pose = ROAR, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 3.2, Pose = with(ROAR, { Head = { X = 26 }, Chest = { X = 16 } }), Easing = CUBIC, Direction = IN_OUT },
			{ Time = 3.7, Pose = {} },
		},
	},
}

return buildPoseAnimations({ Rig = RIG, Root = ROOT, Path = PATH, Animations = ANIMATIONS, Label = "MoltenColossus" })
