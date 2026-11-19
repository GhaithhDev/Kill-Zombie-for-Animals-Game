--[[
	ZombieAnimations

	The area zombies' special-attack animations as pose data, built into
	ServerStorage.KeyframeSequences.Zombie (or ROOT). Every area zombie is the
	same R6 rig (RootJoint, Neck, Right/Left Shoulder, Right/Left Hip), so
	one set plays on all twelve and their exploders. Not synced by Rojo: run
	it in Edit mode with tools/PoseAnimations.luau pasted in front of it (one
	chunk; its header explains how poses are written), then save the place.

	Each is timed to its attack in EnemiesConfig.Specials (and the kind's
	look in EnemyAttacksConfig.Kinds), so change both together:
	  Pounce        JumpSmash: crouch to CrouchTime 0.55, in the air to
	                Windup 1.2, lands (LandTime 0.3)
	  LungeWindup   Charge: the crouch fills Windup 0.8
	  LungeCharge   Charge: loops through the 0.35s dash
	  LungeSnap     Charge: the swipe, then straightening over SettleTime 0.5
	  GrabReach     Grab: arms up through Windup 0.7, lunge (LungeTime 0.15)
	  GrabHold      Grab: loops while it holds someone
	  GrabRelease   Grab: stumbling back over StumbleTime 0.8
	  Howl          Howl: rears back to Windup 0.9, howls, settles (0.5)
	  BurrowDive    Burrow: dives head first over SinkTime 0.45
	  BurrowEmerge  Burrow: bursts out over EmergeTime 0.6
	  Detonate      Detonate: flails and swells over Windup 1.2

	To preview unpublished: set ROOT to ReplicatedStorage.Shared.Assets and
	point the AnimationsConfig values at "kfs:Zombie/<Name>". Publish through
	Open Cloud to the group (see the global CLAUDE.md), then move the
	sources to ServerStorage.KeyframeSequences.Zombie.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local RIG = ReplicatedStorage.Shared.Assets.Enemies.FieldZombie
-- Where the sequences go: ROOT, then each folder in PATH.
local ROOT: Instance = ServerStorage
local PATH = { "KeyframeSequences", "Zombie" }

------------------------------------------------------------------------
-- Poses (R6 joints; degrees about the model's axes, see PoseAnimations)
------------------------------------------------------------------------

-- The zombie's reach: both arms straight out ahead.
local ARMS_OUT = {
	["Right Shoulder"] = { X = 85 },
	["Left Shoulder"] = { X = 85 },
}

-- Crouched to spring: body down and tipped forward, arms swung back, legs
-- bent forward under it.
local CROUCH = {
	RootJoint = { Pos = Vector3.new(0, -0.8, 0), X = -22 },
	Neck = { X = 20 },
	["Right Shoulder"] = { X = -45, Z = -10 },
	["Left Shoulder"] = { X = -45, Z = 10 },
	["Right Hip"] = { X = 50 },
	["Left Hip"] = { X = 35 },
}

local ANIMATIONS = {
	-- JumpSmash: crouch, spring up reaching, tuck at the top, slam down, rise.
	Pounce = {
		Loop = false,
		Keyframes = {
			{ Time = 0, Pose = ARMS_OUT },
			{ Time = 0.55, Pose = CROUCH, Easing = CUBIC, Direction = OUT },
			{
				Time = 0.7,
				Pose = {
					RootJoint = { X = -30 },
					Neck = { X = 15 },
					["Right Shoulder"] = { X = 160, Z = -15 },
					["Left Shoulder"] = { X = 160, Z = 15 },
					["Right Hip"] = { X = -25 },
					["Left Hip"] = { X = -35 },
				},
			},
			{
				Time = 0.95,
				Pose = {
					RootJoint = { X = -15 },
					Neck = { X = 10 },
					["Right Shoulder"] = { X = 130, Z = -30 },
					["Left Shoulder"] = { X = 130, Z = 30 },
					["Right Hip"] = { X = 60 },
					["Left Hip"] = { X = 45 },
				},
				Easing = CUBIC,
				Direction = IN,
			},
			{
				Time = 1.2,
				Pose = {
					RootJoint = { Pos = Vector3.new(0, -0.7, 0), X = -28 },
					Neck = { X = 15 },
					["Right Shoulder"] = { X = 40, Z = -20 },
					["Left Shoulder"] = { X = 40, Z = 20 },
					["Right Hip"] = { X = 45 },
					["Left Hip"] = { X = 30 },
				},
				Easing = CUBIC,
				Direction = OUT,
			},
			{ Time = 1.5, Pose = ARMS_OUT },
		},
	},

	-- Charge (one dash): sinks back to spring, arms cocked behind.
	LungeWindup = {
		Loop = false,
		Keyframes = {
			{ Time = 0, Pose = ARMS_OUT },
			{
				Time = 0.8,
				Pose = {
					RootJoint = { Pos = Vector3.new(0, -0.6, 0), X = -18 },
					Neck = { X = 22 },
					["Right Shoulder"] = { X = -35, Z = -20 },
					["Left Shoulder"] = { X = -35, Z = 20 },
					["Right Hip"] = { X = 45 },
					["Left Hip"] = { X = -15 },
				},
				Easing = CUBIC,
				Direction = OUT,
			},
		},
	},

	-- Charge: flat out, arms reaching, legs pumping.
	LungeCharge = {
		Loop = true,
		Keyframes = {
			{
				Time = 0,
				Pose = {
					RootJoint = { X = -32 },
					Neck = { X = 25 },
					["Right Shoulder"] = { X = 100, Z = 10 },
					["Left Shoulder"] = { X = 100, Z = -10 },
					["Right Hip"] = { X = 55 },
					["Left Hip"] = { X = -30 },
				},
				Easing = LINEAR,
			},
			{
				Time = 0.15,
				Pose = {
					RootJoint = { X = -32 },
					Neck = { X = 25 },
					["Right Shoulder"] = { X = 100, Z = 10 },
					["Left Shoulder"] = { X = 100, Z = -10 },
					["Right Hip"] = { X = -30 },
					["Left Hip"] = { X = 55 },
				},
				Easing = LINEAR,
			},
			{
				Time = 0.3,
				Pose = {
					RootJoint = { X = -32 },
					Neck = { X = 25 },
					["Right Shoulder"] = { X = 100, Z = 10 },
					["Left Shoulder"] = { X = 100, Z = -10 },
					["Right Hip"] = { X = 55 },
					["Left Hip"] = { X = -30 },
				},
				Easing = LINEAR,
			},
		},
	},

	-- Charge's end: both arms swipe in and down across it, then it
	-- straightens up.
	LungeSnap = {
		Loop = false,
		Keyframes = {
			{
				Time = 0,
				Pose = {
					RootJoint = { X = -30 },
					Neck = { X = 20 },
					["Right Shoulder"] = { X = 120, Z = -25 },
					["Left Shoulder"] = { X = 120, Z = 25 },
				},
				Easing = CUBIC,
				Direction = IN,
			},
			{
				Time = 0.1,
				Pose = {
					RootJoint = { X = -20 },
					Neck = { X = 5 },
					["Right Shoulder"] = { X = 30, Z = 30 },
					["Left Shoulder"] = { X = 30, Z = -30 },
					["Right Hip"] = { X = 30 },
					["Left Hip"] = { X = -10 },
				},
				Easing = CUBIC,
				Direction = OUT,
			},
			{ Time = 0.5, Pose = ARMS_OUT },
		},
	},

	-- Grab: arms rise high and open as it rears back, then it lunges and
	-- closes them in front.
	GrabReach = {
		Loop = false,
		Keyframes = {
			{ Time = 0, Pose = ARMS_OUT },
			{
				Time = 0.7,
				Pose = {
					RootJoint = { X = 12 },
					Neck = { X = 15 },
					["Right Shoulder"] = { X = 130, Z = -35 },
					["Left Shoulder"] = { X = 130, Z = 35 },
					["Right Hip"] = { X = -10 },
					["Left Hip"] = { X = 10 },
				},
				Easing = CUBIC,
				Direction = IN,
			},
			{
				Time = 0.85,
				Pose = {
					RootJoint = { X = -18 },
					Neck = { X = -5 },
					["Right Shoulder"] = { X = 85, Z = 25 },
					["Left Shoulder"] = { X = 85, Z = -25 },
					["Right Hip"] = { X = 30 },
					["Left Hip"] = { X = -20 },
				},
				Easing = CUBIC,
				Direction = OUT,
			},
			{ Time = 1.4, Pose = ARMS_OUT },
		},
	},

	-- Grab: hugging its catch, arms clamped in, shaking it side to side.
	GrabHold = {
		Loop = true,
		Keyframes = {
			{
				Time = 0,
				Pose = {
					RootJoint = { X = -14, Y = 10 },
					Neck = { X = -10, Y = -10 },
					["Right Shoulder"] = { X = 80, Z = 30 },
					["Left Shoulder"] = { X = 80, Z = -30 },
					["Right Hip"] = { X = 20 },
					["Left Hip"] = { X = -15 },
				},
			},
			{
				Time = 0.15,
				Pose = {
					RootJoint = { X = -10, Y = -10 },
					Neck = { X = -6, Y = 10 },
					["Right Shoulder"] = { X = 70, Z = 38 },
					["Left Shoulder"] = { X = 70, Z = -38 },
					["Right Hip"] = { X = 20 },
					["Left Hip"] = { X = -15 },
				},
			},
			{
				Time = 0.3,
				Pose = {
					RootJoint = { X = -14, Y = 10 },
					Neck = { X = -10, Y = -10 },
					["Right Shoulder"] = { X = 80, Z = 30 },
					["Left Shoulder"] = { X = 80, Z = -30 },
					["Right Hip"] = { X = 20 },
					["Left Hip"] = { X = -15 },
				},
			},
		},
	},

	-- Grab: shoved off, it reels back with its arms flung wide, then
	-- recovers.
	GrabRelease = {
		Loop = false,
		Keyframes = {
			{
				Time = 0,
				Pose = {
					RootJoint = { X = -12 },
					["Right Shoulder"] = { X = 80, Z = 30 },
					["Left Shoulder"] = { X = 80, Z = -30 },
				},
				Easing = CUBIC,
				Direction = OUT,
			},
			{
				Time = 0.25,
				Pose = {
					RootJoint = { X = 22 },
					Neck = { X = 25 },
					["Right Shoulder"] = { X = 50, Z = -60 },
					["Left Shoulder"] = { X = 50, Z = 60 },
					["Right Hip"] = { X = 25 },
					["Left Hip"] = { X = -20 },
				},
			},
			{ Time = 0.8, Pose = ARMS_OUT },
		},
	},

	-- Howl: rears back with arms spread and head up, throws itself forward
	-- howling at the sky, settles.
	Howl = {
		Loop = false,
		Keyframes = {
			{ Time = 0, Pose = ARMS_OUT },
			{
				Time = 0.9,
				Pose = {
					RootJoint = { Pos = Vector3.new(0, -0.3, 0), X = 22 },
					Neck = { X = 20 },
					["Right Shoulder"] = { X = 30, Z = -55 },
					["Left Shoulder"] = { X = 30, Z = 55 },
					["Right Hip"] = { X = -15 },
					["Left Hip"] = { X = 15 },
				},
				Easing = CUBIC,
				Direction = IN,
			},
			{
				Time = 1.0,
				Pose = {
					RootJoint = { X = -15 },
					Neck = { X = 40 },
					["Right Shoulder"] = { X = 70, Z = -75 },
					["Left Shoulder"] = { X = 70, Z = 75 },
					["Right Hip"] = { X = 20 },
					["Left Hip"] = { X = -15 },
				},
			},
			{
				Time = 1.15,
				Pose = {
					RootJoint = { X = -12 },
					Neck = { X = 35 },
					["Right Shoulder"] = { X = 75, Z = -70 },
					["Left Shoulder"] = { X = 75, Z = 70 },
					["Right Hip"] = { X = 20 },
					["Left Hip"] = { X = -15 },
				},
			},
			{ Time = 1.4, Pose = ARMS_OUT },
		},
	},

	-- Burrow: a hop and a dive head first, arms together over its head.
	BurrowDive = {
		Loop = false,
		Keyframes = {
			{ Time = 0, Pose = ARMS_OUT },
			{
				Time = 0.15,
				Pose = with(CROUCH, { ["Right Shoulder"] = { X = -30 }, ["Left Shoulder"] = { X = -30 } }),
				Easing = CUBIC,
				Direction = OUT,
			},
			{
				Time = 0.45,
				Pose = {
					RootJoint = { X = -70 },
					Neck = { X = 25 },
					["Right Shoulder"] = { X = 175, Z = 12 },
					["Left Shoulder"] = { X = 175, Z = -12 },
					["Right Hip"] = { X = -15 },
					["Left Hip"] = { X = -15 },
				},
			},
		},
	},

	-- Burrow: bursts up with its arms thrown overhead, spreads them at the
	-- top, lands in a crouch.
	BurrowEmerge = {
		Loop = false,
		Keyframes = {
			{
				Time = 0,
				Pose = {
					RootJoint = { X = 8 },
					Neck = { X = 25 },
					["Right Shoulder"] = { X = 175, Z = 10 },
					["Left Shoulder"] = { X = 175, Z = -10 },
					["Right Hip"] = { X = -10 },
					["Left Hip"] = { X = 10 },
				},
				Easing = CUBIC,
				Direction = OUT,
			},
			{
				Time = 0.3,
				Pose = {
					RootJoint = { X = 12 },
					Neck = { X = 30 },
					["Right Shoulder"] = { X = 150, Z = -45 },
					["Left Shoulder"] = { X = 150, Z = 45 },
					["Right Hip"] = { X = 25 },
					["Left Hip"] = { X = 15 },
				},
				Easing = CUBIC,
				Direction = IN,
			},
			{
				Time = 0.6,
				Pose = {
					RootJoint = { Pos = Vector3.new(0, -0.5, 0), X = -18 },
					Neck = { X = 15 },
					["Right Shoulder"] = { X = 60, Z = -20 },
					["Left Shoulder"] = { X = 60, Z = 20 },
					["Right Hip"] = { X = 40 },
					["Left Hip"] = { X = 25 },
				},
			},
		},
	},

	-- Detonate: flails, arms out and shaking more and more, head thrown back
	-- at the end.
	Detonate = {
		Loop = false,
		Keyframes = {
			{ Time = 0, Pose = ARMS_OUT },
			{
				Time = 0.3,
				Pose = {
					RootJoint = { X = 8, Y = 10 },
					Neck = { X = 10, Y = -15 },
					["Right Shoulder"] = { X = 40, Z = -70 },
					["Left Shoulder"] = { X = 20, Z = 60 },
				},
			},
			{
				Time = 0.55,
				Pose = {
					RootJoint = { X = 10, Y = -12 },
					Neck = { X = 15, Y = 15 },
					["Right Shoulder"] = { X = 20, Z = -60 },
					["Left Shoulder"] = { X = 45, Z = 75 },
				},
			},
			{
				Time = 0.75,
				Pose = {
					RootJoint = { X = 12, Y = 12 },
					Neck = { X = 20, Y = -15 },
					["Right Shoulder"] = { X = 55, Z = -80 },
					["Left Shoulder"] = { X = 25, Z = 65 },
				},
			},
			{
				Time = 0.9,
				Pose = {
					RootJoint = { X = 12, Y = -12 },
					Neck = { X = 25, Y = 15 },
					["Right Shoulder"] = { X = 30, Z = -70 },
					["Left Shoulder"] = { X = 55, Z = 80 },
				},
			},
			{
				Time = 1.2,
				Pose = {
					RootJoint = { Pos = Vector3.new(0, 0.2, 0), X = 18 },
					Neck = { X = 40 },
					["Right Shoulder"] = { X = 160, Z = -45 },
					["Left Shoulder"] = { X = 160, Z = 45 },
					["Right Hip"] = { Z = 10 },
					["Left Hip"] = { Z = -10 },
				},
				Easing = CUBIC,
				Direction = IN,
			},
		},
	},
}

return buildPoseAnimations({
	Label = "Zombie",
	Rig = RIG,
	Root = ROOT,
	Path = PATH,
	Animations = ANIMATIONS,
})
