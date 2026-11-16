--[[
	PharaohAnimations

	The Pharaoh Mummy's animations as pose data (Idle, Walk, LashThrow,
	LashReel, EruptionSlam, RainSummon), built into
	ServerStorage.KeyframeSequences.Pharaoh. Not synced by Rojo: run it in Edit mode with
	tools/PoseAnimations.luau pasted in front of it (one chunk; its header
	explains how poses are written), then save the place.

	They're published to the game's group and AnimationsConfig holds their
	"rbxassetid://..." ids, so a rebuilt one must be uploaded again (Open
	Cloud, see the global CLAUDE.md) and its id updated. To preview a change
	first, point its AnimationsConfig value at "kfs:Pharaoh/<Name>" and set
	ROOT to Shared.Assets, where EnemyAnimations looks.

	Joints (the rig's Motor6Ds): Hips (the whole body), Chest, Head,
	UpperArm_R/L (shoulders), Hand_R/L (elbows: the forearm and hand),
	Leg_R/L, Foot_R/L. The staff is welded to Hand_R, so it follows.

	The timings match the attacks' config (EnemiesConfig.PharaohMummy): the
	bandage leaves the hand at the lash's Windup (0.8s); the reel starts as
	it catches someone and lets go at WrapHold (0.9s); the fists land at the
	eruption's Windup (1.1s) and stay down through its two waves; the arms
	stay raised until the rain's last drop (2 + 2 x 0.8 = 3.6s).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local RIG = ReplicatedStorage.Shared.Assets.Enemies.PharaohMummy
-- Where the sequences go: ROOT, then each folder in PATH.
local ROOT: Instance = ServerStorage
local PATH = { "KeyframeSequences", "Pharaoh" }

------------------------------------------------------------------------
-- Poses
------------------------------------------------------------------------

-- Fists overhead, body reared back: the eruption's wind-up.
local FISTS_UP = {
	Chest = { X = 10 },
	Head = { X = 8 },
	UpperArm_R = { X = 160, Z = 8 },
	UpperArm_L = { X = 160, Z = -8 },
	Hand_R = { X = 15 },
	Hand_L = { X = 15 },
}

-- Fists driven into the ground, crouched low: the eruption's slam.
local FISTS_DOWN = {
	Hips = { Pos = Vector3.new(0, -2, 0) },
	Chest = { X = -22 },
	Head = { X = 10 },
	UpperArm_R = { X = 40 },
	UpperArm_L = { X = 40 },
	Hand_R = { X = 10 },
	Hand_L = { X = 10 },
	Leg_R = { X = 28 },
	Leg_L = { X = 28 },
	Foot_R = { X = -28 },
	Foot_L = { X = -28 },
}

-- Both arms raised wide, head tipped back: calling the sarcophagi down.
local SUMMON = {
	Chest = { X = 12 },
	Head = { X = 22 },
	UpperArm_R = { X = 145, Z = -25 },
	UpperArm_L = { X = 145, Z = 25 },
	Hand_R = { X = 10 },
	Hand_L = { X = 10 },
}

-- The bandage arm flung forward, body turned into the throw.
local THROWN = {
	Chest = { X = -8, Y = 14 },
	UpperArm_R = { X = 95 },
	Hand_R = { X = 0 },
	UpperArm_L = { X = -10 },
}

local ANIMATIONS = {
	-- Slow, heavy breathing; the free arm drifts, the head nods.
	Idle = {
		Loop = true,
		Keyframes = {
			{ Time = 0, Pose = { Chest = { X = 2 }, UpperArm_L = { X = 4, Z = -2 }, UpperArm_R = { X = 3 } } },
			{
				Time = 1.3,
				Pose = {
					Chest = { X = -2 },
					Head = { X = -4 },
					UpperArm_L = { X = 10, Z = -5 },
					UpperArm_R = { X = 6, Z = 2 },
					Hand_L = { X = 8 },
				},
			},
			{ Time = 2.6, Pose = { Chest = { X = 2 }, UpperArm_L = { X = 4, Z = -2 }, UpperArm_R = { X = 3 } } },
		},
	},

	-- The mummy shuffle: stiff legs, the free (left) arm reaching forward,
	-- the staff arm swinging a little, the body rocking side to side. In place.
	Walk = {
		Loop = true,
		Keyframes = {
			{
				Time = 0,
				Pose = {
					Leg_R = { X = 22 },
					Leg_L = { X = -22 },
					Foot_R = { X = -8 },
					Foot_L = { X = 12 },
					Chest = { X = -4, Y = 6, Z = 3 },
					UpperArm_L = { X = 75, Z = -6 },
					UpperArm_R = { X = -10 },
				},
				Easing = LINEAR,
			},
			{ Time = 0.225, Pose = { Hips = { Pos = Vector3.new(0, -0.4, 0) }, Chest = { X = -4 }, UpperArm_L = { X = 80 } }, Easing = LINEAR },
			{
				Time = 0.45,
				Pose = {
					Leg_R = { X = -22 },
					Leg_L = { X = 22 },
					Foot_R = { X = 12 },
					Foot_L = { X = -8 },
					Chest = { X = -4, Y = -6, Z = -3 },
					UpperArm_L = { X = 75, Z = -6 },
					UpperArm_R = { X = 10 },
				},
				Easing = LINEAR,
			},
			{ Time = 0.675, Pose = { Hips = { Pos = Vector3.new(0, -0.4, 0) }, Chest = { X = -4 }, UpperArm_L = { X = 80 } }, Easing = LINEAR },
			{
				Time = 0.9,
				Pose = {
					Leg_R = { X = 22 },
					Leg_L = { X = -22 },
					Foot_R = { X = -8 },
					Foot_L = { X = 12 },
					Chest = { X = -4, Y = 6, Z = 3 },
					UpperArm_L = { X = 75, Z = -6 },
					UpperArm_R = { X = -10 },
				},
				Easing = LINEAR,
			},
		},
	},

	-- Bandage Lash, 1: winds the arm back, twisting away, and flings it
	-- forward at 0.8s as the bandage leaves; holds it out, then lowers it
	-- once the bandage is back (no catch).
	LashThrow = {
		Loop = false,
		Keyframes = {
			{ Time = 0, Pose = {}, Easing = CUBIC, Direction = OUT },
			{
				Time = 0.65,
				Pose = { Chest = { X = 6, Y = -18 }, Head = { Y = 10 }, UpperArm_R = { X = -40, Z = -15 }, Hand_R = { X = 30 }, UpperArm_L = { X = 20 } },
				Easing = CUBIC,
				Direction = IN,
			},
			{ Time = 0.8, Pose = THROWN, Easing = CUBIC, Direction = OUT },
			{ Time = 1.25, Pose = with(THROWN, { UpperArm_R = { X = 88 } }), Easing = CUBIC, Direction = IN_OUT },
			{ Time = 1.7, Pose = {} },
		},
	},

	-- Bandage Lash, 2: someone's caught; yanks the arm back hard, leaning
	-- into it, holds while they're reeled in, lets go at 0.9s and lowers it.
	LashReel = {
		Loop = false,
		Keyframes = {
			{ Time = 0, Pose = THROWN, Easing = CUBIC, Direction = OUT },
			{
				Time = 0.22,
				Pose = { Chest = { X = 8, Y = -12 }, Head = { X = 4 }, UpperArm_R = { X = 25, Z = -10 }, Hand_R = { X = 75 }, Leg_L = { X = -10 }, Leg_R = { X = 12 } },
				Easing = CUBIC,
				Direction = IN_OUT,
			},
			{
				Time = 0.9,
				Pose = { Chest = { X = 6, Y = -10 }, UpperArm_R = { X = 20, Z = -10 }, Hand_R = { X = 70 }, Leg_L = { X = -8 }, Leg_R = { X = 10 } },
				Easing = CUBIC,
				Direction = IN_OUT,
			},
			{ Time = 1.35, Pose = {} },
		},
	},

	-- Sand Eruption: fists up and reared back by 0.5s, held, driven into the
	-- ground at 1.1s, kept down through both waves, then back up.
	EruptionSlam = {
		Loop = false,
		Keyframes = {
			{ Time = 0, Pose = {}, Easing = CUBIC, Direction = OUT },
			{ Time = 0.5, Pose = FISTS_UP, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 0.95, Pose = with(FISTS_UP, { UpperArm_R = { X = 168, Z = 8 }, UpperArm_L = { X = 168, Z = -8 }, Chest = { X = 12 } }), Easing = CUBIC, Direction = IN },
			{ Time = 1.1, Pose = FISTS_DOWN, Easing = CUBIC, Direction = OUT },
			{ Time = 1.4, Pose = with(FISTS_DOWN, { Hips = { Pos = Vector3.new(0, -1.7, 0) }, Chest = { X = -19 } }), Easing = LINEAR },
			{ Time = 2.0, Pose = with(FISTS_DOWN, { Hips = { Pos = Vector3.new(0, -2, 0) }, Chest = { X = -22 } }), Easing = LINEAR },
			{ Time = 2.3, Pose = FISTS_DOWN, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 2.8, Pose = {} },
		},
	},

	-- Sarcophagus Rain: arms raised wide by 0.5s, trembling as it calls, held
	-- until the last drop lands (3.6s), then lowered.
	RainSummon = {
		Loop = false,
		Keyframes = {
			{ Time = 0, Pose = {}, Easing = CUBIC, Direction = OUT },
			{ Time = 0.5, Pose = SUMMON, Easing = LINEAR },
			{ Time = 1.2, Pose = with(SUMMON, { UpperArm_R = { X = 150, Z = -28 }, UpperArm_L = { X = 150, Z = 28 }, Head = { X = 25 } }), Easing = LINEAR },
			{ Time = 2.0, Pose = SUMMON, Easing = LINEAR },
			{ Time = 2.8, Pose = with(SUMMON, { UpperArm_R = { X = 150, Z = -28 }, UpperArm_L = { X = 150, Z = 28 }, Head = { X = 25 } }), Easing = LINEAR },
			{ Time = 3.6, Pose = SUMMON, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 4.1, Pose = {} },
		},
	},
}

return buildPoseAnimations({ Rig = RIG, Root = ROOT, Path = PATH, Animations = ANIMATIONS, Label = "Pharaoh" })
