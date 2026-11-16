--[[
	WardenAnimations

	The Fossil Warden's animations as pose data (Idle, Walk, Roar,
	PillarStrike, RuinSummon, SpokesStomp, TempleSummon), built into
	ROOT.KeyframeSequences.FossilWarden. Not synced by Rojo: run it in Edit
	mode with tools/PoseAnimations.luau pasted in front of it (one chunk; its
	header explains how poses are written), then save the place.

	While AnimationsConfig points at "kfs:FossilWarden/<Name>", ROOT must be
	Shared.Assets, where EnemyAnimations looks (Studio playtests only). Once
	they're published (Open Cloud, see the global CLAUDE.md) and
	AnimationsConfig holds their ids, ROOT stays ServerStorage to keep the
	sources; a rebuilt one must be uploaded again and its id updated.

	Joints (the rig's Motor6Ds, the same names as the Molten Colossus's):
	Hips (the whole body), Chest, Head, UpperArm_R/L (shoulders), Hand_R/L
	(elbows: the forearm and hand), Leg_R/L, Foot_R/L.

	The timings match the attacks' config (EnemiesConfig.FossilWarden): the
	roar comes at its Windup (1s); the pillar fist strikes at its Windup
	(1.2s) and holds while the row bursts up (7 ticks, 0.84s); the ruins are
	called down for each wave (Windup 2s, then 3s); the stomps land with each
	wave of bones (Windup 1.2s, then 2.2s); the temple slam lands at its
	Windup (0.9s) and it roars while the ring rises, standing by the attack's
	end (Windup + Recovery, 3.9s).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local RIG = ReplicatedStorage.Shared.Assets.Enemies.FossilWarden
-- Where the sequences go: ROOT, then each folder in PATH.
local ROOT: Instance = ServerStorage
local PATH = { "KeyframeSequences", "FossilWarden" }

------------------------------------------------------------------------
-- Poses
------------------------------------------------------------------------

-- Reared back, chest out and arms drawn behind: filling its lungs.
local REAR = {
	Hips = { Pos = Vector3.new(0, 0.3, 0) },
	Chest = { X = 22 },
	Head = { X = 18 },
	UpperArm_R = { X = -32, Z = -30 },
	UpperArm_L = { X = -32, Z = 30 },
	Hand_R = { X = 25 },
	Hand_L = { X = 25 },
	Leg_R = { X = -8 },
	Leg_L = { X = 12 },
	Foot_L = { X = -10 },
}

-- The roar: lurched forward, arms flung wide, jaw to the sky.
local ROAR_OUT = {
	Hips = { Pos = Vector3.new(0, -1, 0) },
	Chest = { X = -22 },
	Head = { X = 12 },
	UpperArm_R = { X = 60, Z = -75 },
	UpperArm_L = { X = 60, Z = 75 },
	Hand_R = { X = 15 },
	Hand_L = { X = 15 },
	Leg_R = { X = 22, Z = 8 },
	Leg_L = { X = -16, Z = -8 },
	Foot_R = { X = -18 },
	Foot_L = { X = 14 },
}

-- The right fist drawn high behind its head.
local FIST_HIGH = {
	Chest = { X = 14, Y = 20 },
	Head = { X = 8, Y = -12 },
	UpperArm_R = { X = 172, Z = -18 },
	Hand_R = { X = 45 },
	UpperArm_L = { X = 35, Z = 20 },
	Hand_L = { X = 30 },
	Leg_R = { X = -10 },
	Leg_L = { X = 18 },
	Foot_L = { X = -14 },
}

-- The right fist driven into the ground in front, crouched over it.
local FIST_DOWN = {
	Hips = { Pos = Vector3.new(0, -2.2, 0) },
	Chest = { X = -36, Y = -14 },
	Head = { X = 20 },
	UpperArm_R = { X = 76, Z = -5 },
	Hand_R = { X = 5 },
	UpperArm_L = { X = 20, Z = 35 },
	Hand_L = { X = 25 },
	Leg_R = { X = 36 },
	Leg_L = { X = -10 },
	Foot_R = { X = -36 },
	Foot_L = { X = 10 },
}

-- Both arms raised overhead and spread, calling the ruins down.
local CALL_UP = {
	Chest = { X = 16 },
	Head = { X = 24 },
	UpperArm_R = { X = 168, Z = -28 },
	UpperArm_L = { X = 168, Z = 28 },
	Hand_R = { X = 10 },
	Hand_L = { X = 10 },
}

-- Both arms dragged down in front: bringing them down.
local CALL_DOWN = {
	Hips = { Pos = Vector3.new(0, -0.9, 0) },
	Chest = { X = -14 },
	Head = { X = 6 },
	UpperArm_R = { X = 95, Z = -22 },
	UpperArm_L = { X = 95, Z = 22 },
	Hand_R = { X = 35 },
	Hand_L = { X = 35 },
	Leg_R = { X = 12 },
	Foot_R = { X = -10 },
}

-- A leg (`leg`, "R" or "L") lifted high to stomp, arms out for balance.
local function liftLeg(leg: string)
	local other = if leg == "R" then "L" else "R"
	local side = if leg == "R" then 1 else -1
	return {
		Hips = { Pos = Vector3.new(0, 0.3, 0) },
		Chest = { X = 10, Z = 6 * side },
		Head = { X = 6 },
		UpperArm_R = { X = 30, Z = -45 },
		UpperArm_L = { X = 30, Z = 45 },
		Hand_R = { X = 20 },
		Hand_L = { X = 20 },
		["Leg_" .. leg] = { X = 70 },
		["Foot_" .. leg] = { X = -40 },
		["Leg_" .. other] = { X = -6 },
	}
end

-- The stomp landed: crouched hard over the foot that came down.
local function stomped(leg: string)
	local other = if leg == "R" then "L" else "R"
	return {
		Hips = { Pos = Vector3.new(0, -1.8, 0) },
		Chest = { X = -22 },
		Head = { X = 14 },
		UpperArm_R = { X = 20, Z = -55 },
		UpperArm_L = { X = 20, Z = 55 },
		Hand_R = { X = 25 },
		Hand_L = { X = 25 },
		["Leg_" .. leg] = { X = 34 },
		["Foot_" .. leg] = { X = -34 },
		["Leg_" .. other] = { X = -14 },
		["Foot_" .. other] = { X = 14 },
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

-- Standing tall with its arms flung wide and head back.
local TRIUMPH = {
	Chest = { X = 14 },
	Head = { X = 22 },
	UpperArm_R = { X = 110, Z = -70 },
	UpperArm_L = { X = 110, Z = 70 },
	Hand_R = { X = 30 },
	Hand_L = { X = 30 },
	Leg_R = { X = -6, Z = 6 },
	Leg_L = { X = 6, Z = -6 },
}

local STEP = {
	Chest = { X = -8, Y = 7 },
	Leg_R = { X = 26 },
	Leg_L = { X = -24 },
	Foot_R = { X = -10 },
	Foot_L = { X = 16 },
	UpperArm_R = { X = -20, Z = -12 },
	UpperArm_L = { X = 24, Z = 12 },
	Hand_R = { X = 15 },
	Hand_L = { X = 25 },
}
local STEP_OTHER = {
	Chest = { X = -8, Y = -7 },
	Leg_R = { X = -24 },
	Leg_L = { X = 26 },
	Foot_R = { X = 16 },
	Foot_L = { X = -10 },
	UpperArm_R = { X = 24, Z = -12 },
	UpperArm_L = { X = -20, Z = 12 },
	Hand_R = { X = 25 },
	Hand_L = { X = 15 },
}
local PASSING = { Hips = { Pos = Vector3.new(0, -0.7, 0) }, Chest = { X = -8 }, UpperArm_R = { X = 0, Z = -12 }, UpperArm_L = { X = 0, Z = 12 }, Hand_R = { X = 20 }, Hand_L = { X = 20 } }

local ANIMATIONS = {
	-- Slow, grinding breaths, the old bones creaking.
	Idle = {
		Loop = true,
		Keyframes = {
			{ Time = 0, Pose = { Chest = { X = 3 }, Head = { X = 2 }, UpperArm_R = { X = 5, Z = -10 }, UpperArm_L = { X = 5, Z = 10 } } },
			{
				Time = 1.8,
				Pose = {
					Hips = { Pos = Vector3.new(0, -0.5, 0) },
					Chest = { X = -5 },
					Head = { X = -8, Y = 6 },
					UpperArm_R = { X = 10, Z = -12 },
					UpperArm_L = { X = 10, Z = 12 },
					Hand_R = { X = 18 },
					Hand_L = { X = 18 },
				},
			},
			{ Time = 3.6, Pose = { Chest = { X = 3 }, Head = { X = 2 }, UpperArm_R = { X = 5, Z = -10 }, UpperArm_L = { X = 5, Z = 10 } } },
		},
	},

	-- A heavy, grinding stride, arms swinging opposite the legs. In place.
	Walk = {
		Loop = true,
		Keyframes = {
			{ Time = 0, Pose = STEP, Easing = LINEAR },
			{ Time = 0.25, Pose = PASSING, Easing = LINEAR },
			{ Time = 0.5, Pose = STEP_OTHER, Easing = LINEAR },
			{ Time = 0.75, Pose = PASSING, Easing = LINEAR },
			{ Time = 1, Pose = STEP, Easing = LINEAR },
		},
	},

	-- Ancient Roar: rearing back by 0.75s, lurching forward to roar at 1s
	-- (the shockwave), shaking with it to 1.6s, standing again by 2.2s.
	Roar = {
		Loop = false,
		Keyframes = {
			{ Time = 0, Pose = {}, Easing = CUBIC, Direction = OUT },
			{ Time = 0.75, Pose = REAR, Easing = CUBIC, Direction = IN },
			{ Time = 1, Pose = ROAR_OUT, Easing = CUBIC, Direction = OUT },
			{ Time = 1.3, Pose = with(ROAR_OUT, { Chest = { X = -18, Y = 6 }, Head = { X = 16 } }), Easing = CUBIC, Direction = IN_OUT },
			{ Time = 1.6, Pose = ROAR_OUT, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 2.2, Pose = {} },
		},
	},

	-- Pillar Row: the fist drawn high by 0.6s, wound further, driven into
	-- the ground at 1.2s, held while the pillars burst up to 2.1s, back by
	-- 2.8s.
	PillarStrike = {
		Loop = false,
		Keyframes = {
			{ Time = 0, Pose = {}, Easing = CUBIC, Direction = OUT },
			{ Time = 0.6, Pose = FIST_HIGH, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 1.05, Pose = with(FIST_HIGH, { UpperArm_R = { X = 180, Z = -18 }, Chest = { X = 18, Y = 24 }, Hips = { Pos = Vector3.new(0, 0.3, 0) } }), Easing = CUBIC, Direction = IN },
			{ Time = 1.2, Pose = FIST_DOWN, Easing = CUBIC, Direction = OUT },
			{ Time = 2.1, Pose = FIST_DOWN, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 2.8, Pose = {} },
		},
	},

	-- Ruin Collapse: arms raised by 0.6s and held, dragged down as the first
	-- ruins land (2s), up again by 2.6s, down for the second (3s), held to
	-- 3.6s, standing by 4.3s.
	RuinSummon = {
		Loop = false,
		Keyframes = {
			{ Time = 0, Pose = {}, Easing = CUBIC, Direction = OUT },
			{ Time = 0.6, Pose = CALL_UP, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 1.75, Pose = with(CALL_UP, { Chest = { X = 20 }, UpperArm_R = { X = 175, Z = -24 }, UpperArm_L = { X = 175, Z = 24 } }), Easing = CUBIC, Direction = IN },
			{ Time = 2, Pose = CALL_DOWN, Easing = CUBIC, Direction = OUT },
			{ Time = 2.6, Pose = CALL_UP, Easing = CUBIC, Direction = IN },
			{ Time = 3, Pose = CALL_DOWN, Easing = CUBIC, Direction = OUT },
			{ Time = 3.6, Pose = CALL_DOWN, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 4.3, Pose = {} },
		},
	},

	-- Bone Spokes: the right leg lifted by 0.9s, stomped at 1.2s (the first
	-- wave), the left lifted by 1.9s, stomped at 2.2s (the second), held to
	-- 2.7s, standing by 3.4s.
	SpokesStomp = {
		Loop = false,
		Keyframes = {
			{ Time = 0, Pose = {}, Easing = CUBIC, Direction = OUT },
			{ Time = 0.9, Pose = liftLeg("R"), Easing = CUBIC, Direction = IN },
			{ Time = 1.2, Pose = stomped("R"), Easing = CUBIC, Direction = OUT },
			{ Time = 1.9, Pose = liftLeg("L"), Easing = CUBIC, Direction = IN },
			{ Time = 2.2, Pose = stomped("L"), Easing = CUBIC, Direction = OUT },
			{ Time = 2.7, Pose = stomped("L"), Easing = CUBIC, Direction = IN_OUT },
			{ Time = 3.4, Pose = {} },
		},
	},

	-- Crumbling Temple (phase 2): fists up by 0.45s, slammed down at 0.9s,
	-- held crouched to 1.5s, rising with its arms flung wide by 2.3s as the
	-- ring comes up, held to 3.3s, standing again by 3.9s.
	TempleSummon = {
		Loop = false,
		Keyframes = {
			{ Time = 0, Pose = {}, Easing = CUBIC, Direction = OUT },
			{ Time = 0.45, Pose = FISTS_UP, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 0.75, Pose = with(FISTS_UP, { Chest = { X = 22 }, Hips = { Pos = Vector3.new(0, 0.4, 0) } }), Easing = CUBIC, Direction = IN },
			{ Time = 0.9, Pose = FISTS_DOWN, Easing = CUBIC, Direction = OUT },
			{ Time = 1.5, Pose = FISTS_DOWN, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 2.3, Pose = TRIUMPH, Easing = CUBIC, Direction = IN_OUT },
			{ Time = 3.3, Pose = with(TRIUMPH, { Head = { X = 26 }, Chest = { X = 16 } }), Easing = CUBIC, Direction = IN_OUT },
			{ Time = 3.9, Pose = {} },
		},
	},
}

return buildPoseAnimations({ Rig = RIG, Root = ROOT, Path = PATH, Animations = ANIMATIONS, Label = "FossilWarden" })
