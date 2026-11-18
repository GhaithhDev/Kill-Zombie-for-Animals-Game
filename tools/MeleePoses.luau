--[[
	MeleePoses

	Builds the melee weapons' animations as KeyframeSequences in
	ServerStorage.MeleeAnimations:
	  SwordHold         the Sword's hold pose: one hand, the blade low and
	                    forward, tip up
	  SwordSlash1       a flat forehand cut from right to left, the right foot
	                    sliding in (hit at 0.12 s)
	  SwordSlash2       a backhand rising left to right, hip to shoulder (hit
	                    at 0.1 s)
	  SwordThrust       the finisher: pulled back to the hip, then a deep
	                    lunge and a straight stab, held a beat (hit at 0.2 s)
	  GreatswordSlash1  a horizontal slash from left to right, stepping in
	                    with the left foot
	  GreatswordSlash2  its mirror image, right to left, stepping in with the
	                    right foot
	  GreatswordSlash3  an overhead smash: a step into a deep lunge that drives
	                    the blade into the ground
	  GreatswordHold    the Greatsword's hold pose: one hand, upright above the
	                    right shoulder
	  KatanaHold        the Katana's hold pose: two hands, a raised guard
	  KatanaSwing1      a fast diagonal cut, upper right to lower left, sliding
	                    the right foot in
	  KatanaSwing2      a flat cut from left to right, ending back in the guard
	  KatanaSwing3      the finisher, Rising Moon Cut: a deep crouch, then the
	                    blade rips straight up from low behind the right hip
	                    to high overhead (hit at 0.18 s)
	Not synced by Rojo: run it in Edit mode (Studio's command bar, or an MCP
	execute_luau in the Edit DataModel), then publish each changed
	KeyframeSequence through Open Cloud as the group and put the new ids in
	AnimationsConfig (a rebuilt one needs a new upload).

	Each keyframe says where the sword and the feet are, not how the joints
	bend, like GunPoses (whose solver this extends to the legs):
	  Grip   the right hand's grip point (the Handle's origin; melee weapons
	         use the default Grip, so the Handle sits on the RightGripAttachment)
	  Blade  the direction the blade points
	  Hips   how the LowerTorso moves: Yaw left, Pitch forward, Roll (degrees),
	         Drop (studs down) and Shift (a Vector3). Without it the
	         LowerTorso is left to the walk.
	  Waist  how the UpperTorso turns on the hips (Yaw, Pitch, Roll). Without
	         it the UpperTorso is left to the walk.
	  Feet   { Right, Left }, each { X, Z, Yaw, Lift }: where the sole sits
	         (Lift studs above the ground) and which way the foot points.
	         Without it the legs are left to the walk.
	The arms and legs are solved with two-bone IK; the left hand holds the
	grip the weapon's LeftHand studs further down, toward the pommel, unless
	the keyframe gives LeftHand (a point the free hand goes to instead) or is
	OneHand (the left arm left to the walk). The HumanoidRootPart is never
	keyed.

	Two hands can't hold a blade pointing straight ahead with these arms: the
	left hand, LeftHand studs nearer the body, ends up inside the chest, and
	the grip can't be pushed further out of reach. So a cut aimed at a target
	in front lets go with the left hand (the Katana's swings); a swing that
	keeps both hands, like the Greatsword's, cuts across the body instead.

	A swing that keys Hips and Feet takes over the legs while it plays, so a
	player who keeps walking through it slides; the slashes are short (the
	Greatsword plays them at Speed 2), which keeps that brief.

	Which way the blade's edge faces:
	  Edge   (a keyframe's) the direction the Handle's -X side faces: the
	         Katana's cutting edge (its blade curves toward +X).
	  Swing  (a swing's) the axis the blade turns about. The edge leads the
	         cut, facing the way the blade moves (the slashes turn about the
	         vertical, the smash about the shoulders' line). The Greatsword
	         has two edges; each animation uses whichever keeps the wrists
	         least bent, the same one in every keyframe so the blade never
	         spins about its length mid-swing.

	A hold is a single keyframe at Action priority, which holds its pose until
	it's stopped (WeaponsConfig EquipAnimation); swings are Action2, above it.

	Space: the HumanoidRootPart's, +X right, +Y up, -Z forward. The printout
	gives each keyframe's worst hand and foot miss (studs short of the target,
	usually because it is out of reach) and where the blade tip is; the ground
	is at GROUND_Y, so the smash's tip should stop right at it. The torso's
	front is about 0.55 in front of the root and these hands are about 0.45
	across, so a grip point less than about 1.0 forward puts a hand inside the
	chest. Standing, these legs are straight (hip to sole is 2.0), so a wider
	stance or a step needs the Hips to Drop.

	Timing: the Sword's three swings hit at 0.12, 0.1 and 0.2 s, played at
	Speed 1, matching its HitTime { 0.12, 0.1, 0.2 }. The Greatsword's slashes connect at 0.3 s and the smash hits the
	ground at 0.45 s; WeaponsConfig plays them at Speed 2, with HitTime
	{ 0.15, 0.15, 0.225 }.
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ServerStorage = game:GetService("ServerStorage")

local CF, V = CFrame.new, Vector3.new

-- One R15 avatar's joint offsets (the rig attachments of Workspace.Rig). Each
-- limb's Base, Bend and End are its three joints (shoulder, elbow, wrist; or
-- hip, knee, ankle), each { C0 on the parent part, C1 on the child }, and
-- Effector is the point solved for on its last part: the grip attachment, or
-- the sole under the ankle. Knees bend the other way from elbows (BendsBack).
local RIG = {
	Right = {
		Base = { C0 = CF(0.916, 0.603, 0.019), C1 = CF(-0.232, 0.339, -0.075) },
		Bend = { C0 = CF(0.106, -0.239, -0.075), C1 = CF(-0.140, 0.295, 0.001) },
		End = { C0 = CF(0.068, -0.451, -0.204), C1 = CF(-0.044, 0.233, 0.124) },
		Effector = CF(-0.044, -0.042, -0.048) * CFrame.Angles(-math.pi / 2, 0, 0),
		Parts = { "RightUpperArm", "RightLowerArm", "RightHand" },
	},
	Left = {
		Base = { C0 = CF(-0.916, 0.603, 0.019), C1 = CF(0.232, 0.339, -0.075) },
		Bend = { C0 = CF(-0.107, -0.239, -0.075), C1 = CF(0.139, 0.295, 0.001) },
		End = { C0 = CF(-0.069, -0.450, -0.204), C1 = CF(0.044, 0.234, 0.124) },
		Effector = CF(0.044, -0.041, -0.048) * CFrame.Angles(-math.pi / 2, 0, 0),
		Parts = { "LeftUpperArm", "LeftLowerArm", "LeftHand" },
	},
	RightLeg = {
		Base = { C0 = CF(0.5, -0.328, -0.020), C1 = CF(0.110, 0.436, -0.010) },
		Bend = { C0 = CF(0.110, -0.523, -0.010), C1 = CF(0.080, 0.284, -0.010) },
		End = { C0 = CF(0.080, -0.285, -0.010), C1 = CF(0.080, 0.061, 0.185) },
		Effector = CF(0.080, -0.412, 0.184),
		BendsBack = true,
		Parts = { "RightUpperLeg", "RightLowerLeg", "RightFoot" },
	},
	LeftLeg = {
		Base = { C0 = CF(-0.5, -0.328, -0.020), C1 = CF(-0.110, 0.436, -0.010) },
		Bend = { C0 = CF(-0.110, -0.523, -0.010), C1 = CF(-0.080, 0.283, -0.010) },
		End = { C0 = CF(-0.080, -0.285, -0.010), C1 = CF(-0.080, 0.061, 0.184) },
		Effector = CF(-0.080, -0.412, 0.184),
		BendsBack = true,
		Parts = { "LeftUpperLeg", "LeftLowerLeg", "LeftFoot" },
	},
	Root = { C0 = CF(0, -1, 0), C1 = CF(0, -0.328, -0.020) },
	Waist = { C0 = CF(0, 0.072, -0.020), C1 = CF(0, -0.650, 0.019) },
}

-- Per weapon: studs from the grip point to the blade's tip, and from the
-- right hand's grip point down to the left hand's. A SingleEdge blade cuts
-- only with its -X side, so that side always leads a swing.
local WEAPONS = {
	Sword = { BladeTip = 4.61 }, -- one-handed: every keyframe is OneHand or gives LeftHand
	Greatsword = { BladeTip = 7.18, LeftHand = 0.72 },
	Katana = { BladeTip = 5.25, LeftHand = 0.6, SingleEdge = true },
}

local GROUND_Y = -3.0 -- the ground, for this rig's legs
local KNEE_POLES = { RightLeg = V(0.25, 0, -1), LeftLeg = V(-0.25, 0, -1) } -- knees forward, a little out

local LINEAR = Enum.PoseEasingStyle.Linear
local CUBIC = Enum.PoseEasingStyle.CubicV2
local IN = Enum.PoseEasingDirection.In
local OUT = Enum.PoseEasingDirection.Out
local IN_OUT = Enum.PoseEasingDirection.InOut

------------------------------------------------------------------------
-- Solver (from GunPoses, generalised to legs)
------------------------------------------------------------------------

local function rotation(cf: CFrame): CFrame
	return cf - cf.Position
end

-- Where a limb's effector ends up for joint transforms T, in its base part's space.
local function forward(limb: string, T: { CFrame }): CFrame
	local rig = RIG[limb]
	local upper = rig.Base.C0 * T[1] * rig.Base.C1:Inverse()
	local lower = upper * rig.Bend.C0 * T[2] * rig.Bend.C1:Inverse()
	local last = lower * rig.End.C0 * T[3] * rig.End.C1:Inverse()
	return last * rig.Effector
end

-- A rotation whose X column runs along e1, with Y toward hint.
local function frame(e1: Vector3, hint: Vector3): CFrame
	e1 = e1.Unit
	local e2 = (hint - hint:Dot(e1) * e1).Unit
	return CFrame.fromMatrix(Vector3.zero, e1, e2, e1:Cross(e2))
end

-- Base, Bend and End transforms putting the limb's effector at target (in its
-- base part's space), the bend toward pole. Also returns how far it missed.
local function solveLimb(limb: string, target: CFrame, pole: Vector3): ({ CFrame }, number)
	local rig = RIG[limb]
	local base = rig.Base.C0.Position
	local upperBone = rig.Bend.C0.Position - rig.Base.C1.Position
	local lowerBone = rig.End.C0.Position - rig.Bend.C1.Position
	local upperLength, lowerLength = upperBone.Magnitude, lowerBone.Magnitude
	local lastCF = target * rig.Effector:Inverse()
	local lastRotation = rotation(lastCF)
	local endTarget = (lastCF * rig.End.C1).Position

	local T
	for _ = 1, 6 do
		local toEnd = endTarget - base
		local along = toEnd.Unit
		local distance = math.clamp(toEnd.Magnitude, math.abs(upperLength - lowerLength) + 1e-3, upperLength + lowerLength - 1e-3)
		local cosAngle = math.clamp(
			(upperLength * upperLength + distance * distance - lowerLength * lowerLength) / (2 * upperLength * distance),
			-1,
			1
		)
		local out = (pole - pole:Dot(along) * along).Unit
		local upperDirection = along * cosAngle + out * math.sqrt(1 - cosAngle * cosAngle)
		local bend = base + upperDirection * upperLength
		local lowerDirection = (base + along * distance - bend).Unit

		-- The bend hinges about the upper part's X axis: an elbow folds one way
		-- about it, a knee the other.
		local hinge = if rig.BendsBack then lowerDirection:Cross(upperDirection) else upperDirection:Cross(lowerDirection)
		if hinge.Magnitude < 1e-3 then
			hinge = if rig.BendsBack then upperDirection:Cross(out) else out:Cross(upperDirection)
		end
		local upperRotation = frame(upperDirection, hinge) * frame(upperBone, Vector3.xAxis):Inverse()
		local lowerRotation = frame(upperRotation:VectorToObjectSpace(lowerDirection), Vector3.xAxis)
			* frame(lowerBone, Vector3.xAxis):Inverse()
		T = { upperRotation, lowerRotation, (upperRotation * lowerRotation):Inverse() * lastRotation }

		-- The bones don't run exactly through the joints; aim off by the miss.
		endTarget += target.Position - forward(limb, T).Position
	end
	return T, (forward(limb, T).Position - target.Position).Magnitude
end

------------------------------------------------------------------------
-- Poses
------------------------------------------------------------------------

local function turn(t): CFrame
	return CFrame.Angles(0, math.rad(t.Yaw or 0), 0)
		* CFrame.Angles(-math.rad(t.Pitch or 0), 0, 0)
		* CFrame.Angles(0, 0, math.rad(t.Roll or 0))
end

-- The LowerTorso's joint transform for a keyframe's Hips.
local function hipsTransform(hips): CFrame
	return CF((hips.Shift or Vector3.zero) - V(0, hips.Drop or 0, 0)) * turn(hips)
end

-- The Handle for a spec, in HumanoidRootPart space: the keyframe's Edge, or
-- else the edge leading about swing (edgeSign picks which edge).
local function handleCF(spec, swing: Vector3?, edgeSign: number): CFrame
	local blade = spec.Blade.Unit
	local x
	if spec.Edge then
		x = -(spec.Edge - spec.Edge:Dot(blade) * blade)
	else
		x = (swing or Vector3.yAxis):Cross(blade) * edgeSign
		if x.Magnitude < 1e-3 then
			x = Vector3.yAxis:Cross(blade)
		end
	end
	return CFrame.fromMatrix(spec.Grip, x.Unit, blade)
end

-- How bent the wrists are with this edge leading: the Handle's +Z is the
-- hand's +Y, which runs up the forearm with a straight wrist, and the
-- forearms come back toward the shoulders and down to the elbows.
local function wristBend(spec, swing: Vector3, edgeSign: number): number
	local handle = handleCF(spec, swing, edgeSign)
	local towardElbows = (V(0, 0.65, 0) - spec.Grip).Unit + V(0, -0.8, 0)
	return -handle.ZVector:Dot(towardElbows.Unit)
end

-- A relaxed free left hand at pos (HumanoidRootPart space): thumb forward, the
-- forearm running back up toward the shoulder.
local function freeHand(pos: Vector3): CFrame
	local z = (V(-0.916, 0.65, 0) - pos).Unit
	local y = (-Vector3.zAxis - z * (-Vector3.zAxis):Dot(z)).Unit
	return CFrame.fromMatrix(pos, y:Cross(z), y, z)
end

local function pose(spec, weapon, swing: Vector3?, edgeSign: number)
	local result = {
		Hips = if spec.Hips then hipsTransform(spec.Hips) else nil,
		Waist = if spec.Waist then turn(spec.Waist) else nil,
		Misses = {},
	}
	local lower = RIG.Root.C0 * (result.Hips or CFrame.identity) * RIG.Root.C1:Inverse()
	local torso = lower * RIG.Waist.C0 * (result.Waist or CFrame.identity) * RIG.Waist.C1:Inverse()

	local handle = handleCF(spec, swing, edgeSign)
	local miss
	result.Right, miss = solveLimb("Right", torso:Inverse() * handle, spec.RightPole or V(0.6, -1, 0.4))
	table.insert(result.Misses, miss)
	-- The sword hangs off the right hand wherever it ends up, so the left hand
	-- holds it there rather than where the right hand was aimed.
	local held = forward("Right", result.Right)
	if spec.LeftHand then
		result.Left, miss = solveLimb("Left", torso:Inverse() * freeHand(spec.LeftHand), spec.LeftPole or V(-0.6, -1, 0.4))
		table.insert(result.Misses, miss)
	elseif not spec.OneHand then
		result.Left, miss = solveLimb("Left", held * CF(0, -weapon.LeftHand, 0), spec.LeftPole or V(-0.6, -1, 0.4))
		table.insert(result.Misses, miss)
	end
	result.Tip = (torso * held):PointToWorldSpace(V(0, weapon.BladeTip, 0))

	if spec.Feet then
		for limb, foot in { RightLeg = spec.Feet.Right, LeftLeg = spec.Feet.Left } do
			local sole = CF(foot.X, GROUND_Y + (foot.Lift or 0), foot.Z) * CFrame.Angles(0, math.rad(foot.Yaw or 0), 0)
			result[limb], miss = solveLimb(limb, lower:Inverse() * sole, KNEE_POLES[limb])
			table.insert(result.Misses, miss)
		end
	end
	return result
end

------------------------------------------------------------------------
-- KeyframeSequences
------------------------------------------------------------------------

local function key(name: string, parent: Instance, cf: CFrame?, style, direction): Pose
	local p = Instance.new("Pose")
	p.Name = name
	p.Weight = if cf then 1 else 0
	p.CFrame = cf or CFrame.identity
	p.EasingStyle = style or LINEAR
	p.EasingDirection = direction or IN
	p.Parent = parent
	return p
end

-- A keyframe's easing shapes the move from it to the next keyframe.
-- s: { Name, Weapon, Frames, Swing?, Priority }
local function build(s, report): KeyframeSequence
	local weapon = WEAPONS[s.Weapon]
	local edgeSign = 1
	if s.Swing and weapon.SingleEdge then
		edgeSign = -1 -- the -X side faces the way the blade moves
	elseif s.Swing then
		-- Pick the leading edge once, by the contact keyframe (the one marked Hit).
		local contact = s.Frames[1]
		for _, f in s.Frames do
			if f.Hit then
				contact = f
			end
		end
		edgeSign = if wristBend(contact, s.Swing, 1) <= wristBend(contact, s.Swing, -1) then 1 else -1
	end

	local sequence = Instance.new("KeyframeSequence")
	sequence.Name = s.Name
	sequence.Loop = false
	sequence.Priority = s.Priority
	local worst = 0
	for _, f in s.Frames do
		local p = pose(f, weapon, s.Swing, edgeSign)
		local keyframe = Instance.new("Keyframe")
		keyframe.Time = f.Time
		local lowerTorso = key("LowerTorso", key("HumanoidRootPart", keyframe), p.Hips, f.Style, f.Direction)
		local torso = key("UpperTorso", lowerTorso, p.Waist, f.Style, f.Direction)
		for limb, parent in { Right = torso, Left = torso, RightLeg = lowerTorso, LeftLeg = lowerTorso } do
			if p[limb] then -- a limb left out is left to the walk
				for i, part in RIG[limb].Parts do
					parent = key(part, parent, p[limb][i], f.Style, f.Direction)
				end
			end
		end
		keyframe.Parent = sequence
		local frameWorst = math.max(table.unpack(p.Misses))
		worst = math.max(worst, frameWorst)
		table.insert(report, string.format("  %s t=%.2f: worst miss %.2f, tip at (%.1f, %.1f, %.1f)%s",
			s.Name, f.Time, frameWorst, p.Tip.X, p.Tip.Y, p.Tip.Z, if f.Hit then "  <- hit" else ""))
	end
	table.insert(report, string.format("%s: worst miss %.2f studs", s.Name, worst))
	return sequence
end

-- A spec mirrored left to right.
local function mirror(spec)
	local flipX = V(-1, 1, 1)
	local function flipTurn(t)
		return t and { Yaw = -(t.Yaw or 0), Pitch = t.Pitch, Roll = -(t.Roll or 0), Drop = t.Drop, Shift = t.Shift and t.Shift * flipX }
	end
	local function flipFoot(foot)
		return { X = -foot.X, Z = foot.Z, Yaw = -(foot.Yaw or 0), Lift = foot.Lift }
	end
	local copy = table.clone(spec)
	copy.Grip = spec.Grip * flipX
	copy.Blade = spec.Blade * flipX
	copy.Edge = spec.Edge and spec.Edge * flipX
	copy.Hips = flipTurn(spec.Hips)
	copy.Waist = flipTurn(spec.Waist)
	if spec.Feet then
		copy.Feet = { Right = flipFoot(spec.Feet.Left), Left = flipFoot(spec.Feet.Right) }
	end
	if spec.RightPole or spec.LeftPole then
		copy.RightPole = spec.LeftPole and spec.LeftPole * flipX
		copy.LeftPole = spec.RightPole and spec.RightPole * flipX
	end
	return copy
end

------------------------------------------------------------------------
-- Greatsword
------------------------------------------------------------------------

-- Slash 1: steps in with the left foot while cocking the sword back over the
-- left side, the hips coiled away and the weight on the back foot; the hips
-- lead the turn into the hit, driving the weight onto the front foot, and the
-- back foot pivots on its toes as the blade carries round to the right.
local STANCE1 = { Right = { X = 0.6, Z = 0.25, Yaw = -25 }, Left = { X = -0.75, Z = -0.5, Yaw = 15 } }
local SLASH1 = {
	{
		Time = 0, Hips = { Yaw = 10, Drop = 0.12 }, Waist = { Yaw = 10 },
		Feet = { Right = { X = 0.5, Z = 0.05, Yaw = -10 }, Left = { X = -0.6, Z = -0.25, Lift = 0.3 } },
		Grip = V(-0.3, -0.1, -0.7), Blade = V(-0.6, 0.45, -0.6), Style = CUBIC, Direction = OUT,
	},
	{
		Time = 0.18, Hips = { Yaw = 25, Drop = 0.3, Shift = V(0.05, 0, 0.1) }, Waist = { Yaw = 20 },
		Feet = STANCE1,
		Grip = V(-0.6, 0.35, -0.25), Blade = V(-0.6, 0.35, 0.7), Style = CUBIC, Direction = IN,
	},
	{
		Time = 0.3, Hit = true, Hips = { Yaw = -15, Drop = 0.38, Shift = V(-0.1, 0, -0.15) }, Waist = { Yaw = 5 },
		Feet = { Right = { X = 0.6, Z = 0.25, Yaw = -45 }, Left = STANCE1.Left },
		Grip = V(0.05, -0.15, -1.0), Blade = V(0.1, -0.08, -1), Style = CUBIC, Direction = OUT,
	},
	{
		Time = 0.42, Hips = { Yaw = -40, Drop = 0.32, Shift = V(-0.1, 0, -0.15) }, Waist = { Yaw = -20 },
		Feet = { Right = { X = 0.6, Z = 0.25, Yaw = -70, Lift = 0.08 }, Left = STANCE1.Left },
		Grip = V(0.55, -0.2, -0.65), Blade = V(0.9, -0.1, -0.25), Style = CUBIC, Direction = IN_OUT,
	},
	{
		Time = 0.8, Hips = { Yaw = -15, Drop = 0.15 }, Waist = { Yaw = -5 },
		Feet = { Right = { X = 0.6, Z = 0.25, Yaw = -45 }, Left = STANCE1.Left },
		Grip = V(0.45, -0.45, -0.8), Blade = V(0.5, -0.25, -0.7),
	},
}

-- Slash 2: the mirror image, from the right (where slash 1 ends) to the left,
-- stepping in with the right foot, so the combo advances foot over foot.
local SLASH2 = {}
for i, spec in SLASH1 do
	SLASH2[i] = mirror(spec)
end

-- Slash 3: raised high over the head, rising and leaning back as the front
-- foot lifts, then a step into a deep lunge that folds the body over the
-- blade until its tip hits the ground in front; it stays planted for a beat,
-- then rises.
local LUNGE = { Right = { X = 0.6, Z = 0.6, Yaw = -20 }, Left = { X = -0.6, Z = -1.1, Yaw = 10 } }
local SMASH = {
	{
		Time = 0, Hips = { Drop = 0.05 }, Waist = { Pitch = 0 },
		Feet = { Right = { X = 0.5, Z = 0.05 }, Left = { X = -0.5, Z = -0.05 } },
		Grip = V(-0.1, 0.2, -0.8), Blade = V(0, 0.8, -0.6), Style = CUBIC, Direction = OUT,
	},
	{
		Time = 0.28, Hips = { Drop = 0.1, Shift = V(0, 0, 0.12) }, Waist = { Pitch = -10 },
		Feet = { Right = { X = 0.55, Z = 0.2, Yaw = -15 }, Left = { X = -0.55, Z = -0.45, Lift = 0.4 } },
		Grip = V(-0.4, 1.1, -0.35), Blade = V(0, 0.75, 0.66),
		RightPole = V(1, -0.3, 0.3), Style = CUBIC, Direction = IN,
	},
	{
		Time = 0.45, Hit = true, Hips = { Pitch = 15, Drop = 0.7, Shift = V(0, 0, -0.25) }, Waist = { Pitch = 22 },
		Feet = LUNGE,
		Grip = V(0, -1.2, -1.5), Blade = V(0, -0.24, -0.97), Style = CUBIC, Direction = OUT,
	},
	-- planted: the sword stays where it hit while the body settles into the lunge
	{
		Time = 0.6, Hips = { Pitch = 12, Drop = 0.75, Shift = V(0, 0, -0.25) }, Waist = { Pitch = 20 },
		Feet = LUNGE,
		Grip = V(0, -1.2, -1.5), Blade = V(0, -0.24, -0.97),
	},
	{
		Time = 0.85, Hips = { Pitch = 12, Drop = 0.75, Shift = V(0, 0, -0.25) }, Waist = { Pitch = 20 },
		Feet = LUNGE,
		Grip = V(0, -1.2, -1.5), Blade = V(0, -0.24, -0.97), Style = CUBIC, Direction = IN_OUT,
	},
	{
		Time = 1.15, Hips = { Pitch = 3, Drop = 0.32, Shift = V(0, 0, -0.1) }, Waist = { Pitch = 3 },
		Feet = LUNGE,
		Grip = V(0.2, -0.3, -0.9), Blade = V(0.2, 0.2, -1),
	},
}

-- Hold: one-handed, upright above the right shoulder, leaning back, the elbow
-- out. It can't rest on the shoulder: the 2.6-wide crossguard would go
-- through the head. Upright, the guard runs front to back beside the head,
-- and the blade's flat turns toward the camera behind the player.
local GREATSWORD_HOLD = {
	{
		Time = 0, OneHand = true, Grip = V(1.3, 0.78, -0.52), Blade = V(0.11, 0.86, 0.48), Edge = V(-0.5, 0, 0.87),
		RightPole = V(1, -0.5, 0.3),
	},
}

------------------------------------------------------------------------
-- Katana
------------------------------------------------------------------------

-- The raised guard's arms (KATANA_HOLD), where both swings end.
local KATANA_GUARD = {
	Grip = V(0.15, 0.4, -1.2), Blade = V(0.32, 0.85, -0.42), Edge = V(-0.7, -0.7, 0),
	RightPole = V(1, -0.8, 0.2), LeftPole = V(-1, -0.8, 0.2),
}
local function guard(extra)
	local spec = table.clone(KATANA_GUARD)
	for k, v in extra do
		spec[k] = v
	end
	return spec
end

-- Swing 1 (HitTime 0.1): cocked two-handed up over the right shoulder, then a
-- fast one-handed diagonal cut down from upper right to lower left, the left
-- hand letting go and swinging out to the side. The right foot slides forward
-- into it and the hips turn left with the cut; it comes back to the guard.
local KATANA_STANCE = { Right = { X = 0.4, Z = -0.75, Yaw = 5 }, Left = { X = -0.45, Z = 0.3, Yaw = 15 } }
local KATANA_SWING1 = {
	{
		Time = 0, Hips = { Yaw = -15, Drop = 0.15 }, Waist = { Yaw = -10 },
		Feet = { Right = { X = 0.45, Z = -0.4, Lift = 0.2 }, Left = { X = -0.45, Z = 0.25, Yaw = 10 } },
		Grip = V(0.6, 0.75, -0.9), Blade = V(0.45, 0.85, 0.25), Style = CUBIC, Direction = IN,
	},
	{
		Time = 0.1, Hit = true, Hips = { Yaw = 15, Drop = 0.3, Shift = V(0, 0, -0.15) }, Waist = { Yaw = 10, Pitch = 8 },
		Feet = KATANA_STANCE,
		Grip = V(0, 0.05, -1.35), Blade = V(-0.2, -0.15, -1), LeftHand = V(-1.35, -0.35, 0.15), Style = CUBIC, Direction = OUT,
	},
	{
		Time = 0.17, Hips = { Yaw = 30, Drop = 0.35, Shift = V(0, 0, -0.15) }, Waist = { Yaw = 15, Pitch = 10 },
		Feet = { Right = KATANA_STANCE.Right, Left = { X = -0.45, Z = 0.3, Yaw = 25 } },
		Grip = V(-0.4, -0.35, -1.3), Blade = V(-0.8, -0.35, -0.45), LeftHand = V(-1.4, -0.15, 0.4), Style = CUBIC, Direction = IN_OUT,
	},
	guard({ Time = 0.32, Hips = { Drop = 0.15 }, Waist = {}, Feet = KATANA_STANCE }),
}

-- Swing 2 (HitTime 0.15), the finisher: cocked one-handed back over the left
-- side, then a flat cut from left to right, the right foot shuffling further
-- forward and the back foot pivoting as the hips drive through, the free left
-- hand trailing out to the side; it ends back in the guard.
local KATANA_SWING2 = {
	{
		Time = 0, Hips = { Yaw = 30, Drop = 0.2 }, Waist = { Yaw = 25 },
		Feet = { Right = { X = 0.4, Z = -0.75, Yaw = 5, Lift = 0.15 }, Left = { X = -0.45, Z = 0.3, Yaw = 20 } },
		Grip = V(-0.6, 0.35, -1.0), Blade = V(-0.75, 0.35, 0.55), LeftHand = V(-1.35, -0.3, 0), Style = CUBIC, Direction = IN,
	},
	{
		Time = 0.08, Hips = { Yaw = 15, Drop = 0.3 }, Waist = { Yaw = 25 },
		Feet = { Right = { X = 0.4, Z = -0.85 }, Left = { X = -0.45, Z = 0.3, Yaw = 25 } },
		Grip = V(-0.6, 0.1, -1.15), Blade = V(-0.95, 0, -0.3), LeftHand = V(-1.35, -0.3, 0.15), Style = LINEAR,
	},
	{
		Time = 0.15, Hit = true, Hips = { Yaw = -15, Drop = 0.38, Shift = V(0, 0, -0.1) }, Waist = { Yaw = 0 },
		Feet = { Right = { X = 0.4, Z = -0.85 }, Left = { X = -0.45, Z = 0.3, Yaw = 35, Lift = 0.05 } },
		Grip = V(0.1, 0, -1.3), Blade = V(0.15, -0.05, -1), LeftHand = V(-1.35, -0.3, 0.3), Style = CUBIC, Direction = OUT,
	},
	{
		Time = 0.27, Hips = { Yaw = -40, Drop = 0.38, Shift = V(0, 0, -0.1) }, Waist = { Yaw = -25 },
		Feet = { Right = { X = 0.4, Z = -0.85, Yaw = -5 }, Left = { X = -0.45, Z = 0.3, Yaw = 60, Lift = 0.08 } },
		Grip = V(0.7, -0.05, -0.95), Blade = V(0.95, 0.05, -0.25), LeftHand = V(-1.3, -0.1, 0.45), Style = CUBIC, Direction = IN_OUT,
	},
	guard({ Time = 0.52, Hips = { Drop = 0.2 }, Waist = {}, Feet = { Right = { X = 0.4, Z = -0.85 }, Left = { X = -0.45, Z = 0.3, Yaw = 20 } } }),
}

-- Swing 3, Rising Moon Cut (HitTime 0.18), the finisher: from the guard it
-- sinks into a deep crouch, the blade dropping low and trailing back past
-- the right hip, then rips straight up through the target as the body
-- surges upright onto the front foot, ending with the blade high overhead,
-- the free hand flung down and back; it settles back into the guard.
local KATANA_RISE_STANCE = { Right = { X = 0.45, Z = -0.95, Yaw = 5 }, Left = { X = -0.5, Z = 0.45, Yaw = 20 } }
local KATANA_SWING3 = {
	{
		Time = 0, Hips = { Drop = 0.2 }, Waist = {},
		Feet = { Right = { X = 0.4, Z = -0.85 }, Left = { X = -0.45, Z = 0.3, Yaw = 20 } },
		Grip = V(0.15, 0.4, -1.2), Blade = V(0.32, 0.85, -0.42), Edge = V(-0.7, -0.7, 0),
		RightPole = V(1, -0.8, 0.2), LeftPole = V(-1, -0.8, 0.2), Style = CUBIC, Direction = OUT,
	},
	{
		Time = 0.1, Hips = { Yaw = -20, Pitch = 12, Drop = 0.6, Shift = V(0, 0, 0.1) }, Waist = { Yaw = -15, Pitch = 18 },
		Feet = KATANA_RISE_STANCE,
		Grip = V(0.75, -0.6, -0.55), Blade = V(0.35, -0.4, 0.85), LeftHand = V(-1.0, -0.2, -0.75),
		RightPole = V(1, 0, 0.5), Style = CUBIC, Direction = IN,
	},
	{
		Time = 0.18, Hit = true, Hips = { Yaw = 5, Pitch = 0, Drop = 0.25, Shift = V(0, 0, -0.15) }, Waist = { Yaw = 5, Pitch = -5 },
		Feet = KATANA_RISE_STANCE,
		Grip = V(0.15, 0.25, -1.4), Blade = V(0.05, 0.65, -0.75), LeftHand = V(-1.3, -0.45, 0.35),
		RightPole = V(1, -0.6, 0.3), Style = CUBIC, Direction = OUT,
	},
	{
		Time = 0.3, Hips = { Yaw = 10, Pitch = -6, Drop = 0.1, Shift = V(0, 0, -0.15) }, Waist = { Yaw = 5, Pitch = -12 },
		Feet = { Right = KATANA_RISE_STANCE.Right, Left = { X = -0.5, Z = 0.45, Yaw = 20, Lift = 0.08 } },
		Grip = V(0.3, 1.1, -0.75), Blade = V(0.05, 0.95, 0.3), LeftHand = V(-1.25, -0.5, 0.5),
		RightPole = V(1, -0.2, 0.3), Style = CUBIC, Direction = IN_OUT,
	},
	guard({ Time = 0.6, Hips = { Drop = 0.2 }, Waist = {}, Feet = { Right = { X = 0.4, Z = -0.85 }, Left = { X = -0.45, Z = 0.3, Yaw = 20 } } }),
}

-- Raised guard: both hands at chest height, far enough forward to clear the
-- torso (these arms are short, so the hands sit high to reach that far), the
-- blade steep and leaning right so the camera behind the player sees it above
-- the right shoulder. The edge faces down-left: with this Grip the wrists stay
-- straight, and the curve bows out to the right, where the camera sees it.
local KATANA_HOLD = { guard({ Time = 0 }) }

------------------------------------------------------------------------
-- Sword (the starter): one hand, a three-step chain
------------------------------------------------------------------------

-- The ready stance: right foot a little ahead, where every swing ends.
local SWORD_STANCE = { Right = { X = 0.45, Z = -0.35, Yaw = 0 }, Left = { X = -0.5, Z = 0.25, Yaw = 15 } }

-- Hold: one hand, the blade low and forward, tip up toward the target.
local SWORD_HOLD = {
	{ Time = 0, OneHand = true, Grip = V(0.85, -0.3, -0.95), Blade = V(0.15, 0.5, -0.85), RightPole = V(1, -1, 0.3) },
}

-- Swing 1, Forehand Slash (HitTime 0.12): cocked back over the right side,
-- then a flat cut right to left at chest height, the right foot sliding in
-- and the free hand swinging back for balance; it carries on to the left,
-- where the backhand starts.
local SWORD_SLASH1 = {
	{
		Time = 0, Hips = { Yaw = -20, Drop = 0.12 }, Waist = { Yaw = -15 },
		Feet = { Right = { X = 0.5, Z = -0.2, Lift = 0.2 }, Left = SWORD_STANCE.Left },
		Grip = V(0.95, 0.3, -0.6), Blade = V(0.8, 0.25, 0.55), LeftHand = V(-1.2, -0.2, -0.5),
		RightPole = V(1, -0.5, 0.4), Style = CUBIC, Direction = IN,
	},
	{
		Time = 0.12, Hit = true, Hips = { Yaw = 10, Drop = 0.25, Shift = V(0, 0, -0.1) }, Waist = { Yaw = 10 },
		Feet = { Right = { X = 0.45, Z = -0.6, Yaw = 5 }, Left = { X = -0.5, Z = 0.3, Yaw = 20 } },
		Grip = V(0.15, 0.1, -1.35), Blade = V(-0.15, 0, -1), LeftHand = V(-1.3, -0.4, 0.3), Style = CUBIC, Direction = OUT,
	},
	{
		Time = 0.2, Hips = { Yaw = 30, Drop = 0.28, Shift = V(0, 0, -0.1) }, Waist = { Yaw = 20 },
		Feet = { Right = { X = 0.45, Z = -0.6, Yaw = 5 }, Left = { X = -0.5, Z = 0.3, Yaw = 30 } },
		Grip = V(-0.5, 0, -1.05), Blade = V(-0.95, -0.05, -0.25), LeftHand = V(-1.35, -0.2, 0.5), Style = CUBIC, Direction = IN_OUT,
	},
	{
		Time = 0.4, Hips = { Yaw = 15, Drop = 0.15 }, Waist = { Yaw = 10 },
		Feet = { Right = { X = 0.45, Z = -0.6 }, Left = { X = -0.5, Z = 0.3, Yaw = 20 } },
		Grip = V(-0.3, -0.25, -1.05), Blade = V(-0.7, 0.15, -0.7), LeftHand = V(-1.3, -0.35, 0.3),
	},
}

-- Swing 2, Backhand Rise (HitTime 0.1): from low on the left, where the
-- forehand ended, the torso twists back and the blade rises left to right
-- from hip to shoulder, the back foot pivoting through; it ends high on the
-- right, cocked for the thrust.
local SWORD_SLASH2 = {
	{
		Time = 0, Hips = { Yaw = 25, Drop = 0.2 }, Waist = { Yaw = 20 },
		Feet = { Right = { X = 0.45, Z = -0.6 }, Left = { X = -0.5, Z = 0.3, Yaw = 25 } },
		Grip = V(-0.5, -0.4, -0.95), Blade = V(-0.8, -0.35, -0.45), LeftHand = V(-1.3, -0.3, 0.4), Style = CUBIC, Direction = IN,
	},
	{
		Time = 0.1, Hit = true, Hips = { Yaw = 0, Drop = 0.25, Shift = V(0, 0, -0.1) }, Waist = { Yaw = -5, Pitch = 5 },
		Feet = { Right = { X = 0.45, Z = -0.7 }, Left = { X = -0.5, Z = 0.3, Yaw = 10, Lift = 0.05 } },
		Grip = V(0.15, 0.15, -1.35), Blade = V(0.2, 0.25, -1), LeftHand = V(-1.3, -0.35, 0.2), Style = CUBIC, Direction = OUT,
	},
	{
		Time = 0.18, Hips = { Yaw = -25, Drop = 0.22, Shift = V(0, 0, -0.1) }, Waist = { Yaw = -20 },
		Feet = { Right = { X = 0.45, Z = -0.7, Yaw = -10 }, Left = { X = -0.5, Z = 0.3, Yaw = -5, Lift = 0.08 } },
		Grip = V(0.75, 0.75, -0.8), Blade = V(0.75, 0.6, -0.25), LeftHand = V(-1.25, -0.4, -0.1),
		RightPole = V(1, -0.3, 0.3), Style = CUBIC, Direction = IN_OUT,
	},
	{
		Time = 0.4, Hips = { Yaw = -15, Drop = 0.15 }, Waist = { Yaw = -10 },
		Feet = { Right = { X = 0.45, Z = -0.7 }, Left = { X = -0.5, Z = 0.3 } },
		Grip = V(0.9, 0.2, -0.9), Blade = V(0.4, 0.5, -0.75), LeftHand = V(-1.2, -0.35, -0.3),
		RightPole = V(1, -0.6, 0.3),
	},
}

-- Swing 3, Lunging Thrust (HitTime 0.2), the finisher: the sword pulls back
-- to the hip while the body coils and the free hand reaches forward; then a
-- deep lunge onto the right foot drives the point straight ahead, the free
-- hand flung back. It holds the stab for a beat, then recovers to the stance.
local SWORD_LUNGE = { Right = { X = 0.5, Z = -1.1, Yaw = -5 }, Left = { X = -0.55, Z = 0.65, Yaw = 30 } }
local SWORD_STAB = {
	Hips = { Yaw = 15, Pitch = 10, Drop = 0.6, Shift = V(0, 0, -0.35) }, Waist = { Yaw = 10, Pitch = 8 },
	Feet = SWORD_LUNGE,
	Grip = V(0.3, -0.05, -1.9), Blade = V(-0.05, 0.02, -1), LeftHand = V(-1.2, -0.35, 0.6),
}
local function stab(extra)
	local spec = table.clone(SWORD_STAB)
	for k, v in extra do
		spec[k] = v
	end
	return spec
end
local SWORD_THRUST = {
	{
		Time = 0, Hips = { Yaw = -15, Drop = 0.15 }, Waist = { Yaw = -10 },
		Feet = { Right = { X = 0.45, Z = -0.7 }, Left = { X = -0.5, Z = 0.3 } },
		Grip = V(0.9, 0.2, -0.9), Blade = V(0.4, 0.5, -0.75), LeftHand = V(-1.2, -0.35, -0.3),
		RightPole = V(1, -0.6, 0.3), Style = CUBIC, Direction = OUT,
	},
	{
		Time = 0.12, Hips = { Yaw = -25, Drop = 0.22, Shift = V(0, 0, 0.15) }, Waist = { Yaw = -15 },
		Feet = { Right = { X = 0.45, Z = -0.35, Lift = 0.25 }, Left = { X = -0.5, Z = 0.35, Yaw = 20 } },
		Grip = V(1.05, -0.25, 0.05), Blade = V(0.05, 0.1, -1), LeftHand = V(-1.0, 0.0, -0.8),
		RightPole = V(0.4, -0.3, 1), Style = CUBIC, Direction = IN,
	},
	stab({ Time = 0.2, Hit = true, Style = CUBIC, Direction = OUT }),
	stab({ Time = 0.38, Hips = { Yaw = 15, Pitch = 8, Drop = 0.62, Shift = V(0, 0, -0.35) }, Style = CUBIC, Direction = IN_OUT }),
	{
		Time = 0.7, Hips = { Drop = 0.12 }, Waist = {},
		Feet = SWORD_STANCE,
		Grip = V(0.85, -0.3, -0.95), Blade = V(0.15, 0.5, -0.85), LeftHand = V(-1.2, -0.4, 0.1),
		RightPole = V(1, -1, 0.3),
	},
}

------------------------------------------------------------------------
-- Build
------------------------------------------------------------------------

local SEQUENCES = {
	{ Name = "SwordHold", Weapon = "Sword", Frames = SWORD_HOLD, Priority = Enum.AnimationPriority.Action },
	{ Name = "SwordSlash1", Weapon = "Sword", Frames = SWORD_SLASH1, Swing = Vector3.yAxis, Priority = Enum.AnimationPriority.Action2 },
	{ Name = "SwordSlash2", Weapon = "Sword", Frames = SWORD_SLASH2, Swing = V(1, -1, 0).Unit, Priority = Enum.AnimationPriority.Action2 },
	{ Name = "SwordThrust", Weapon = "Sword", Frames = SWORD_THRUST, Priority = Enum.AnimationPriority.Action2 },
	{ Name = "GreatswordSlash1", Weapon = "Greatsword", Frames = SLASH1, Swing = -Vector3.yAxis, Priority = Enum.AnimationPriority.Action2 },
	{ Name = "GreatswordSlash2", Weapon = "Greatsword", Frames = SLASH2, Swing = Vector3.yAxis, Priority = Enum.AnimationPriority.Action2 },
	{ Name = "GreatswordSlash3", Weapon = "Greatsword", Frames = SMASH, Swing = -Vector3.xAxis, Priority = Enum.AnimationPriority.Action2 },
	{ Name = "GreatswordHold", Weapon = "Greatsword", Frames = GREATSWORD_HOLD, Priority = Enum.AnimationPriority.Action },
	{ Name = "KatanaHold", Weapon = "Katana", Frames = KATANA_HOLD, Priority = Enum.AnimationPriority.Action },
	{ Name = "KatanaSwing1", Weapon = "Katana", Frames = KATANA_SWING1, Swing = V(-1, 1, 0).Unit, Priority = Enum.AnimationPriority.Action2 },
	{ Name = "KatanaSwing2", Weapon = "Katana", Frames = KATANA_SWING2, Swing = -Vector3.yAxis, Priority = Enum.AnimationPriority.Action2 },
	{ Name = "KatanaSwing3", Weapon = "Katana", Frames = KATANA_SWING3, Swing = Vector3.xAxis, Priority = Enum.AnimationPriority.Action2 },
}

local recording = ChangeHistoryService:TryBeginRecording("MeleePoses")

local folder = ServerStorage:FindFirstChild("MeleeAnimations")
if not folder then
	folder = Instance.new("Folder")
	folder.Name = "MeleeAnimations"
	folder.Parent = ServerStorage
end

local report = {}
for _, s in SEQUENCES do
	local old = folder:FindFirstChild(s.Name)
	if old then
		old:Destroy()
	end
	build(s, report).Parent = folder
end

if recording then
	ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
end
print(string.format("Ground at y %.1f\n%s", GROUND_Y, table.concat(report, "\n")))
