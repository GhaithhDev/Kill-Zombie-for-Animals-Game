--[[
	GunPoses

	Builds the guns' hold and shoot animations as KeyframeSequences in
	ServerStorage.GunAnimations (<Gun>Hold, <Gun>Shoot). Not synced by Rojo:
	run it in Edit mode (Studio's command bar, or an MCP execute_luau in the
	Edit DataModel). Rerun it after changing a gun's pose or swapping its model,
	then publish the new KeyframeSequences (right-click > Save to Roblox) and
	update their ids in AnimationsConfig.

	How it works: each pose says where the gun is, not how the joints bend.
	solveArm works out the shoulder, elbow and wrist rotations (two-bone IK on
	the R15 rig's joint offsets in RIG) that put each hand's grip attachment
	where the gun needs it, so the right hand holds the Handle and the left hand
	holds a point on the gun. Only the arms are keyed; the HumanoidRootPart,
	LowerTorso and UpperTorso poses have Weight 0, so walking still drives the
	legs and torso. A hold is a single keyframe, which holds its pose until it's
	stopped.

	Space: UpperTorso's, +X right, +Y up, -Z forward. A spec's fields:
	  Pos        where the gun's Handle sits
	  Pitch      degrees the barrel tips up (Yaw and Roll are also accepted)
	  Left       the point on the gun the left hand holds, in Handle space
	             (X right, Y along the barrel, Z toward the gun's top); nil
	             leaves the left arm unkeyed
	  LeftRot    turns the left hand at that point
	  RightPole  which way the elbows point (LeftPole for the left)

	The poses assume each gun's Grip is GRIP below (barrel along the forearm,
	top toward the thumb). Without the hold pose playing, that Grip points the
	gun at the ground.

	RIG holds one R15 avatar's joint offsets (read from Motor6D C0/C1 and the
	grip attachments in a play session). The animations store rotations only,
	so other avatars bend the same way, but the hands may land a little off on
	very different proportions. The printout's "worst hand miss" is how far a
	hand falls short of its target, in studs, usually because the target is out
	of reach. The placeholder guns are long, so the left hand holds them just
	ahead of the right hand.

	To preview without publishing: build the KeyframeSequence in a Client
	execute during play, pass it to KeyframeSequenceProvider:RegisterKeyframeSequence,
	and load the returned id on the character's Animator. Play the hold at
	Action and the shoot at Action2, as WeaponController does.
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ServerStorage = game:GetService("ServerStorage")

local CF, V = CFrame.new, Vector3.new

local RIG = {
	Right = {
		Shoulder = { C0 = CF(0.916, 0.603, 0.019), C1 = CF(-0.232, 0.339, -0.075) },
		Elbow = { C0 = CF(0.106, -0.239, -0.075), C1 = CF(-0.140, 0.295, 0.001) },
		Wrist = { C0 = CF(0.068, -0.451, -0.204), C1 = CF(-0.044, 0.233, 0.124) },
		Grip = CF(-0.044, -0.042, -0.048) * CFrame.Angles(-math.pi / 2, 0, 0),
		Parts = { "RightUpperArm", "RightLowerArm", "RightHand" },
	},
	Left = {
		Shoulder = { C0 = CF(-0.916, 0.603, 0.019), C1 = CF(0.232, 0.339, -0.075) },
		Elbow = { C0 = CF(-0.107, -0.239, -0.075), C1 = CF(0.139, 0.295, 0.001) },
		Wrist = { C0 = CF(-0.069, -0.450, -0.204), C1 = CF(0.044, 0.234, 0.124) },
		Grip = CF(0.044, -0.041, -0.048) * CFrame.Angles(-math.pi / 2, 0, 0),
		Parts = { "LeftUpperArm", "LeftLowerArm", "LeftHand" },
	},
}

-- The guns' WeaponsConfig Grip.
local GRIP = CFrame.Angles(-math.pi / 2, 0, 0)
-- A Handle with its barrel (+Y) forward and its top (+Z) up.
local FORWARD = CFrame.fromMatrix(Vector3.zero, Vector3.xAxis, -Vector3.zAxis, Vector3.yAxis)

local LINEAR = Enum.PoseEasingStyle.Linear
local CUBIC = Enum.PoseEasingStyle.CubicV2
local OUT = Enum.PoseEasingDirection.Out
local IN_OUT = Enum.PoseEasingDirection.InOut

------------------------------------------------------------------------
-- Solver
------------------------------------------------------------------------

local function rotation(cf: CFrame): CFrame
	return cf - cf.Position
end

-- Where a side's grip attachment ends up for joint transforms T.
local function forward(side: string, T: { CFrame }): CFrame
	local rig = RIG[side]
	local upper = rig.Shoulder.C0 * T[1] * rig.Shoulder.C1:Inverse()
	local lower = upper * rig.Elbow.C0 * T[2] * rig.Elbow.C1:Inverse()
	local hand = lower * rig.Wrist.C0 * T[3] * rig.Wrist.C1:Inverse()
	return hand * rig.Grip
end

-- A rotation whose X column runs along e1, with Y toward hint.
local function frame(e1: Vector3, hint: Vector3): CFrame
	e1 = e1.Unit
	local e2 = (hint - hint:Dot(e1) * e1).Unit
	return CFrame.fromMatrix(Vector3.zero, e1, e2, e1:Cross(e2))
end

-- Shoulder, elbow and wrist transforms putting the side's grip attachment at
-- gripCF, elbow toward pole. Also returns how far it missed.
local function solveArm(side: string, gripCF: CFrame, pole: Vector3): ({ CFrame }, number)
	local rig = RIG[side]
	local shoulder = rig.Shoulder.C0.Position
	local upperBone = rig.Elbow.C0.Position - rig.Shoulder.C1.Position
	local lowerBone = rig.Wrist.C0.Position - rig.Elbow.C1.Position
	local upperLength, lowerLength = upperBone.Magnitude, lowerBone.Magnitude
	local handCF = gripCF * rig.Grip:Inverse()
	local handRotation = rotation(handCF)
	local wristTarget = (handCF * rig.Wrist.C1).Position

	local T
	for _ = 1, 6 do
		local toWrist = wristTarget - shoulder
		local along = toWrist.Unit
		local distance = math.clamp(toWrist.Magnitude, math.abs(upperLength - lowerLength) + 1e-3, upperLength + lowerLength - 1e-3)
		local cosAngle = math.clamp(
			(upperLength * upperLength + distance * distance - lowerLength * lowerLength) / (2 * upperLength * distance),
			-1,
			1
		)
		local out = (pole - pole:Dot(along) * along).Unit
		local upperDirection = along * cosAngle + out * math.sqrt(1 - cosAngle * cosAngle)
		local elbow = shoulder + upperDirection * upperLength
		local lowerDirection = (shoulder + along * distance - elbow).Unit

		-- The elbow hinges about the upper arm's X axis.
		local hinge = upperDirection:Cross(lowerDirection)
		if hinge.Magnitude < 1e-3 then
			hinge = out:Cross(upperDirection)
		end
		local upperRotation = frame(upperDirection, hinge) * frame(upperBone, Vector3.xAxis):Inverse()
		local lowerRotation = frame(upperRotation:VectorToObjectSpace(lowerDirection), Vector3.xAxis)
			* frame(lowerBone, Vector3.xAxis):Inverse()
		T = { upperRotation, lowerRotation, (upperRotation * lowerRotation):Inverse() * handRotation }

		-- The bones don't run exactly through the joints; aim off by the miss.
		wristTarget += gripCF.Position - forward(side, T).Position
	end
	return T, (forward(side, T).Position - gripCF.Position).Magnitude
end

local function gunCF(spec): CFrame
	return CF(spec.Pos)
		* CFrame.Angles(0, math.rad(spec.Yaw or 0), 0)
		* CFrame.Angles(math.rad(spec.Pitch or 0), 0, 0)
		* FORWARD
		* CFrame.Angles(0, math.rad(spec.Roll or 0), 0)
end

local function pose(spec)
	local handle = gunCF(spec)
	local result = {}
	result.Right, result.RightMiss = solveArm("Right", handle * GRIP:Inverse(), spec.RightPole or V(0.6, -1, 0.4))
	if spec.Left then
		local leftCF = handle * CF(spec.Left) * (spec.LeftRot or CFrame.identity) * GRIP:Inverse()
		result.Left, result.LeftMiss = solveArm("Left", leftCF, spec.LeftPole or V(-0.6, -1, 0.4))
	end
	return result
end

local function with(spec, changes)
	local copy = table.clone(spec)
	for key, value in changes do
		copy[key] = value
	end
	return copy
end

------------------------------------------------------------------------
-- KeyframeSequences
------------------------------------------------------------------------

-- A keyframe's easing shapes the move from it to the next keyframe.
local function addArm(parent: Instance, side: string, T: { CFrame }, style, direction)
	for i, name in RIG[side].Parts do
		local p = Instance.new("Pose")
		p.Name = name
		p.Weight = 1
		p.CFrame = T[i]
		p.EasingStyle = style or LINEAR
		p.EasingDirection = direction or Enum.PoseEasingDirection.In
		p.Parent = parent
		parent = p
	end
end

local function unkeyed(name: string, parent: Instance): Pose
	local p = Instance.new("Pose")
	p.Name = name
	p.Weight = 0
	p.Parent = parent
	return p
end

-- frames: { { Time, Pose = pose(spec), Style?, Direction? } }
local function build(name: string, priority: Enum.AnimationPriority, frames): KeyframeSequence
	local sequence = Instance.new("KeyframeSequence")
	sequence.Name = name
	sequence.Loop = false
	sequence.Priority = priority
	for _, f in frames do
		local keyframe = Instance.new("Keyframe")
		keyframe.Time = f.Time
		local upper = unkeyed("UpperTorso", unkeyed("LowerTorso", unkeyed("HumanoidRootPart", keyframe)))
		addArm(upper, "Right", f.Pose.Right, f.Style, f.Direction)
		if f.Pose.Left then
			addArm(upper, "Left", f.Pose.Left, f.Style, f.Direction)
		end
		keyframe.Parent = sequence
	end
	return sequence
end

------------------------------------------------------------------------
-- The guns
------------------------------------------------------------------------

local GUNS = {}

do -- Two hands at chest height; snaps up and back.
	local hold = { Pos = V(0.15, 0.45, -1.42), Left = V(-0.3, 0, -0.08) }
	local kick = with(hold, { Pos = V(0.15, 0.53, -1.22), Pitch = 14 })
	GUNS.Pistol = {
		Hold = { { Time = 0, Pose = pose(hold) } },
		Shoot = {
			{ Time = 0, Pose = pose(hold), Style = LINEAR },
			{ Time = 0.06, Pose = pose(kick), Style = CUBIC, Direction = OUT },
			{ Time = 0.24, Pose = pose(hold) },
		},
	}
end

do -- Raised to the shoulder; pushed straight back.
	local hold = { Pos = V(0.45, 0.25, -1.2), Left = V(-0.42, 0.15, -0.1) }
	local kick = with(hold, { Pos = V(0.45, 0.31, -0.96), Pitch = 9 })
	GUNS.Rifle = {
		Hold = { { Time = 0, Pose = pose(hold) } },
		Shoot = {
			{ Time = 0, Pose = pose(hold), Style = LINEAR },
			{ Time = 0.06, Pose = pose(kick), Style = CUBIC, Direction = OUT },
			{ Time = 0.32, Pose = pose(hold) },
		},
	}
end

do -- At the hip; a big kick, then the left hand racks it.
	local hold = { Pos = V(0.5, -0.1, -1.15), Pitch = 3, Left = V(-0.45, 0.25, -0.1) }
	local kick = with(hold, { Pos = V(0.5, 0.04, -0.86), Pitch = 24 })
	local rack = with(hold, { Left = V(-0.45, -0.2, -0.1) })
	GUNS.Shotgun = {
		Hold = { { Time = 0, Pose = pose(hold) } },
		Shoot = {
			{ Time = 0, Pose = pose(hold), Style = LINEAR },
			{ Time = 0.06, Pose = pose(kick), Style = CUBIC, Direction = OUT },
			{ Time = 0.3, Pose = pose(hold), Style = CUBIC, Direction = IN_OUT },
			{ Time = 0.42, Pose = pose(rack), Style = CUBIC, Direction = IN_OUT },
			{ Time = 0.56, Pose = pose(hold) },
		},
	}
end

do -- Low at the hip, left hand on its body; shudders on every shot.
	local hold = {
		Pos = V(0.55, -0.45, -1.0),
		Pitch = 4,
		Left = V(-0.6, 0.45, 0.55),
		LeftRot = CFrame.Angles(0, math.rad(-60), 0),
	}
	local shake = with(hold, { Pos = V(0.55, -0.41, -0.92), Pitch = 7, Roll = 3 })
	GUNS.Minigun = {
		Hold = { { Time = 0, Pose = pose(hold) } },
		Shoot = {
			{ Time = 0, Pose = pose(hold), Style = LINEAR },
			{ Time = 0.03, Pose = pose(shake), Style = CUBIC, Direction = OUT },
			{ Time = 0.08, Pose = pose(hold) },
		},
	}
end

------------------------------------------------------------------------
-- Build
------------------------------------------------------------------------

local recording = ChangeHistoryService:TryBeginRecording("Build gun animations")
local folder = ServerStorage:FindFirstChild("GunAnimations")
if folder then
	folder:Destroy()
end
folder = Instance.new("Folder")
folder.Name = "GunAnimations"

local report = {}
for _, gun in { "Pistol", "Rifle", "Shotgun", "Minigun" } do
	build(gun .. "Hold", Enum.AnimationPriority.Action, GUNS[gun].Hold).Parent = folder
	build(gun .. "Shoot", Enum.AnimationPriority.Action2, GUNS[gun].Shoot).Parent = folder
	local worst = 0
	for _, f in GUNS[gun].Shoot do
		worst = math.max(worst, f.Pose.RightMiss, f.Pose.LeftMiss or 0)
	end
	table.insert(report, string.format("%s: worst hand miss %.2f studs", gun, worst))
end
folder.Parent = ServerStorage

if recording then
	ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
end
print(table.concat(report, "\n"))
return table.concat(report, "\n")
