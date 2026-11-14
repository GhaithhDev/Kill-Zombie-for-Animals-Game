--[[
	Arms

	Poses a rig's arms for an attack it acts out with them: out to its sides
	(Spin, StrawBurst) or forward to hold something (FenceLine's pitchfork),
	and lets them go again. Each shoulder ("Left Shoulder" and "Right
	Shoulder" Motor6Ds) has two layers: C0, its rest angle, which this turns;
	and Transform, which the Animator writes every frame from the idle and
	walk animations. This also pulls Transform toward none, so the arms stay
	stiff while the legs keep walking.

	A pose is two angles from hanging, both in degrees: `forward` swings the
	arms up in front (90 is straight ahead), `side` swings them out to the
	sides (negative swings them in across the body). On the Undead
	Scarecrow, side 60 is a T-pose and forward 60 with side -40 brings its
	hands together in front of it.

	Which joints are the shoulders, and which way they turn, depends on the
	rig (a Rig, an attack's ArmRig). The default is R6: "Right Shoulder" and
	"Left Shoulder", forward about each joint's Z axis, mirrored for the left
	arm, and out about X. The Swampjaw's "Shoulder_R"/"Shoulder_L" swing
	forward about X, the same way for both.

	Transform has to be set on RunService.PreSimulation: the Animator writes
	it just before, and the joints are placed from it just after. Set any
	later (EncounterContext draws on Heartbeat) and the next animation step
	overwrites it before the parts move. So Pose only records the hold, and
	one PreSimulation connection, alive while any arms are held, applies it.

	Only C0's rotation is kept and set: the hit squash rescales the model, and
	with it each joint's position, while the arms are posed. A model without
	those joints is left as it is.
]]

local RunService = game:GetService("RunService")

local Joints = require(script.Parent.Joints)

local Arms = {}

-- A rig's shoulders: the right then the left joint's name, the axis (in
-- each joint's C0 space) the arms swing forward and out about, and whether
-- the left arm swings forward the other way round.
export type Rig = { Joints: { string }, Forward: Vector3, Side: Vector3, Mirror: boolean }

Arms.R6 = { Joints = { "Right Shoulder", "Left Shoulder" }, Forward = Vector3.zAxis, Side = Vector3.xAxis, Mirror = true } :: Rig

-- What Pose keeps between calls: each shoulder, its rotation at rest, how
-- firmly it's held (0 to 1), the sign its forward swing takes, and the rig.
export type Lifted = { { Joint: Motor6D, Rest: CFrame, Hold: number, Sign: number, Rig: Rig } }

-- Every set of arms held right now, and the connection that holds them.
local held: { [Lifted]: true } = {}
local holding: RBXScriptConnection? = nil

local function holdTransforms()
	for lifted in held do
		for _, arm in lifted do
			local joint = arm.Joint
			if joint.Parent then
				joint.Transform = joint.Transform:Lerp(CFrame.identity, arm.Hold)
			end
		end
	end
end

local function release(lifted: Lifted)
	held[lifted] = nil
	if holding and next(held) == nil then
		holding:Disconnect()
		holding = nil
	end
end

local function find(model: Model, rig: Rig): Lifted
	local lifted: Lifted = {}
	for index, name in rig.Joints do
		local joint = Joints.Find(model, name)
		if joint then
			local sign = if rig.Mirror and index == 2 then -1 else 1
			table.insert(lifted, { Joint = joint, Rest = joint.C0.Rotation, Hold = 0, Sign = sign, Rig = rig })
		end
	end
	return lifted
end

-- The shoulder's C0 rotation for a pose.
local function turned(arm, forward: number, side: number): CFrame
	local rig = arm.Rig
	return arm.Rest
		* CFrame.fromAxisAngle(rig.Forward, math.rad(forward) * arm.Sign)
		* CFrame.fromAxisAngle(rig.Side, -math.rad(side))
end

-- Holds both arms in a pose (degrees; see the header), `hold` (0 to 1) of
-- the way out of the animations' hands: 1 is stiff, 0 leaves the animations
-- be. `lifted` is nil on the first call; pass what it returns to the next
-- call and to Lower. `rig` is read on the first call (default R6).
function Arms.Pose(model: Model, lifted: Lifted?, forward: number, side: number, hold: number, rig: Rig?): Lifted
	local arms = lifted or find(model, rig or Arms.R6)
	local weight = math.clamp(hold, 0, 1)
	for _, arm in arms do
		arm.Joint.C0 = CFrame.new(arm.Joint.C0.Position) * turned(arm, forward, side)
		arm.Hold = weight
	end
	held[arms] = true
	if not holding then
		holding = RunService.PreSimulation:Connect(holdTransforms)
	end
	return arms
end

-- Both arms `degrees` out to the sides.
function Arms.Raise(model: Model, lifted: Lifted?, degrees: number, hold: number, rig: Rig?): Lifted
	return Arms.Pose(model, lifted, 0, degrees, hold, rig)
end

-- Where the arm on `joint` would be, in the space of `joint.Part0`, in a
-- pose: for fixing a held prop to the hand (FenceLine's pitchfork).
function Arms.PosedOffset(lifted: Lifted, joint: Motor6D, forward: number, side: number): CFrame?
	for _, arm in lifted do
		if arm.Joint == joint then
			return CFrame.new(joint.C0.Position) * turned(arm, forward, side) * joint.C1:Inverse()
		end
	end
	return nil
end

-- Back to hanging; the Animator has Transform again from its next step.
function Arms.Lower(lifted: Lifted?)
	if not lifted then
		return
	end
	release(lifted)
	for _, arm in lifted do
		arm.Joint.C0 = CFrame.new(arm.Joint.C0.Position) * arm.Rest
	end
end

return Arms
