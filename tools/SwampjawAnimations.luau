--[[
	SwampjawAnimations

	The Swampjaw's animations as pose data (Idle, Walk, LungeWindup,
	LungeCharge, LungeSnap, MudThrow, Quake), built into
	ServerStorage.KeyframeSequences.Swampjaw. Not synced by Rojo: run it in
	Edit mode with tools/PoseAnimations.luau pasted in front of it (one
	chunk; its header explains how poses are written), then save the place.
	Rerun it after changing a pose.

	They're published to the game's group and AnimationsConfig holds their
	"rbxassetid://..." ids, so a rebuilt one must be uploaded again (Open
	Cloud, see the global CLAUDE.md) and its id updated. To preview a change
	first, point its AnimationsConfig value at "kfs:Swampjaw/<Name>" and set
	ROOT to Shared.Assets, where EnemyAnimations looks.

	The timings match the attacks' config (EnemiesConfig.Swampjaw and
	EnemyAttacksConfig.Kinds): the lunge's crouch fills its Windup (1s), the
	charge loops through the dash, the snap is at its end; the mud leaves the
	hands at LaunchTime (0.7s); the quake's slam lands at its Windup (1.2s).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local RIG = ReplicatedStorage.Shared.Assets.Enemies.Swampjaw
-- Where the sequences go: ROOT, then each folder in PATH.
local ROOT: Instance = ServerStorage
local PATH = { "KeyframeSequences", "Swampjaw" }

------------------------------------------------------------------------
-- Poses
------------------------------------------------------------------------

-- The lunge's charging body, which its windup ends near and its snap starts
-- from.
local CHARGE_BODY = {
	Hips = { Pos = Vector3.new(0, -0.6, 0) },
	Spine = { X = -22 },
	Chest = { X = -6 },
	Head = { X = 14 },
	Jaw = { X = 35 },
	Shoulder_R = { X = -35 },
	Shoulder_L = { X = -35 },
	Tail = { X = -15 },
}

-- Each animation: Loop, and keyframes { Time, Pose, Easing?, Direction? }.
-- A keyframe's easing shapes the move to the next one.
local ANIMATIONS = {
	-- Breathing: the chest swells and tips back, the jaw parts a little, the
	-- tail sways.
	Idle = {
		Loop = true,
		Keyframes = {
			{ Time = 0, Pose = { Spine = { X = 2 }, Tail = { Y = 6 }, Shoulder_R = { X = 6 }, Shoulder_L = { X = 6 } } },
			{
				Time = 1.2,
				Pose = {
					Spine = { X = -1 },
					Chest = { X = -3 },
					Head = { X = -3 },
					Jaw = { X = 5 },
					Tail = { Y = -6 },
					Shoulder_R = { X = 10, Z = -3 },
					Shoulder_L = { X = 10, Z = 3 },
				},
			},
			{ Time = 2.4, Pose = { Spine = { X = 2 }, Tail = { Y = 6 }, Shoulder_R = { X = 6 }, Shoulder_L = { X = 6 } } },
		},
	},

	-- A heavy stomp: legs and arms swing opposite, the body bobs down on each
	-- step, the spine twists and the tail swings against it. In place.
	Walk = {
		Loop = true,
		Keyframes = {
			{
				Time = 0,
				Pose = {
					Leg_R = { X = 25 },
					Leg_L = { X = -25 },
					Foot_R = { X = -10 },
					Foot_L = { X = 15 },
					Shoulder_R = { X = -15 },
					Shoulder_L = { X = 15 },
					Spine = { X = -4, Y = 5 },
					Tail = { Y = -10 },
				},
				Easing = LINEAR,
			},
			{ Time = 0.2, Pose = { Hips = { Pos = Vector3.new(0, -0.35, 0) }, Spine = { X = -4 } }, Easing = LINEAR },
			{
				Time = 0.4,
				Pose = {
					Leg_R = { X = -25 },
					Leg_L = { X = 25 },
					Foot_R = { X = 15 },
					Foot_L = { X = -10 },
					Shoulder_R = { X = 15 },
					Shoulder_L = { X = -15 },
					Spine = { X = -4, Y = -5 },
					Tail = { Y = 10 },
				},
				Easing = LINEAR,
			},
			{ Time = 0.6, Pose = { Hips = { Pos = Vector3.new(0, -0.35, 0) }, Spine = { X = -4 } }, Easing = LINEAR },
			{
				Time = 0.8,
				Pose = {
					Leg_R = { X = 25 },
					Leg_L = { X = -25 },
					Foot_R = { X = -10 },
					Foot_L = { X = 15 },
					Shoulder_R = { X = -15 },
					Shoulder_L = { X = 15 },
					Spine = { X = -4, Y = 5 },
					Tail = { Y = -10 },
				},
				Easing = LINEAR,
			},
		},
	},

	-- Gator Lunge, 1: crouches low, leans in, arms back, jaws wide. Holds the
	-- last pose until the charge starts.
	LungeWindup = {
		Loop = false,
		Keyframes = {
			{ Time = 0, Pose = {}, Easing = CUBIC, Direction = OUT },
			{
				Time = 0.35,
				Pose = with(CHARGE_BODY, {
					Spine = { X = -14 },
					Head = { X = 10 },
					Jaw = { X = 30 },
					Shoulder_R = { X = -25 },
					Shoulder_L = { X = -25 },
					Leg_R = { X = 25 },
					Leg_L = { X = 25 },
					Foot_R = { X = -25 },
					Foot_L = { X = -25 },
					Tail = { X = -12 },
				}),
				Easing = CUBIC,
				Direction = IN_OUT,
			},
			{
				Time = 1,
				Pose = with(CHARGE_BODY, {
					Hips = { Pos = Vector3.new(0, -0.75, 0) },
					Spine = { X = -18 },
					Leg_R = { X = 28 },
					Leg_L = { X = 28 },
					Foot_R = { X = -28 },
					Foot_L = { X = -28 },
				}),
			},
		},
	},

	-- Gator Lunge, 2: the charge, legs pumping, leaning hard, jaws open.
	-- Looped through the dash.
	LungeCharge = {
		Loop = true,
		Keyframes = {
			{ Time = 0, Pose = with(CHARGE_BODY, { Leg_R = { X = 35 }, Leg_L = { X = -20 }, Foot_R = { X = -20 }, Foot_L = { X = 10 } }), Easing = LINEAR },
			{
				Time = 0.15,
				Pose = with(CHARGE_BODY, {
					Hips = { Pos = Vector3.new(0, -0.3, 0) },
					Leg_R = { X = -20 },
					Leg_L = { X = 35 },
					Foot_R = { X = 10 },
					Foot_L = { X = -20 },
				}),
				Easing = LINEAR,
			},
			{ Time = 0.3, Pose = with(CHARGE_BODY, { Leg_R = { X = 35 }, Leg_L = { X = -20 }, Foot_R = { X = -20 }, Foot_L = { X = 10 } }), Easing = LINEAR },
		},
	},

	-- Gator Lunge, 3: the jaws slam shut, the head dips, then it straightens.
	LungeSnap = {
		Loop = false,
		Keyframes = {
			{ Time = 0, Pose = CHARGE_BODY, Easing = CUBIC, Direction = IN },
			{ Time = 0.08, Pose = with(CHARGE_BODY, { Jaw = { X = -4 }, Head = { X = -6 }, Spine = { X = -18 } }), Easing = CUBIC, Direction = IN_OUT },
			{ Time = 0.5, Pose = {} },
		},
	},

	-- Mud Bomb: scoops low, heaves the mud overhead with both hands, hurls it
	-- (it leaves the hands at 0.7s), and lowers its arms.
	MudThrow = {
		Loop = false,
		Keyframes = {
			{ Time = 0, Pose = {}, Easing = CUBIC, Direction = OUT },
			{
				Time = 0.25,
				Pose = {
					Hips = { Pos = Vector3.new(0, -0.5, 0) },
					Spine = { X = -28 },
					Chest = { X = -10 },
					Head = { X = 8 },
					Leg_R = { X = 20 },
					Leg_L = { X = 20 },
					Foot_R = { X = -20 },
					Foot_L = { X = -20 },
					Shoulder_R = { X = 35 },
					Shoulder_L = { X = 35 },
					Tail = { X = -10 },
				},
				Easing = CUBIC,
				Direction = IN_OUT,
			},
			{
				Time = 0.7,
				Pose = {
					Spine = { X = 12 },
					Chest = { X = 8 },
					Head = { X = 15 },
					Jaw = { X = 10 },
					Shoulder_R = { X = 165 },
					Shoulder_L = { X = 165 },
					Tail = { X = 8 },
				},
				Easing = CUBIC,
				Direction = IN,
			},
			{
				Time = 0.85,
				Pose = {
					Spine = { X = -18 },
					Chest = { X = -8 },
					Head = { X = -4 },
					Shoulder_R = { X = 70 },
					Shoulder_L = { X = 70 },
				},
				Easing = CUBIC,
				Direction = IN_OUT,
			},
			{ Time = 1.4, Pose = {} },
		},
	},

	-- Swamp Quake: rears up with fists overhead, roaring, holds, slams the
	-- ground at 1.2s (dropping into a crouch), holds, then recovers.
	Quake = {
		Loop = false,
		Keyframes = {
			{ Time = 0, Pose = {}, Easing = CUBIC, Direction = OUT },
			{
				Time = 0.5,
				Pose = {
					Hips = { Pos = Vector3.new(0, 0.3, 0) },
					Spine = { X = 14 },
					Chest = { X = 8 },
					Head = { X = 18 },
					Jaw = { X = 30 },
					Shoulder_R = { X = 165 },
					Shoulder_L = { X = 165 },
					Tail = { X = 12 },
				},
				Easing = CUBIC,
				Direction = IN_OUT,
			},
			{
				Time = 1.05,
				Pose = {
					Hips = { Pos = Vector3.new(0, 0.35, 0) },
					Spine = { X = 16 },
					Chest = { X = 9 },
					Head = { X = 20 },
					Jaw = { X = 32 },
					Shoulder_R = { X = 172 },
					Shoulder_L = { X = 172 },
					Tail = { X = 12 },
				},
				Easing = CUBIC,
				Direction = IN,
			},
			{
				Time = 1.2,
				Pose = {
					Hips = { Pos = Vector3.new(0, -1.2, 0) },
					Spine = { X = -20 },
					Chest = { X = -10 },
					Head = { X = -6 },
					Shoulder_R = { X = 45 },
					Shoulder_L = { X = 45 },
					Leg_R = { X = 25 },
					Leg_L = { X = 25 },
					Foot_R = { X = -25 },
					Foot_L = { X = -25 },
					Tail = { X = -10 },
				},
				Easing = CUBIC,
				Direction = OUT,
			},
			{
				Time = 1.55,
				Pose = {
					Hips = { Pos = Vector3.new(0, -1.1, 0) },
					Spine = { X = -18 },
					Chest = { X = -9 },
					Head = { X = -4 },
					Shoulder_R = { X = 45 },
					Shoulder_L = { X = 45 },
					Leg_R = { X = 23 },
					Leg_L = { X = 23 },
					Foot_R = { X = -23 },
					Foot_L = { X = -23 },
					Tail = { X = -10 },
				},
				Easing = CUBIC,
				Direction = IN_OUT,
			},
			{ Time = 2.05, Pose = {} },
		},
	},
}

return buildPoseAnimations({ Rig = RIG, Root = ROOT, Path = PATH, Animations = ANIMATIONS, Label = "Swampjaw" })
