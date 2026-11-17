--[[
	PlayerPoses

	Builds player (R15) animations as KeyframeSequences from where the weapon,
	hips and feet go, for the per-feature tools (SpecialPoses.luau). Not
	synced by Rojo, and Studio's command bar can't require a file, so a tool
	is run with this file pasted in front of it: one chunk, this first (an
	MCP execute_luau in the Edit DataModel, or a temporary ModuleScript's
	Source through loadstring). It defines the easing names (LINEAR, CUBIC,
	IN, OUT, IN_OUT), `V`, `with`, `mirror` and `buildPlayerPoses`.

	The solver is MeleePoses' (two-bone IK on one R15 avatar's joint offsets,
	arms and legs) with guns added the way GunPoses holds them. MeleePoses and
	GunPoses still carry their own copies; moving them onto this file is a
	separate change.

	Space: the HumanoidRootPart's, +X right, +Y up, -Z forward; the ground is
	at GROUND_Y. A keyframe's fields:
	  Time, Style, Direction   a keyframe's easing shapes the move to the next
	  Hips   how the LowerTorso moves: Yaw left, Pitch forward, Roll (degrees),
	         Drop (studs down) and Shift (a Vector3). Without it the
	         LowerTorso is left to the walk
	  Waist  how the UpperTorso turns on the hips (Yaw, Pitch, Roll); without
	         it, left to the walk
	  Feet   { Right, Left }, each { X, Z, Yaw, Lift }: where the sole sits
	         (Lift studs above the ground) and which way the foot points.
	         Without it the legs are left to the walk
	  Knees  { Right, Left } poles: which way each knee points (default
	         forward, a little out); up for a sit with the knees raised
	  Neck   how the Head turns on the UpperTorso (Yaw, Pitch, Roll); without
	         it, left to what plays under it
	  Arms   false leaves both arms to whatever plays under it (a stance
	         that keeps the gun's own hold and shoot animations)
	  Marker a KeyframeMarker name on this keyframe
	Empty hands (a sequence whose Weapon has Free, the weapon just riding
	along in the right hand):
	  RightHand, LeftHand   points (root space) each hand goes to, relaxed,
	         the forearm back toward its shoulder
	A bladed weapon (a sequence whose Weapon has BladeTip):
	  Grip   the right hand's grip point (the Handle's origin)
	  Blade  the direction the blade points
	  Edge   the direction the Handle's -X side faces (else picked from the
	         sequence's Swing, as MeleePoses does)
	  OneHand / LeftHand   the left arm left to the walk / sent to a point
	         (a relaxed open hand); else it holds the grip LeftHand studs
	         down the handle
	A gun (a sequence whose Weapon has Hold):
	  Gun    { Pos, Pitch, Yaw, Roll } where the Handle sits, in UpperTorso
	         space (it turns with the waist), as GunPoses
	  Left   the point on the gun the left hand holds, in Handle space (X
	         right, Y along the barrel, Z up; the weapon's Hold.Left if
	         missing), LeftRot turning the hand there; or LeftHand (a point in
	         root space) for a free hand; or OneHand
	Both: RightPole and LeftPole say which way the elbows point.

	A sequence: { Name, Weapon (a key of the tool's WEAPONS), Frames, Swing?,
	Priority?, Hold?, Loop? }. Priority defaults to Action3, above the weapons'
	hold (Action) and swing or shoot (Action2) animations. Loop = true makes
	it loop (its last keyframe should match its first). Hold = true marks the
	last keyframe "Hold" and repeats it HOLD_TAIL later, so the code playing
	it can freeze it there (speed 0) and keep the pose until it stops it.

	The HumanoidRootPart is never keyed. The printout gives each sequence's
	worst hand and foot miss (studs short of the target, usually out of
	reach). The torso's front is about 0.55 in front of the root and these
	hands are about 0.45 across, so a grip less than about 1.0 forward puts a
	hand inside the chest. Standing, these legs are straight (hip to sole is
	2.0), so a wider stance or a step needs the Hips to Drop.
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")

local CF = CFrame.new
V = Vector3.new

LINEAR = Enum.PoseEasingStyle.Linear
CUBIC = Enum.PoseEasingStyle.CubicV2
IN = Enum.PoseEasingDirection.In
OUT = Enum.PoseEasingDirection.Out
IN_OUT = Enum.PoseEasingDirection.InOut

-- One R15 avatar's joint offsets (from MeleePoses). Each limb's Base, Bend
-- and End are its three joints, each { C0 on the parent part, C1 on the
-- child }; Effector is the point solved for on its last part: the grip
-- attachment, or the sole under the ankle. Knees bend back (BendsBack).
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

local GROUND_Y = -3.0 -- the ground, for this rig's legs
local KNEE_POLES = { RightLeg = V(0.25, 0, -1), LeftLeg = V(-0.25, 0, -1) } -- knees forward, a little out
-- A Handle with its barrel (+Y) forward and its top (+Z) up (GunPoses).
local FORWARD = CFrame.fromMatrix(Vector3.zero, Vector3.xAxis, -Vector3.zAxis, Vector3.yAxis)
-- Seconds a Hold sequence's last pose is repeated after its "Hold" marker.
local HOLD_TAIL = 0.1

-- `base` with the fields in `extra` added or replaced.
function with(base, extra)
	local merged = table.clone(base)
	for k, v in extra do
		merged[k] = v
	end
	return merged
end

------------------------------------------------------------------------
-- Solver (MeleePoses')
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
		local hinge = if rig.BendsBack then lowerDirection:Cross(upperDirection) else upperDirection:Cross(lowerDirection)
		if hinge.Magnitude < 1e-3 then
			hinge = if rig.BendsBack then upperDirection:Cross(out) else out:Cross(upperDirection)
		end
		local upperRotation = frame(upperDirection, hinge) * frame(upperBone, Vector3.xAxis):Inverse()
		local lowerRotation = frame(upperRotation:VectorToObjectSpace(lowerDirection), Vector3.xAxis)
			* frame(lowerBone, Vector3.xAxis):Inverse()
		T = { upperRotation, lowerRotation, (upperRotation * lowerRotation):Inverse() * lastRotation }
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

local function hipsTransform(hips): CFrame
	return CF((hips.Shift or Vector3.zero) - V(0, hips.Drop or 0, 0)) * turn(hips)
end

-- A blade's Handle in root space: the keyframe's Edge, or else the edge
-- leading about `swing` (edgeSign picks which).
local function bladeHandle(spec, swing: Vector3?, edgeSign: number): CFrame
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

-- How bent the wrists are with this edge leading (MeleePoses).
local function wristBend(spec, swing: Vector3, edgeSign: number): number
	local handle = bladeHandle(spec, swing, edgeSign)
	local towardElbows = (V(0, 0.65, 0) - spec.Grip).Unit + V(0, -0.8, 0)
	return -handle.ZVector:Dot(towardElbows.Unit)
end

-- A gun's Handle in UpperTorso space (GunPoses).
local function gunHandle(gun): CFrame
	return CF(gun.Pos)
		* CFrame.Angles(0, math.rad(gun.Yaw or 0), 0)
		* CFrame.Angles(math.rad(gun.Pitch or 0), 0, 0)
		* FORWARD
		* CFrame.Angles(0, 0, math.rad(gun.Roll or 0))
end

-- A relaxed free hand at pos (root space), forearm back toward `shoulder`.
local function freeHand(pos: Vector3, shoulder: Vector3): CFrame
	local z = (shoulder - pos).Unit
	local y = (-Vector3.zAxis - z * (-Vector3.zAxis):Dot(z)).Unit
	return CFrame.fromMatrix(pos, y:Cross(z), y, z)
end

local function pose(spec, weapon, swing: Vector3?, edgeSign: number)
	local result = {
		Hips = if spec.Hips then hipsTransform(spec.Hips) else nil,
		Waist = if spec.Waist then turn(spec.Waist) else nil,
		Neck = if spec.Neck then turn(spec.Neck) else nil,
		Misses = { 0 },
	}
	local lower = RIG.Root.C0 * (result.Hips or CFrame.identity) * RIG.Root.C1:Inverse()
	local torso = lower * RIG.Waist.C0 * (result.Waist or CFrame.identity) * RIG.Waist.C1:Inverse()
	local grip = weapon.Grip or CFrame.identity
	local miss

	if weapon.Free then
		for limb, point in { Right = spec.RightHand, Left = spec.LeftHand } do
			local shoulder = (torso * RIG[limb].Base.C0).Position
			local pole = if limb == "Right" then spec.RightPole or V(0.6, -1, 0.4) else spec.LeftPole or V(-0.6, -1, 0.4)
			result[limb], miss = solveLimb(limb, torso:Inverse() * freeHand(point, shoulder), pole)
			table.insert(result.Misses, miss)
		end
	elseif spec.Arms ~= false then
		-- The Handle in UpperTorso space.
		local handle = if weapon.Hold then gunHandle(spec.Gun) else torso:Inverse() * bladeHandle(spec, swing, edgeSign)
		result.Right, miss = solveLimb("Right", handle * grip:Inverse(), spec.RightPole or V(0.6, -1, 0.4))
		table.insert(result.Misses, miss)
		-- The weapon hangs off the right hand wherever it ended up.
		local held = forward("Right", result.Right) * grip
		local leftPole = spec.LeftPole or V(-0.6, -1, 0.4)
		if spec.LeftHand then
			result.Left, miss = solveLimb("Left", torso:Inverse() * freeHand(spec.LeftHand, V(-0.916, 0.65, 0)), leftPole)
			table.insert(result.Misses, miss)
		elseif not spec.OneHand then
			local target
			if weapon.Hold then
				local left = spec.Left or weapon.Hold.Left
				target = held * CF(left) * (spec.LeftRot or weapon.Hold.LeftRot or CFrame.identity) * grip:Inverse()
			else
				target = held * CF(0, -weapon.LeftHand, 0)
			end
			result.Left, miss = solveLimb("Left", target, leftPole)
			table.insert(result.Misses, miss)
		end
		result.Tip = (torso * held):PointToWorldSpace(V(0, weapon.BladeTip or weapon.Length or 0, 0))
	end

	if spec.Feet then
		for limb, foot in { RightLeg = spec.Feet.Right, LeftLeg = spec.Feet.Left } do
			local sole = CF(foot.X, GROUND_Y + (foot.Lift or 0), foot.Z) * CFrame.Angles(0, math.rad(foot.Yaw or 0), 0)
			local pole = spec.Knees and spec.Knees[if limb == "RightLeg" then "Right" else "Left"] or KNEE_POLES[limb]
			result[limb], miss = solveLimb(limb, lower:Inverse() * sole, pole)
			table.insert(result.Misses, miss)
		end
	end
	return result
end

-- A spec mirrored left to right (a blade's; MeleePoses).
function mirror(spec)
	local flipX = V(-1, 1, 1)
	local function flipTurn(t)
		return t and { Yaw = -(t.Yaw or 0), Pitch = t.Pitch, Roll = -(t.Roll or 0), Drop = t.Drop, Shift = t.Shift and t.Shift * flipX }
	end
	local function flipFoot(foot)
		return { X = -foot.X, Z = foot.Z, Yaw = -(foot.Yaw or 0), Lift = foot.Lift }
	end
	local copy = table.clone(spec)
	copy.Grip = spec.Grip and spec.Grip * flipX
	copy.Blade = spec.Blade and spec.Blade * flipX
	copy.Edge = spec.Edge and spec.Edge * flipX
	copy.Hips = flipTurn(spec.Hips)
	copy.Waist = flipTurn(spec.Waist)
	copy.Neck = flipTurn(spec.Neck)
	if spec.Knees then
		copy.Knees = { Right = spec.Knees.Left * flipX, Left = spec.Knees.Right * flipX }
	end
	if spec.Feet then
		copy.Feet = { Right = flipFoot(spec.Feet.Left), Left = flipFoot(spec.Feet.Right) }
	end
	return copy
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

local function addKeyframe(sequence: KeyframeSequence, time: number, p, f)
	local keyframe = Instance.new("Keyframe")
	keyframe.Time = time
	local lowerTorso = key("LowerTorso", key("HumanoidRootPart", keyframe), p.Hips, f.Style, f.Direction)
	local torso = key("UpperTorso", lowerTorso, p.Waist, f.Style, f.Direction)
	if p.Neck then
		key("Head", torso, p.Neck, f.Style, f.Direction)
	end
	for limb, parent in { Right = torso, Left = torso, RightLeg = lowerTorso, LeftLeg = lowerTorso } do
		if p[limb] then -- a limb left out is left to what plays under it
			for i, part in RIG[limb].Parts do
				parent = key(part, parent, p[limb][i], f.Style, f.Direction)
			end
		end
	end
	keyframe.Parent = sequence
	return keyframe
end

local function addMarker(keyframe: Keyframe, name: string)
	local marker = Instance.new("KeyframeMarker")
	marker.Name = name
	keyframe:AddMarker(marker)
end

local function build(s, weapons, report): KeyframeSequence
	local weapon = weapons[s.Weapon]
	assert(weapon, `PlayerPoses: {s.Name} names no weapon {s.Weapon}`)
	local edgeSign = 1
	if s.Swing and weapon.SingleEdge then
		edgeSign = -1
	elseif s.Swing then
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
	sequence.Loop = s.Loop == true
	sequence.Priority = s.Priority or Enum.AnimationPriority.Action3
	local worst = 0
	local last, lastPose, lastFrame
	for _, f in s.Frames do
		local p = pose(f, weapon, s.Swing, edgeSign)
		last = addKeyframe(sequence, f.Time, p, f)
		lastPose, lastFrame = p, f
		if f.Marker then
			addMarker(last, f.Marker)
		end
		worst = math.max(worst, math.max(table.unpack(p.Misses)))
	end
	if s.Hold then
		addMarker(last, "Hold")
		addKeyframe(sequence, lastFrame.Time + HOLD_TAIL, lastPose, lastFrame)
	end
	table.insert(report, string.format("%s: %d keyframes, %.2fs, worst miss %.2f studs", s.Name, #s.Frames, lastFrame.Time, worst))
	return sequence
end

-- Builds every sequence in `options.Sequences` (with `options.Weapons`)
-- into `options.Root`, then each folder of `options.Path` (made if
-- missing), replacing any of the same name. Undoable as one step. Returns a
-- summary.
function buildPlayerPoses(options): string
	local recording = ChangeHistoryService:TryBeginRecording(`Build {options.Label} animations`)
	local parent: Instance = options.Root
	for _, step in options.Path do
		local folder = parent:FindFirstChild(step)
		if not folder then
			folder = Instance.new("Folder")
			folder.Name = step
			folder.Parent = parent
		end
		parent = folder
	end
	local report = {}
	for _, s in options.Sequences do
		local old = parent:FindFirstChild(s.Name)
		if old then
			old:Destroy()
		end
		build(s, options.Weapons, report).Parent = parent
	end
	if recording then
		ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
	end
	local summary = `{options.Label} in {parent:GetFullName()}\n{table.concat(report, "\n")}`
	print(summary)
	return summary
end
