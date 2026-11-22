--[[
	CutsceneConfig

	Everything tunable about The First Rescue: the set, the cast, the sounds and
	each shot. Positions are studs from Stage.Origin, the cage's spot in the
	cherry blossom area (+Z is the side the camera opens on).

	A shot: Duration, From and To ({ Eye, Look, Fov }), and optionally Easing and
	Direction (Enum names) and Orbit (a point: the camera swings round it instead
	of moving straight).
]]

local CutsceneConfig = {}

-- It plays only on a tutorial session (TutorialCompleted is false, so a new player).
CutsceneConfig.PlayInStudio = false -- decided to remove it
CutsceneConfig.PlayLive = false -- decided to remove it
CutsceneConfig.ForceInStudio = false -- plays on every Studio run, tutorial session or not
-- Whether the cutscene ending counts as finishing the tutorial. Off: the guided
-- first run (TutorialConfig) follows it and marks TutorialCompleted itself.
CutsceneConfig.FinishesTutorial = false
CutsceneConfig.ReviewSpeed = 1 -- Studio only: multiplies every shot's length, to study it

-- LocalPlayer attribute: true from before the intro ends until the cutscene does.
CutsceneConfig.Attribute = "CutscenePlaying"

CutsceneConfig.Stage = {
	-- The middle of Workspace.Map.CutsceneStage.CherryBlossom: a full-size copy
	-- of Cherry Blossom off to the side of the map (tools/AreaStages.luau), as
	-- it was before the areas shrank. The shots use its whole width.
	Origin = Vector3.new(-1200, 2.14, -2450),
	FolderName = "CutsceneSet",
	StreamTimeout = 10,
}

CutsceneConfig.Screen = {
	GuiName = "Cutscene",
	-- Seconds to wait for StarterGui.Cutscene and each of its parts. If one never
	-- arrives (unsaved or renamed in Studio), the cutscene is dropped and the game
	-- handed back, rather than holding the player behind IntroGate for good.
	GuiTimeout = 10,
	BackpackGuiName = "BackpackGui",
	BarHeight = 0.11, -- share of the screen each letterbox bar covers
	BarTime = 0.5,
	FadeTime = 0.5,
	SkipDelay = 1,
	SkipPopTime = 0.25,
	SkipKeys = { Enum.KeyCode.ButtonB },
	HudHoldKey = "Cutscene",
	HiddenCoreGui = {
		Enum.CoreGuiType.PlayerList,
		Enum.CoreGuiType.Chat,
		Enum.CoreGuiType.EmotesMenu,
		Enum.CoreGuiType.Health,
	},
}

-- Volume and Pitch are optional. PitchVariation is a +/- range per play.
CutsceneConfig.Sounds = {
	ZombieGroan = { Sfx = "ZombieGroan", Volume = 0.5, PitchVariation = 0.15 },
	AnimalWhine = { Sfx = "AnimalWhine", Volume = 0.6, Looped = true },
}

CutsceneConfig.Cast = {
	Zombie = {
		Model = "Zombie",
		Scale = 1,
		Idle = "ZombieIdle",
		Walk = "ZombieWalk",
		Attack = "ZombieAttack",
		WalkSpeed = 5,
		WalkAnimationSpeed = 0.8,
		LyingHeight = 0.55, -- pivot height above the ground when flat on its back
	},
	Cage = {
		Scale = 1,
		-- Taken out for the close-up, so the lens sees the face between the bars:
		-- front bars (past FrontZ) within this far of the middle.
		CloseUpBarHalfWidth = 1.2,
		FrontZ = 2.9,
	},
	Panda = {
		Model = "Sakura Red Panda",
		Scale = 0.45,
		YawOffset = 0, -- degrees, if the model's front isn't its -Z
		HeadPart = "Head",
		CarryOffset = Vector3.new(0, 1.15, -1.45), -- from the hero's pivot, resting on their forearms
		CarryYaw = -90, -- degrees: faces the hero's right
		-- Out through the open front first, staying under the cage's roof.
		HopOutZ = 5.5,
		HopHeight = 0.5,
		HopSeconds = 0.55,
		JumpHeight = 2.5,
		JumpSeconds = 0.55,
		-- From the Head, at the model's Normal size. The face is the Head's -X side.
		EyeOffsets = { Vector3.new(-1.75, -0.35, 1.25), Vector3.new(-1.75, -0.35, -1.25) },
		Cry = {
			ShakeSide = 0.09,
			ShakeUp = 0.07,
			ShakeSpeed = 22,
			CageShake = 0.045,
			HeadTilt = 12, -- degrees
			HeadSpeed = 7,
			TearTexture = "rbxassetid://9449395070",
			TearColor = Color3.fromRGB(120, 200, 255),
			TearRate = 16, -- per eye
			TearSize = 0.55, -- the droplet fills only the middle of its square image
			TearSpeed = 1.5,
			TearDrop = 18,
			TearLifetime = 0.5,
			TearSpread = 22,
			TearLightEmission = 0.4,
		},
	},
	Guards = { -- the three zombies round the cage
		Vector3.new(-7, 0, -2),
		Vector3.new(7, 0, -2),
		Vector3.new(0, 0, -8),
	},
	Guards2D = { Vector2.new(-7, -2), Vector2.new(7, -2), Vector2.new(0, -8) },
	-- On the hero's side of the cage, so no bullet has to pass through it.
	RevengeGuards = { Vector2.new(6, 9), Vector2.new(9, -5), Vector2.new(10, 5) },
	Wanderers = {
		Count = 7,
		-- Each zombie keeps to one box, so none can cross in front of the camera:
		-- the left and right flanks, and behind the cage.
		Zones = {
			{ Min = Vector2.new(-62, -50), Max = Vector2.new(-22, 42) },
			{ Min = Vector2.new(22, -50), Max = Vector2.new(62, 42) },
			{ Min = Vector2.new(-20, -60), Max = Vector2.new(20, -18) },
		},
		PauseMin = 0.4,
		PauseMax = 1.6,
	},
}

CutsceneConfig.Groans = { GapMin = 1.6, GapMax = 2.7 }

------------------------------------------------------------------------
-- Scene 1: The Problem (about 8.6s of the 70)
------------------------------------------------------------------------
CutsceneConfig.Scenes = {
	Problem = {
		Shots = {
			Wide = {
				Duration = 2.6,
				From = { Eye = Vector3.new(0, 36, 84), Look = Vector3.new(0, 2, -12), Fov = 62 },
				To = { Eye = Vector3.new(0, 27, 64), Look = Vector3.new(0, 2, -8), Fov = 58 },
				Easing = "Sine",
				Direction = "InOut",
			},
			ZoomToCage = {
				Duration = 2.2,
				From = { Eye = Vector3.new(0, 8, 26), Look = Vector3.new(0, 3, 0), Fov = 50 },
				To = { Eye = Vector3.new(0, 5, 12.5), Look = Vector3.new(0, 2.8, 0), Fov = 44 },
				Easing = "Quad",
				Direction = "In",
			},
			CloseUp = {
				Duration = 1.8,
				From = { Eye = Vector3.new(1.4, 2.6, 7), Look = Vector3.new(0, 1.55, 1.5), Fov = 38 },
				To = { Eye = Vector3.new(0.7, 2.4, 6.2), Look = Vector3.new(0, 1.55, 1.5), Fov = 34 },
				Easing = "Sine",
				Direction = "Out",
			},
			RevealGuards = {
				Duration = 2,
				From = { Eye = Vector3.new(3, 3.6, 7.5), Look = Vector3.new(0, 3, 0), Fov = 42 },
				To = { Eye = Vector3.new(-13, 8, 15), Look = Vector3.new(0, 3, -2), Fov = 56 },
				Orbit = Vector3.new(0, 3, 0),
				Easing = "Quad",
				Direction = "InOut",
			},
		},
	},

	------------------------------------------------------------------------
	-- Scene 2: The Hero Arrives (7.8s)
	------------------------------------------------------------------------
	Hero = {
		Shots = {
			WalksIn = {
				Duration = 2.2,
				From = { Eye = Vector3.new(14, 5, 40), Look = Vector3.new(0, 3.5, 42), Fov = 50 },
				To = { Eye = Vector3.new(12, 5, 34), Look = Vector3.new(0, 3.5, 33), Fov = 48 },
				Easing = "Sine",
			},
			Notices = {
				Duration = 1.6,
				From = { Eye = Vector3.new(1.6, 5.1, 26.8), Look = Vector3.new(0, 4.9, 31), Fov = 38 },
				To = { Eye = Vector3.new(1, 5, 27.6), Look = Vector3.new(0, 4.9, 31), Fov = 34 },
				Easing = "Sine",
				Direction = "Out",
			},
			DrawsPistol = {
				Duration = 1.8,
				From = { Eye = Vector3.new(-5.5, 4.4, 26), Look = Vector3.new(0.6, 3.6, 29.5), Fov = 46 },
				To = { Eye = Vector3.new(-5, 4.2, 26.6), Look = Vector3.new(0.6, 3.6, 29.5), Fov = 40 },
				Easing = "Sine",
			},
			Marches = {
				Duration = 2.2,
				From = { Eye = Vector3.new(-4, 5, 42), Look = Vector3.new(0, 4, 12), Fov = 50 },
				To = { Eye = Vector3.new(-4, 4.8, 35), Look = Vector3.new(0, 4, 12), Fov = 48 },
				Easing = "Sine",
			},
		},
	},

	------------------------------------------------------------------------
	-- Scene 3: The Humiliation (9.7s)
	------------------------------------------------------------------------
	Humiliation = {
		Shots = {
			Shoots = {
				Duration = 1.6,
				From = { Eye = Vector3.new(5, 4.4, 28), Look = Vector3.new(0, 3.6, 20), Fov = 48 },
				To = { Eye = Vector3.new(4.5, 4.2, 26), Look = Vector3.new(0, 3.6, 20), Fov = 46 },
			},
			NoDamage = {
				Duration = 1.6,
				From = { Eye = Vector3.new(5, 5, 22), Look = Vector3.new(0, 4.4, 15), Fov = 44 },
				To = { Eye = Vector3.new(4.4, 4.9, 21), Look = Vector3.new(0, 4.4, 15), Fov = 40 },
				Easing = "Sine",
			},
			Surrounded = {
				Duration = 1.6,
				From = { Eye = Vector3.new(9, 17, 34), Look = Vector3.new(0, 3, 22), Fov = 50 },
				To = { Eye = Vector3.new(8.5, 18, 32), Look = Vector3.new(0, 3, 22), Fov = 48 },
				Easing = "Sine",
			},
			Punched = {
				Duration = 1.5,
				From = { Eye = Vector3.new(9, 4, 21), Look = Vector3.new(1, 4, 20), Fov = 50 },
				To = { Eye = Vector3.new(11, 5, 21), Look = Vector3.new(8, 6, 18), Fov = 54 },
				Easing = "Quad",
				Direction = "In",
			},
			Lands = {
				Duration = 1.4,
				From = { Eye = Vector3.new(24, 3.5, 23), Look = Vector3.new(30, 2, 16), Fov = 46 },
				To = { Eye = Vector3.new(24.5, 3.4, 22.5), Look = Vector3.new(30, 2, 16), Fov = 44 },
			},
			Cries = {
				Duration = 4.5, -- SadTrombone is 4.99s long
				From = { Eye = Vector3.new(23, 3, 16.5), Look = Vector3.new(30, 2, 16), Fov = 42 },
				To = { Eye = Vector3.new(24, 2.8, 16.5), Look = Vector3.new(30, 2, 16), Fov = 38 },
				Easing = "Sine",
				Direction = "Out",
			},
		},
	},

	------------------------------------------------------------------------
	-- Scene 4: The Upgrade (7.4s)
	------------------------------------------------------------------------
	Upgrade = {
		Shots = {
			BigGun = {
				Duration = 1.6,
				From = { Eye = Vector3.new(48.8, 6.3, -4.35), Look = Vector3.new(54.75, 6, -8.05), Fov = 56 },
				To = { Eye = Vector3.new(50, 6.2, -5.1), Look = Vector3.new(54.75, 6, -8.05), Fov = 50 },
				Easing = "Sine",
				Direction = "Out",
			},
			WalksToStall = {
				Duration = 2,
				From = { Eye = Vector3.new(32, 5.5, 15), Look = Vector3.new(46, 4, -2), Fov = 50 },
				To = { Eye = Vector3.new(34, 5.5, 12), Look = Vector3.new(50, 4.5, -5), Fov = 48 },
				Easing = "Sine",
			},
			LooksAtPistol = {
				Duration = 1.4,
				From = { Eye = Vector3.new(54.5, 4.6, -1.3), Look = Vector3.new(50.9, 4.3, -6.2), Fov = 44 },
				To = { Eye = Vector3.new(54.2, 4.6, -1.6), Look = Vector3.new(50.9, 4.3, -6.2), Fov = 40 },
				Easing = "Sine",
			},
			LooksAtBigGun = {
				Duration = 1.2,
				From = { Eye = Vector3.new(57.4, 5, 2.4), Look = Vector3.new(52.6, 4.8, -7), Fov = 52 },
				To = { Eye = Vector3.new(57, 5, 2), Look = Vector3.new(52.6, 4.8, -7), Fov = 48 },
				Easing = "Sine",
			},
			Buys = {
				Duration = 1.2,
				From = { Eye = Vector3.new(44, 5, 0), Look = Vector3.new(52, 5, -7), Fov = 50 },
				To = { Eye = Vector3.new(45, 5, -1), Look = Vector3.new(52, 5, -7), Fov = 46 },
			},
		},
	},

	------------------------------------------------------------------------
	-- Scene 5: The Revenge (8.2s)
	------------------------------------------------------------------------
	Revenge = {
		Shots = {
			WalksBack = {
				Duration = 1.8,
				From = { Eye = Vector3.new(18, 2.2, 12), Look = Vector3.new(24, 3.5, 16), Fov = 50 },
				To = { Eye = Vector3.new(16, 2, 11), Look = Vector3.new(22, 3.5, 16), Fov = 48 },
				Easing = "Sine",
			},
			Cocks = {
				Duration = 1.2,
				From = { Eye = Vector3.new(13, 5, 21), Look = Vector3.new(17.5, 3.7, 16), Fov = 42 },
				To = { Eye = Vector3.new(13.6, 4.8, 20.4), Look = Vector3.new(17.5, 3.7, 16), Fov = 36 },
			},
			ZombiesTurn = {
				Duration = 1.2,
				From = { Eye = Vector3.new(14, 3.4, -9), Look = Vector3.new(6, 3.5, 3), Fov = 52 },
				To = { Eye = Vector3.new(13, 3.4, -8.5), Look = Vector3.new(6, 3.5, 3), Fov = 48 },
			},
			-- One slow-motion shot: each zombie reacts the moment the bullets reach it.
			Massacre = {
				Duration = 4,
				From = { Eye = Vector3.new(26, 5, -8), Look = Vector3.new(10, 5, 8), Fov = 60 },
				To = { Eye = Vector3.new(27, 4.6, -5), Look = Vector3.new(10, 5, 8), Fov = 56 },
				Easing = "Sine",
			},
		},
	},

	------------------------------------------------------------------------
	-- Scene 6: The Rescue (5.8s)
	------------------------------------------------------------------------
	Rescue = {
		Shots = {
			Approaches = {
				Duration = 1.6,
				From = { Eye = Vector3.new(2, 4.4, 24), Look = Vector3.new(0, 3, 0), Fov = 48 },
				To = { Eye = Vector3.new(2, 4.2, 17), Look = Vector3.new(0, 3, 0), Fov = 46 },
				Easing = "Sine",
			},
			Unlocks = {
				Duration = 1.2,
				From = { Eye = Vector3.new(4, 3, 8), Look = Vector3.new(0, 2.8, 3.4), Fov = 44 },
				To = { Eye = Vector3.new(3.6, 3, 7.5), Look = Vector3.new(0, 2.8, 3.4), Fov = 42 },
			},
			PandaJumps = {
				Duration = 1.8,
				From = { Eye = Vector3.new(15, 4, 6), Look = Vector3.new(0, 3, 4.5), Fov = 46 },
				To = { Eye = Vector3.new(14, 4, 6), Look = Vector3.new(0, 3.2, 6.5), Fov = 44 },
			},
			Smiles = {
				Duration = 1.6,
				-- From above, so the hero's face shows over the panda in their arms.
				From = { Eye = Vector3.new(2.2, 8.4, 16.5), Look = Vector3.new(0, 3.9, 9.8), Fov = 46 },
				To = { Eye = Vector3.new(1.6, 8.1, 15.7), Look = Vector3.new(0, 3.9, 9.8), Fov = 42 },
				Easing = "Sine",
				Direction = "Out",
			},
		},
	},

	------------------------------------------------------------------------
	-- Scene 7: The Giant (14.6s)
	------------------------------------------------------------------------
	Giant = {
		Shots = {
			Shadow = {
				Duration = 3,
				From = { Eye = Vector3.new(7, 10, -6), Look = Vector3.new(0, 2, 34), Fov = 58 },
				To = { Eye = Vector3.new(7, 10, 10), Look = Vector3.new(0, 2, 44), Fov = 54 },
				Easing = "Sine",
			},
			TurnsAround = {
				Duration = 1.8,
				From = { Eye = Vector3.new(5, 2.8, 30), Look = Vector3.new(0, 2.8, 24), Fov = 42 },
				To = { Eye = Vector3.new(4.5, 2.8, 29), Look = Vector3.new(0, 3.2, 24), Fov = 40 },
			},
			TiltUp = {
				Duration = 2.4,
				From = { Eye = Vector3.new(-3, 1.5, 28), Look = Vector3.new(6, 6, 12), Fov = 65 },
				To = { Eye = Vector3.new(-3, 1.5, 26), Look = Vector3.new(6, 58, 10), Fov = 70 },
				Easing = "Sine",
			},
			GlowingEyes = {
				Duration = 1,
				From = { Eye = Vector3.new(6, 57, 48), Look = Vector3.new(6, 56, 17), Fov = 44 },
				To = { Eye = Vector3.new(6, 57, 44), Look = Vector3.new(6, 57, 17), Fov = 34 },
				Easing = "Quad",
				Direction = "In",
			},
			Terrified = {
				Duration = 1.2,
				From = { Eye = Vector3.new(1.2, 5, 20), Look = Vector3.new(0, 4.9, 24), Fov = 38 },
				To = { Eye = Vector3.new(0.8, 5, 20.8), Look = Vector3.new(0, 4.9, 24), Fov = 32 },
				Easing = "Quad",
				Direction = "In",
			},
			ShieldsPanda = {
				Duration = 1.7,
				From = { Eye = Vector3.new(13, 5, 32), Look = Vector3.new(0, 2.6, 25.5), Fov = 50 },
				To = { Eye = Vector3.new(12.5, 5, 32), Look = Vector3.new(0, 2.6, 25.5), Fov = 48 },
			},
			Smirks = {
				Duration = 1.2,
				From = { Eye = Vector3.new(2, 3, 27), Look = Vector3.new(6, 44, 12), Fov = 58 },
				To = { Eye = Vector3.new(2, 3, 26), Look = Vector3.new(6, 48, 12), Fov = 54 },
			},
			Kick = {
				Duration = 1.2,
				From = { Eye = Vector3.new(78, 30, 30), Look = Vector3.new(3, 22, 14), Fov = 60 },
				To = { Eye = Vector3.new(74, 26, 30), Look = Vector3.new(3, 14, 18), Fov = 56 },
				Easing = "Quad",
				Direction = "In",
			},
			Flying = {
				Duration = 1.8,
				Follow = true, -- Eye and Look are offsets from the flying hero
				From = { Eye = Vector3.new(9, 3, 16), Look = Vector3.new(0, 0, 0), Fov = 60 },
				To = { Eye = Vector3.new(6, 5, 18), Look = Vector3.new(0, 0, 0), Fov = 64 },
				Easing = "Sine",
			},
		},
	},

	------------------------------------------------------------------------
	-- Scene 8: Back to Zero (6.2s), in Green Fields
	------------------------------------------------------------------------
	BackToZero = {
		Shots = {
			Crash = {
				Duration = 2.2,
				Crash = true, -- relative to Stage.CrashOrigin
				From = { Eye = Vector3.new(0, 18, 58), Look = Vector3.new(0, 3, 0), Fov = 55 },
				To = { Eye = Vector3.new(0, 18, 54), Look = Vector3.new(0, 3, 0), Fov = 54 },
				Easing = "Sine",
			},
			ZoomIn = {
				Duration = 2.4,
				Crash = true,
				From = { Eye = Vector3.new(4, 5, 18), Look = Vector3.new(0, 1, 0), Fov = 46 },
				To = { Eye = Vector3.new(2, 3.4, 9), Look = Vector3.new(0, 1, 0), Fov = 42 },
				Easing = "Sine",
			},
			WakesUp = {
				Duration = 1.6,
				Crash = true,
				From = { Eye = Vector3.new(3.5, 3, 6.5), Look = Vector3.new(0, 2.6, 0), Fov = 44 },
				To = { Eye = Vector3.new(3.2, 3, 6), Look = Vector3.new(0, 2.8, 0), Fov = 42 },
			},
		},
	},
}

-- Each shot knows its own name, for Studio review.
for _, scene in CutsceneConfig.Scenes do
	for name, shot in scene.Shots do
		shot.Name = name
	end
end

------------------------------------------------------------------------
-- The rest of the cast and props
------------------------------------------------------------------------
-- The middle of Green Fields I, where the hero lands back at the start.
CutsceneConfig.Stage.CrashOrigin = Vector3.new(-1.56, 2.14, -104.7)

-- Studio only: begin at this scene (Problem, Hero, Humiliation, Upgrade, Revenge,
-- Rescue, Giant, BackToZero). nil plays from the start.
CutsceneConfig.StartAt = nil

-- Forearms level under the panda's belly, plus whatever else the pose adds.
local function carrying(extra)
	local pose = {
		RightShoulder = { 24, 0, 0 },
		LeftShoulder = { 24, 0, 0 },
		RightElbow = { 42, 0, 0 },
		LeftElbow = { 42, 0, 0 },
	}
	for joint, angles in extra or {} do
		pose[joint] = angles
	end
	return pose
end

CutsceneConfig.Hero = {
	WalkAnimation = "rbxassetid://507777826", -- Roblox's own R15 walk
	WalkAnimationSpeed = 1,
	RunSpeed = 18,
	-- Per joint: degrees about X (+ raises an arm forward, tips the head up), Y, Z.
	-- A joint a pose doesn't name goes back to rest.
	Poses = {
		Stand = {},
		AimPistol = { RightShoulder = { 92, 0, 0 } },
		PistolUp = { RightShoulder = { 62, 0, -14 }, RightElbow = { 62, 0, 0 }, Neck = { -18, 12, 0 } },
		LooksAtBigGun = { RightShoulder = { 24, 0, 0 }, RightElbow = { 30, 0, 0 }, Neck = { 12, 0, 0 }, Waist = { 5, 0, 0 } },
		Minigun = { RightShoulder = { 84, 0, 0 }, LeftShoulder = { 86, 0, -42 }, LeftElbow = { 28, 0, 0 } },
		Crouch = { Waist = { -22, 0, 0 }, RightShoulder = { 70, 0, 0 }, Neck = { -18, 0, 0 } },
		Carry = carrying(),
		CarryHappy = carrying({ Neck = { 10, 0, 8 } }),
		CarryLookDown = carrying({ Neck = { -35, 0, 0 } }),
		Terrified = carrying({ Neck = { 28, 0, 0 }, Waist = { 8, 0, 0 } }),
		PutsDown = { RightShoulder = { 55, 0, 0 }, LeftShoulder = { 55, 0, 0 }, Waist = { -32, 0, 0 }, Neck = { -20, 0, 0 } },
		Shield = { RightShoulder = { 8, 0, 72 }, LeftShoulder = { 8, 0, -72 }, Neck = { 30, 0, 0 } },
		Sprawl = { RightShoulder = { 0, 0, 80 }, LeftShoulder = { 0, 0, -80 }, RightHip = { 0, 0, 16 }, LeftHip = { 0, 0, -16 }, Neck = { -8, 18, 0 } },
		Flail = { RightShoulder = { 30, 0, 130 }, LeftShoulder = { -20, 0, -135 }, RightHip = { 42, 0, 12 }, LeftHip = { -30, 0, -12 }, RightKnee = { -50, 0, 0 } },
		SitCry = { RightHip = { 86, 0, 8 }, LeftHip = { 86, 0, -8 }, RightShoulder = { 70, 0, -24 }, LeftShoulder = { 70, 0, 24 }, RightElbow = { 105, 0, 0 }, LeftElbow = { 105, 0, 0 }, Neck = { -16, 0, 0 }, Waist = { -8, 0, 0 } },
		SitDazed = { RightHip = { 86, 0, 8 }, LeftHip = { 86, 0, -8 }, RightShoulder = { 18, 0, 14 }, LeftShoulder = { 18, 0, -14 }, Neck = { -4, 0, 0 } },
		LookLeft = { RightHip = { 86, 0, 8 }, LeftHip = { 86, 0, -8 }, RightShoulder = { 18, 0, 14 }, LeftShoulder = { 18, 0, -14 }, Neck = { 2, 48, 0 } },
		LookRight = { RightHip = { 86, 0, 8 }, LeftHip = { 86, 0, -8 }, RightShoulder = { 18, 0, 14 }, LeftShoulder = { 18, 0, -14 }, Neck = { 2, -48, 0 } },
	},
	SitDrop = 2, -- studs lower when sitting on the ground
	SprawlTilt = 90, -- degrees onto the back
	TearOffsets = { Vector3.new(-0.25, 0.1, -0.55), Vector3.new(0.25, 0.1, -0.55) }, -- from the Head
}

CutsceneConfig.Props = {
	Pistol = { Weapon = "Pistol", Scale = 0.32 },
	Minigun = {
		Weapon = "ApocalypseMinigun",
		Scale = 1.3,
		BackOffset = CFrame.new(0, 0.2, 0.95) * CFrame.Angles(0, 0, math.rad(32)),
		Display = Vector3.new(54.75, 6, -8.05),
		DisplaySpin = 0.9, -- radians a second
		SparkleColor = Color3.fromRGB(255, 230, 130),
		SparkleRate = 18,
		GlowBrightness = 3,
		GlowRange = 16,
	},
	Shadow = {
		-- Built from the giant's own parts, laid flat on the ground head-forward.
		Transparency = 0.45,
		StartZ = -62, -- where its feet start, from Origin; they end at the giant's feet
		GroundLift = 0.08,
		ExcludeParts = { "Root", "LeftEye", "RightEye" },
	},
	Tracer = { Width = 0.1, Length = 2.5, Color = Color3.fromRGB(255, 240, 150), Seconds = 0.09 },
	MinigunBullet = { Width = 0.55, Length = 1.3, Rounded = true, Color = Color3.fromRGB(255, 190, 60), Seconds = 0.14 },
	DamageText = "-1",
	DamageTextColor = Color3.fromRGB(255, 255, 255),
	HeartColor = Color3.fromRGB(255, 110, 150),
	HeartTexture = "rbxasset://textures/particles/sparkles_main.dds",
	DustColor = Color3.fromRGB(205, 190, 165),
	DustTexture = "rbxasset://textures/particles/smoke_main.dds",
}

CutsceneConfig.Giant = {
	Model = "ZombieKing",
	Scale = 3,
	Position = Vector3.new(6, 0, 10), -- puts its kicking leg in line with the hero
	HeadParts = { "Head", "LeftEye", "RightEye", "Crown" },
	NeckY = 4.8, -- studs above the Root's centre at Normal size
	KickPart = "RightLeg",
	KickWindup = -30, -- degrees back before the kick
	KickFollow = 62, -- degrees forward at the end of it
	KickContact = 24, -- the angle where it meets the hero
	KickWindupTime = 0.35,
	KickSwingTime = 0.3,
	EyeColor = Color3.fromRGB(255, 40, 30),
	EyeLightBrightness = 8,
	EyeLightRange = 30,
	SmirkTilt = -24, -- degrees the head tips down
	SmirkRoll = 10,
}

CutsceneConfig.Timing = {
	Pistol = { Shots = 4, Gap = 0.34 },
	Darken = { Brightness = -0.28, Saturation = -0.4, Seconds = 2.6 },
	Flight = {
		Height = 340,
		Spin = Vector3.new(7, 2, 5),
		-- After the kick each goes its own way. Targets are from Origin.
		Panda = { Target = Vector3.new(300, 30, 40), Height = 130, Seconds = 1.5, Spin = Vector3.new(-5, 3, 6) },
		Gun = { Target = Vector3.new(-300, 20, -40), Height = 95, Seconds = 1.5, Spin = Vector3.new(12, 6, 9) },
	},
	Shake = { Punch = 1.2, GiantKick = 6, Crash = 4 },
	Massacre = {
		FireRate = 0.11,
		TracerStretch = 3, -- slow-motion bullets
		-- Seconds of fire on each zombie before it reacts, in this order.
		FlyerFire = 0.7,
		KnockedFire = 0.8,
		LastFire = 0.7,
		Flyer = { Target = Vector2.new(-2, -24), Height = 34, Seconds = 1.6 },
		Knocked = { Target = Vector2.new(-9, 12), Height = 4, Seconds = 0.6 },
		FallSeconds = 0.85,
	},
	PutDown = {
		DropSeconds = 0.25,
		RunSpeed = 13,
		BobHeight = 0.35,
		BobSpeed = 26,
		-- From Origin: round the hero's side, clear of the Minigun on their back.
		Path = { Vector2.new(4.8, 22.5), Vector2.new(4.8, 27), Vector2.new(0, 28.8) },
	},
	DustFadeIn = 0.12,
	DustHold = 0.35,
	DustFadeOut = 1.1,
	DustPeak = 0.08, -- transparency at its thickest
}

-- Sfx is a path under SoundService.SFX, where every cutscene sound lives (so the
-- intro's preload covers them).
CutsceneConfig.Sounds.ZombieGrowl = { Sfx = "ZombieGrowl", Volume = 0.7, Pitch = 0.65 }
CutsceneConfig.Sounds.WeakShot = { Sfx = "Firearms/Minigun/MinigunShoot", Volume = 0.18, Pitch = 2.4 }
CutsceneConfig.Sounds.CartoonPunch = { Sfx = "CartoonPunch", Volume = 0.8 }
CutsceneConfig.Sounds.SadTrombone = { Sfx = "SadTrombone", Volume = 0.7 }
CutsceneConfig.Sounds.Sparkle = { Sfx = "Sparkle", Volume = 0.7 }
CutsceneConfig.Sounds.CashRegister = { Sfx = "CashRegister", Volume = 0.7 }
CutsceneConfig.Sounds.MinigunWindup = { Sfx = "Firearms/Minigun/MinigunWindup", Volume = 0.8 }
CutsceneConfig.Sounds.MinigunFire = { Sfx = "Firearms/Minigun/MinigunShoot", Volume = 0.8, Pitch = 0.55, Looped = true }
CutsceneConfig.Sounds.Blast = { Sfx = "Explosion", Volume = 0.7 }
CutsceneConfig.Sounds.Latch = { Sfx = "CageLatch", Volume = 0.8 }
CutsceneConfig.Sounds.HappyPop = { Sfx = "Confetti", Volume = 0.7 }
CutsceneConfig.Sounds.GiantStomp = { Sfx = "Boss Stomp", Volume = 0.9 }
CutsceneConfig.Sounds.GiantPunch = { Sfx = "GiantPunch", Volume = 1 }
CutsceneConfig.Sounds.Whoosh = { Sfx = "Whoosh", Volume = 0.8 }
CutsceneConfig.Sounds.FallWhistle = { Sfx = "FallWhistle", Volume = 0.7 }
CutsceneConfig.Sounds.Crash = { Sfx = "GroundSmash", Volume = 1 }

return CutsceneConfig
