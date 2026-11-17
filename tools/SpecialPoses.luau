--[[
	SpecialPoses

	The player's animations for the weapons' special attacks
	(SpecialAttacksConfig), built by PlayerPoses: run this file with
	PlayerPoses.luau pasted in front of it, one chunk, in the Edit DataModel.
	It builds into ReplicatedStorage.Shared.Assets.KeyframeSequences.Specials,
	where an AnimationsConfig value "kfs:Specials/<Name>" previews them in
	Studio playtests; once published, the sources move to ServerStorage.

	Each is timed to its special's config: change both together.
	  SpecialWhirlwind    Sword. Coils, flings the blade out to the right as
	                      the code spins the root (SpinTime 0.4, HitAt 0.2)
	  SpecialPhantomDash  Katana. A low draw stance, the dash's cut lands in a
	                      deep lunge (DashTime 0.16), held to 0.47, then a
	                      flick of the blade peaking at 0.53 as the cut shows
	                      (CutDelay 0.35, at 0.51), the guard
	  SpecialEarthsplitter Greatsword. Crouches, tucks the legs and raises the
	                      blade overhead in the air, slams it into the ground
	                      at AirTime (0.55), holds, rises
	  SpecialFanTheHammer Pistol. Arm out, the left hand fanning the hammer
	                      on each of Shots (6) ShotInterval (0.08) apart
	  SpecialBulletHose   Submachine Gun. Tips the gun up and slaps the
	                      magazine (arms and waist only, so it walks)
	  SpecialRailshot     Rifle. Drops into a kneeling aim through ChargeTime
	                      (0.6), a huge kick on the shot, settles, stands
	  SpecialDragonsBreath Shotgun. Braced at the hip, the blast throws the
	                      gun up and the body back, racks it
	  SpecialFlashFreeze  Freeze Gun. Raises it to the sky, drives it down at
	                      the ground at HitAt (0.15) in a deep crouch
	  SpecialClusterBarrage Grenade Launcher. Tipped up to lob, a kick per
	                      grenade (5, 0.09 apart)
	  SpecialRingOfFire   Flamethrower. Sweeps it low round from left to
	                      right, laying the ring
	  SpecialGrandHaul    Harpoon Gun. Braced aim and shot; the catch tugs it
	                      forward (0.34, the harpoon's flight) and it heaves
	                      back, yanking the gun up
	  SpecialMissileSwarm Rocket Launcher. On the shoulder, tipped up, a kick
	                      per rocket (6, 0.1 apart)
	  SpecialSweepingBeam Laser Rifle. A wide braced stance through the sweep
	                      (SweepTime 1.5), the gun trembling, then stands
	  SpecialStormField   Tesla Gun. Raises it to the sky to call the storm
	  SpecialSingularity  Plasma Cannon. Braced; the orb's shot shoves the
	                      body back
	  SpecialArmageddon   Apocalypse Minigun. Plants and fires up at the sky,
	                      three kicks
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- The guns' WeaponsConfig Grip (barrel along the forearm).
local GUN_GRIP = CFrame.Angles(-math.pi / 2, 0, 0)

-- Bladed weapons: studs from the grip to the tip, and down the handle to
-- the left hand. Guns: their Grip and the hold class the left hand follows
-- (GunPoses' holds: the point on the gun the left hand holds).
local HOLDS = {
	Pistol = { Left = V(-0.3, 0, -0.08) },
	Rifle = { Left = V(-0.42, 0.15, -0.1) },
	Shotgun = { Left = V(-0.45, 0.25, -0.1) },
	Minigun = { Left = V(-0.6, 0.45, 0.55), LeftRot = CFrame.Angles(0, math.rad(-60), 0) },
}
local WEAPONS = {
	Sword = { BladeTip = 4.6, LeftHand = 0.5 },
	Katana = { BladeTip = 5.25, LeftHand = 0.6, SingleEdge = true },
	Greatsword = { BladeTip = 7.18, LeftHand = 0.72 },
	Pistol = { Grip = GUN_GRIP, Hold = HOLDS.Pistol, Length = 1.9 },
	Rifle = { Grip = GUN_GRIP, Hold = HOLDS.Rifle, Length = 3 },
	Shotgun = { Grip = GUN_GRIP, Hold = HOLDS.Shotgun, Length = 3 },
	Minigun = { Grip = GUN_GRIP, Hold = HOLDS.Minigun, Length = 3 },
}

-- The guns' hold poses (GunPoses), where each special starts and ends.
local PISTOL = { Pos = V(0.15, 0.45, -1.42) }
local RIFLE = { Pos = V(0.45, 0.25, -1.2) }
local SHOTGUN = { Pos = V(0.5, -0.1, -1.15), Pitch = 3 }
local MINIGUN = { Pos = V(0.55, -0.45, -1.0), Pitch = 4 }

-- Standing feet, and a few stances.
local STAND = { Right = { X = 0.5, Z = 0.05 }, Left = { X = -0.5, Z = -0.05 } }
local WIDE = { Right = { X = 0.75, Z = 0.1, Yaw = -20 }, Left = { X = -0.75, Z = -0.1, Yaw = 20 } }
local BRACE = { Right = { X = 0.6, Z = 0.45, Yaw = -20 }, Left = { X = -0.55, Z = -0.5, Yaw = 12 } }
local BIG_BRACE = { Right = { X = 0.8, Z = 0.35, Yaw = -25 }, Left = { X = -0.75, Z = -0.45, Yaw = 15 } }

-- A gun keyframe: `gun` (a hold, changed by `changes`) at `time`.
local function gunAt(time: number, gun, changes, extra)
	local frame = with({ Time = time, Gun = with(gun, changes or {}) }, extra or {})
	return frame
end

------------------------------------------------------------------------
-- Melee
------------------------------------------------------------------------

-- Whirlwind: coils with the blade cocked across the left side, flings it out
-- flat to the right as the spin starts and holds it there through the turn,
-- then settles.
local WHIRL_OUT = {
	Hips = { Yaw = -10, Drop = 0.4 }, Waist = { Yaw = -15 }, Feet = WIDE,
	Grip = V(1.3, 0.1, -0.45), Blade = V(1, 0.05, -0.15), LeftHand = V(-1.5, 0.15, 0.15),
}
local WHIRLWIND = {
	{
		Time = 0, Hips = { Yaw = 30, Drop = 0.35 }, Waist = { Yaw = 25 }, Feet = WIDE,
		Grip = V(-0.6, 0.15, -0.7), Blade = V(-0.75, 0.25, 0.6), LeftHand = V(-1.2, -0.2, 0.3),
		Style = CUBIC, Direction = OUT,
	},
	with(WHIRL_OUT, { Time = 0.1, Hit = true }),
	with(WHIRL_OUT, { Time = 0.4, Style = CUBIC, Direction = IN_OUT }),
	{
		Time = 0.65, Hips = { Drop = 0.1 }, Waist = {}, Feet = STAND, OneHand = true,
		Grip = V(0.45, -0.45, -0.8), Blade = V(0.5, -0.25, -0.7),
	},
}

-- Phantom Dash: a low draw stance, the hilt at the left hip and the left
-- hand on the sheath; the draw-cut sweeps right as the dash carries the
-- body into a deep lunge, frozen there until the cut appears, a flick of
-- the blade, then the guard.
local DASH_LUNGE = {
	Hips = { Yaw = -20, Pitch = 15, Drop = 0.6, Shift = V(0, 0, -0.2) }, Waist = { Yaw = -25, Pitch = 12 },
	Feet = { Right = { X = 0.5, Z = -1.1, Yaw = -10 }, Left = { X = -0.55, Z = 0.9, Yaw = 30, Lift = 0.15 } },
	Grip = V(1.15, 0.05, -0.85), Blade = V(0.95, 0.1, 0.25), LeftHand = V(-1.3, -0.3, 0.4),
}
local PHANTOM_DASH = {
	{
		Time = 0, Hips = { Yaw = 20, Pitch = 10, Drop = 0.4 }, Waist = { Yaw = 20, Pitch = 10 },
		Feet = { Right = { X = 0.45, Z = -0.6 }, Left = { X = -0.5, Z = 0.55, Yaw = 25 } },
		Grip = V(-0.2, -0.45, -0.8), Blade = V(-0.3, -0.2, 1), LeftHand = V(-0.65, -0.6, -0.35),
		Style = CUBIC, Direction = IN,
	},
	with(DASH_LUNGE, { Time = 0.16, Hit = true, Style = LINEAR }),
	with(DASH_LUNGE, { Time = 0.47, Style = CUBIC, Direction = OUT }),
	{
		Time = 0.53, Marker = "Cut", Hips = { Yaw = -15, Pitch = 10, Drop = 0.5, Shift = V(0, 0, -0.2) },
		Waist = { Yaw = -20, Pitch = 8 }, Feet = DASH_LUNGE.Feet,
		Grip = V(0.95, -0.4, -0.8), Blade = V(0.6, -0.6, -0.5), LeftHand = V(-1.3, -0.3, 0.4),
		Style = CUBIC, Direction = IN_OUT,
	},
	{
		Time = 0.85, Hips = { Drop = 0.15 }, Waist = {},
		Feet = { Right = { X = 0.4, Z = -0.6 }, Left = { X = -0.45, Z = 0.3, Yaw = 15 } },
		Grip = V(0.15, 0.4, -1.2), Blade = V(0.32, 0.85, -0.42), Edge = V(-0.7, -0.7, 0),
		RightPole = V(1, -0.8, 0.2), LeftPole = V(-1, -0.8, 0.2),
	},
}

-- Earthsplitter: crouches to spring, the blade low behind; tucks the legs
-- and raises the blade high overhead through the air; slams it into the
-- ground in a deep lunge as it lands (AirTime), holds, rises.
local SLAM = {
	Hips = { Pitch = 15, Drop = 0.7, Shift = V(0, 0, -0.25) }, Waist = { Pitch = 22 },
	Feet = { Right = { X = 0.6, Z = 0.6, Yaw = -20 }, Left = { X = -0.6, Z = -1.1, Yaw = 10 } },
	Grip = V(0, -1.2, -1.5), Blade = V(0, -0.24, -0.97),
}
local AIRBORNE = {
	Hips = { Drop = 0.1, Pitch = -5 }, Waist = { Pitch = -12 },
	Feet = { Right = { X = 0.45, Z = -0.45, Lift = 0.9 }, Left = { X = -0.45, Z = 0.35, Lift = 0.7 } },
	Grip = V(-0.4, 1.15, -0.3), Blade = V(0, 0.7, 0.7), RightPole = V(1, -0.3, 0.3),
}
local EARTHSPLITTER = {
	{
		Time = 0, Hips = { Pitch = 12, Drop = 0.6 }, Waist = { Pitch = 10 },
		Feet = { Right = { X = 0.6, Z = 0.05, Yaw = -10 }, Left = { X = -0.6, Z = -0.05, Yaw = 10 } },
		Grip = V(0.65, -0.55, -0.45), Blade = V(0.4, -0.35, 0.85), Style = CUBIC, Direction = OUT,
	},
	with(AIRBORNE, { Time = 0.15, Style = LINEAR }),
	with(AIRBORNE, { Time = 0.42, Waist = { Pitch = -16 }, Style = CUBIC, Direction = IN }),
	with(SLAM, { Time = 0.55, Hit = true, Marker = "Slam", Style = CUBIC, Direction = OUT }),
	with(SLAM, { Time = 0.85, Style = CUBIC, Direction = IN_OUT }),
	{
		Time = 1.15, Hips = { Pitch = 3, Drop = 0.32, Shift = V(0, 0, -0.1) }, Waist = { Pitch = 3 },
		Feet = SLAM.Feet, Grip = V(0.2, -0.3, -0.9), Blade = V(0.2, 0.2, -1),
	},
}

------------------------------------------------------------------------
-- Guns
------------------------------------------------------------------------

-- Fan the Hammer: the arm straight out, sideways on; the left hand comes
-- down over the hammer on every shot as the gun kicks.
local FAN_AIM = { Pos = V(0.3, 0.5, -1.6) }
local FAN_UP = V(0.05, 1.05, -1.3) -- the left hand raised to fan
local FAN_HIT = V(0.2, 0.75, -1.45) -- coming down on the hammer
local FAN_THE_HAMMER = {
	gunAt(0, FAN_AIM, nil, { LeftHand = FAN_UP, Waist = { Yaw = -15 }, Style = CUBIC, Direction = OUT }),
}
-- Each shot (ShotInterval 0.08 apart, the first at 0): the kick peaks KICK_AT
-- after it and the hand is back up RECOVER_AT after it.
local KICK_AT, RECOVER_AT = 0.025, 0.06
for shot = 0, 5 do
	local t = 0.08 * shot
	table.insert(FAN_THE_HAMMER, gunAt(t + KICK_AT, FAN_AIM, { Pitch = 14, Pos = V(0.3, 0.56, -1.48) }, {
		LeftHand = FAN_HIT, Waist = { Yaw = -15 }, Style = CUBIC, Direction = OUT,
	}))
	table.insert(FAN_THE_HAMMER, gunAt(t + RECOVER_AT, FAN_AIM, nil, { LeftHand = FAN_UP, Waist = { Yaw = -15 } }))
end
table.insert(FAN_THE_HAMMER, gunAt(0.75, PISTOL, nil, { Waist = {} }))

-- Bullet Hose: tips the gun up, slaps the magazine, snaps back to aim.
local BULLET_HOSE = {
	gunAt(0, RIFLE, nil, { Waist = {}, Style = CUBIC, Direction = OUT }),
	gunAt(0.14, RIFLE, { Pos = V(0.35, 0.55, -0.95), Pitch = 55 }, {
		Left = V(-0.1, 0.2, -0.4), Waist = { Pitch = -6 }, Style = CUBIC, Direction = IN,
	}),
	gunAt(0.24, RIFLE, { Pos = V(0.35, 0.6, -0.95), Pitch = 58 }, {
		Left = V(-0.1, 0.15, -0.25), Waist = { Pitch = -6 }, Style = CUBIC, Direction = OUT,
	}),
	gunAt(0.42, RIFLE, { Pos = V(0.45, 0.2, -1.3), Pitch = -3 }, { Waist = { Pitch = 6 } }),
	gunAt(0.6, RIFLE, nil, { Waist = {} }),
}

-- Railshot: drops into a kneeling aim, the rifle at the eye, through the
-- charge; the shot kicks it up and shoves the body back; settles, stands.
local KNEEL = {
	Hips = { Drop = 0.85, Shift = V(0, 0, 0.1) }, Waist = { Pitch = 6 },
	Feet = { Right = { X = 0.45, Z = 0.8, Yaw = -10 }, Left = { X = -0.45, Z = -0.7, Yaw = 10 } },
}
local RAIL_AIM = { Pos = V(0.35, 0.55, -1.15), Pitch = 2 }
local RAILSHOT = {
	gunAt(0, RIFLE, nil, { Hips = { Drop = 0.05 }, Waist = {}, Feet = STAND, Style = CUBIC, Direction = OUT }),
	gunAt(0.25, RAIL_AIM, nil, KNEEL),
	gunAt(0.6, RAIL_AIM, nil, with(KNEEL, { Marker = "Fire", Style = CUBIC, Direction = OUT })),
	gunAt(0.66, RAIL_AIM, { Pos = V(0.35, 0.72, -0.72), Pitch = 24 }, with(KNEEL, {
		Hips = { Drop = 0.8, Shift = V(0, 0, 0.35) }, Waist = { Pitch = -12 }, Style = CUBIC, Direction = IN_OUT,
	})),
	gunAt(0.95, RAIL_AIM, nil, KNEEL),
	gunAt(1.3, RIFLE, nil, { Hips = { Drop = 0.05 }, Waist = {}, Feet = STAND }),
}

-- Dragon's Breath: braced at the hip and thrust forward; the blast throws
-- the gun up and the body back; it comes down and racks the pump.
local BREATH_AIM = { Pos = V(0.45, -0.05, -1.3), Pitch = 4 }
local DRAGONS_BREATH = {
	gunAt(0, BREATH_AIM, nil, { Hips = { Drop = 0.35 }, Waist = { Pitch = 6 }, Feet = BRACE, Style = CUBIC, Direction = OUT }),
	gunAt(0.06, BREATH_AIM, { Pos = V(0.5, 0.25, -0.75), Pitch = 38 }, {
		Hips = { Drop = 0.3, Shift = V(0, 0, 0.35) }, Waist = { Pitch = -14 }, Feet = BRACE, Style = CUBIC, Direction = IN_OUT,
	}),
	gunAt(0.32, BREATH_AIM, nil, { Hips = { Drop = 0.3 }, Waist = {}, Feet = BRACE, Style = CUBIC, Direction = IN_OUT }),
	gunAt(0.45, BREATH_AIM, nil, { Left = V(-0.45, -0.2, -0.1), Hips = { Drop = 0.3 }, Waist = {}, Feet = BRACE }),
	gunAt(0.8, SHOTGUN, nil, { Hips = { Drop = 0.05 }, Waist = {}, Feet = STAND }),
}

-- Flash Freeze: raises it to the sky, then drives it down at the ground in a
-- deep crouch as the nova bursts (HitAt), holds, rises.
local FREEZE_DOWN = {
	Hips = { Drop = 0.65, Pitch = 18 }, Waist = { Pitch = 15 }, Feet = WIDE,
}
local FLASH_FREEZE = {
	gunAt(0, RIFLE, { Pos = V(0.4, 0.95, -0.7), Pitch = 70 }, {
		Hips = { Drop = 0.1 }, Waist = { Pitch = -8 }, Feet = STAND, Style = CUBIC, Direction = IN,
	}),
	gunAt(0.15, RIFLE, { Pos = V(0.3, -0.3, -1.2), Pitch = -55 }, with(FREEZE_DOWN, { Marker = "Burst", Style = CUBIC, Direction = OUT })),
	gunAt(0.42, RIFLE, { Pos = V(0.3, -0.3, -1.2), Pitch = -55 }, with(FREEZE_DOWN, { Style = CUBIC, Direction = IN_OUT })),
	gunAt(0.75, RIFLE, nil, { Hips = { Drop = 0.05 }, Waist = {}, Feet = STAND }),
}

-- Cluster Barrage: tipped up to lob, a kick per grenade.
local LOB = { Pos = V(0.45, 0.4, -1.1), Pitch = 35 }
local CLUSTER_BARRAGE = { gunAt(0, LOB, nil, { Waist = { Pitch = -8 }, Style = CUBIC, Direction = OUT }) }
for shot = 0, 4 do
	local t = 0.09 * shot
	table.insert(CLUSTER_BARRAGE, gunAt(t + KICK_AT, LOB, { Pitch = 45, Pos = V(0.45, 0.45, -0.95) }, {
		Waist = { Pitch = -10 }, Style = CUBIC, Direction = OUT,
	}))
	table.insert(CLUSTER_BARRAGE, gunAt(t + RECOVER_AT + 0.01, LOB, nil, { Waist = { Pitch = -8 } }))
end
table.insert(CLUSTER_BARRAGE, gunAt(0.75, RIFLE, nil, { Waist = {} }))

-- Ring of Fire: the gun low and pointed down, swept round from the left to
-- the right, laying the ring.
local SWEEP_LOW = { Pos = V(0.4, 0, -1.2), Pitch = -22 }
local RING_OF_FIRE = {
	gunAt(0, SWEEP_LOW, nil, { Waist = { Yaw = 65, Pitch = 8 }, Style = CUBIC, Direction = IN_OUT }),
	gunAt(0.5, SWEEP_LOW, nil, { Waist = { Yaw = -65, Pitch = 8 }, Style = CUBIC, Direction = IN_OUT }),
	gunAt(0.75, RIFLE, nil, { Waist = {} }),
}

-- Grand Haul: braced aim and the shot; the catch tugs the gun forward (the
-- harpoon's flight, 0.34) and it heaves back, yanking the gun up, holds,
-- stands.
local HAUL_AIM = { Pos = V(0.45, 0.3, -1.25) }
local HEAVE = {
	Hips = { Drop = 0.45, Pitch = -8, Shift = V(0, 0, 0.35) }, Waist = { Pitch = -18, Yaw = 15 },
	Feet = { Right = { X = 0.55, Z = 0.75, Yaw = -25 }, Left = { X = -0.5, Z = -0.4, Yaw = 10 } },
}
local GRAND_HAUL = {
	gunAt(0, HAUL_AIM, nil, { Hips = { Drop = 0.3 }, Waist = { Pitch = 8 }, Feet = BRACE, Style = CUBIC, Direction = OUT }),
	gunAt(0.06, HAUL_AIM, { Pos = V(0.45, 0.38, -1.05), Pitch = 10 }, { Hips = { Drop = 0.3 }, Waist = { Pitch = 4 }, Feet = BRACE }),
	gunAt(0.34, HAUL_AIM, { Pos = V(0.45, 0.15, -1.45), Pitch = -6 }, {
		Marker = "Catch", Hips = { Drop = 0.3, Shift = V(0, 0, -0.15) }, Waist = { Pitch = 16 }, Feet = BRACE, Style = CUBIC, Direction = OUT,
	}),
	gunAt(0.52, HAUL_AIM, { Pos = V(0.5, 0.75, -0.6), Pitch = 40 }, with(HEAVE, { Style = CUBIC, Direction = IN_OUT })),
	gunAt(0.8, HAUL_AIM, { Pos = V(0.5, 0.75, -0.6), Pitch = 40 }, HEAVE),
	gunAt(1.1, RIFLE, nil, { Hips = { Drop = 0.05 }, Waist = {}, Feet = STAND }),
}

-- Missile Swarm: on the shoulder, tipped up, a kick per rocket.
local SHOULDER_UP = { Pos = V(0.5, 0.45, -0.9), Pitch = 25 }
local MISSILE_SWARM = { gunAt(0, SHOULDER_UP, nil, { Waist = { Pitch = -5 }, Style = CUBIC, Direction = OUT }) }
for shot = 0, 5 do
	local t = 0.1 * shot
	table.insert(MISSILE_SWARM, gunAt(t + KICK_AT, SHOULDER_UP, { Pitch = 32, Pos = V(0.5, 0.5, -0.72) }, {
		Waist = { Pitch = -9 }, Style = CUBIC, Direction = OUT,
	}))
	table.insert(MISSILE_SWARM, gunAt(t + RECOVER_AT + 0.02, SHOULDER_UP, nil, { Waist = { Pitch = -5 } }))
end
table.insert(MISSILE_SWARM, gunAt(0.85, RIFLE, nil, { Waist = {} }))

-- Sweeping Beam: a wide braced stance, the gun shouldered and trembling
-- through the sweep (the code turns the body), then stands.
local BEAM_AIM = { Pos = V(0.4, 0.3, -1.25) }
local BEAM_BRACE = { Hips = { Drop = 0.4 }, Waist = { Pitch = 6 }, Feet = BIG_BRACE }
local SWEEPING_BEAM = {
	gunAt(0, RIFLE, nil, { Hips = { Drop = 0.05 }, Waist = {}, Feet = STAND, Style = CUBIC, Direction = OUT }),
	gunAt(0.15, BEAM_AIM, nil, BEAM_BRACE),
}
for i = 1, 5 do
	local side = if i % 2 == 0 then 1 else -1
	table.insert(SWEEPING_BEAM, gunAt(0.15 + 0.27 * i, BEAM_AIM, { Roll = 3 * side, Pos = BEAM_AIM.Pos + V(0, 0.03 * side, 0.04) }, BEAM_BRACE))
end
table.insert(SWEEPING_BEAM, gunAt(1.5, BEAM_AIM, nil, with(BEAM_BRACE, { Style = CUBIC, Direction = IN_OUT })))
table.insert(SWEEPING_BEAM, gunAt(1.8, RIFLE, nil, { Hips = { Drop = 0.05 }, Waist = {}, Feet = STAND }))

-- Storm Field: raised to the sky to call the storm, trembling, then down.
local SKY = { Pos = V(0.75, 1.25, -0.75), Pitch = 75, Yaw = -10 }
local STORM_FIELD = {
	gunAt(0, RIFLE, nil, { Waist = {}, Style = CUBIC, Direction = OUT }),
	gunAt(0.18, SKY, nil, { Waist = { Pitch = -12 } }),
	gunAt(0.3, SKY, { Roll = 4, Pos = SKY.Pos + V(0, 0.05, 0) }, { Waist = { Pitch = -12 } }),
	gunAt(0.42, SKY, { Roll = -4 }, { Waist = { Pitch = -12 } }),
	gunAt(0.55, SKY, nil, { Waist = { Pitch = -12 }, Style = CUBIC, Direction = IN_OUT }),
	gunAt(0.8, RIFLE, nil, { Waist = {} }),
}

-- Singularity: braced; the orb's shot shoves the body back; it recovers.
local PLASMA_AIM = { Pos = V(0.45, 0.2, -1.35) }
local SINGULARITY = {
	gunAt(0, PLASMA_AIM, nil, { Hips = { Drop = 0.3 }, Waist = { Pitch = 6 }, Feet = BRACE, Style = CUBIC, Direction = OUT }),
	gunAt(0.06, PLASMA_AIM, { Pos = V(0.45, 0.45, -0.7), Pitch = 25 }, {
		Hips = { Drop = 0.3, Shift = V(0, 0, 0.3) }, Waist = { Pitch = -15 }, Feet = BRACE, Style = CUBIC, Direction = IN_OUT,
	}),
	gunAt(0.45, PLASMA_AIM, nil, { Hips = { Drop = 0.3 }, Waist = {}, Feet = BRACE, Style = CUBIC, Direction = IN_OUT }),
	gunAt(0.7, RIFLE, nil, { Hips = { Drop = 0.05 }, Waist = {}, Feet = STAND }),
}

-- Armageddon: plants and fires up at the sky, three kicks.
local SKYWARD = { Pos = V(0.8, -0.05, -0.7), Pitch = 65, Yaw = -12 }
local SKY_PLANT = { Hips = { Drop = 0.3 }, Waist = { Pitch = -15 }, Feet = WIDE }
local ARMAGEDDON = {
	gunAt(0, MINIGUN, nil, { Hips = { Drop = 0.05 }, Waist = {}, Feet = STAND, Style = CUBIC, Direction = OUT }),
	gunAt(0.15, SKYWARD, nil, SKY_PLANT),
}
for shot = 0, 2 do
	local t = 0.2 + 0.12 * shot
	table.insert(ARMAGEDDON, gunAt(t, SKYWARD, { Pitch = 72, Pos = SKYWARD.Pos + V(0, 0.05, 0.15) }, with(SKY_PLANT, { Style = CUBIC, Direction = OUT })))
	table.insert(ARMAGEDDON, gunAt(t + 0.07, SKYWARD, nil, SKY_PLANT))
end
table.insert(ARMAGEDDON, gunAt(0.85, MINIGUN, nil, { Hips = { Drop = 0.05 }, Waist = {}, Feet = STAND }))

------------------------------------------------------------------------
-- Build
------------------------------------------------------------------------

return buildPlayerPoses({
	Label = "SpecialPoses",
	Root = ReplicatedStorage.Shared.Assets,
	Path = { "KeyframeSequences", "Specials" },
	Weapons = WEAPONS,
	Sequences = {
		{ Name = "SpecialWhirlwind", Weapon = "Sword", Frames = WHIRLWIND, Swing = Vector3.yAxis },
		{ Name = "SpecialPhantomDash", Weapon = "Katana", Frames = PHANTOM_DASH, Swing = -Vector3.yAxis },
		{ Name = "SpecialEarthsplitter", Weapon = "Greatsword", Frames = EARTHSPLITTER, Swing = -Vector3.xAxis },
		{ Name = "SpecialFanTheHammer", Weapon = "Pistol", Frames = FAN_THE_HAMMER },
		{ Name = "SpecialBulletHose", Weapon = "Rifle", Frames = BULLET_HOSE },
		{ Name = "SpecialRailshot", Weapon = "Rifle", Frames = RAILSHOT },
		{ Name = "SpecialDragonsBreath", Weapon = "Shotgun", Frames = DRAGONS_BREATH },
		{ Name = "SpecialFlashFreeze", Weapon = "Rifle", Frames = FLASH_FREEZE },
		{ Name = "SpecialClusterBarrage", Weapon = "Rifle", Frames = CLUSTER_BARRAGE },
		{ Name = "SpecialRingOfFire", Weapon = "Rifle", Frames = RING_OF_FIRE },
		{ Name = "SpecialGrandHaul", Weapon = "Rifle", Frames = GRAND_HAUL },
		{ Name = "SpecialMissileSwarm", Weapon = "Rifle", Frames = MISSILE_SWARM },
		{ Name = "SpecialSweepingBeam", Weapon = "Rifle", Frames = SWEEPING_BEAM },
		{ Name = "SpecialStormField", Weapon = "Rifle", Frames = STORM_FIELD },
		{ Name = "SpecialSingularity", Weapon = "Rifle", Frames = SINGULARITY },
		{ Name = "SpecialArmageddon", Weapon = "Minigun", Frames = ARMAGEDDON },
	},
})
