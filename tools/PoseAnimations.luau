--[[
	PoseAnimations

	Builds an enemy's animations as KeyframeSequences from pose data, for the
	per-boss tools (SwampjawAnimations.luau, PharaohAnimations.luau). Not
	synced by Rojo, and Studio's command bar can't require a file, so a
	boss's tool is run with this file pasted in front of it: one chunk, this
	first (an MCP execute_luau in the Edit DataModel sends both files' text
	joined). It defines the easing names (CUBIC, LINEAR, IN, OUT, IN_OUT),
	`with` and `buildPoseAnimations`, which the boss's file uses.

	How a pose is written: per joint (the rig's Motor6D names), degrees about
	the model's own axes, which is how every one of its joint frames sits at
	rest:
	  X   a hanging limb swings forward, an upright part (spine, head) tips
	      back, a jaw opens, a tail (pointing back) swings down
	  Y   turns to its left (counter-clockwise from above)
	  Z   rolls (a right arm out to the side is negative)
	  Pos studs the joint moves (the hips: the whole body, for a crouch)
	A keyframe lists only the joints it moves; every other joint is at rest
	in it. The root is never keyed: the server moves the boss.

	Each animation: Loop, and Keyframes { Time, Pose, Easing?, Direction? }.
	A keyframe's easing shapes the move to the next one. "Idle" plays at Idle
	priority, "Walk" at Movement, the rest at Action.
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")

CUBIC = Enum.PoseEasingStyle.Cubic
LINEAR = Enum.PoseEasingStyle.Linear
IN = Enum.PoseEasingDirection.In
OUT = Enum.PoseEasingDirection.Out
IN_OUT = Enum.PoseEasingDirection.InOut

-- `base` with the joints in `extra` added or replaced.
function with(base, extra)
	local merged = table.clone(base)
	for joint, turn in extra do
		merged[joint] = turn
	end
	return merged
end

-- The rig's joints: each Motor6D by the part it moves, and which parts hang
-- off each part.
local function readRig(rig: Model)
	local jointOf, children = {}, {}
	for _, joint in rig:GetDescendants() do
		if joint:IsA("Motor6D") and joint.Part0 and joint.Part1 then
			jointOf[joint.Part1.Name] = joint
			children[joint.Part0.Name] = children[joint.Part0.Name] or {}
			table.insert(children[joint.Part0.Name], joint.Part1.Name)
		end
	end
	return jointOf, children
end

-- A model-axis turn as the joint's Transform.
local function transformFor(rig: Model, joint: Motor6D, turn): CFrame
	local root = rig.PrimaryPart :: BasePart
	local frame = (root.CFrame:Inverse() * (joint.Part0 :: BasePart).CFrame * joint.C0).Rotation
	local model = CFrame.new(turn.Pos or Vector3.zero)
		* CFrame.Angles(math.rad(turn.X or 0), math.rad(turn.Y or 0), math.rad(turn.Z or 0))
	return frame:Inverse() * model * frame
end

-- The Pose tree for one keyframe: every joint present (at rest unless the
-- pose turns it), so each child applies.
local function buildPose(rig: Model, partName: string, pose, jointOf, children, easing, direction): Pose
	local node = Instance.new("Pose")
	node.Name = partName
	node.EasingStyle = easing
	node.EasingDirection = direction
	local joint = jointOf[partName]
	if joint then
		node.CFrame = transformFor(rig, joint, pose[joint.Name] or {})
		node.Weight = 1
	else
		node.Weight = 0
	end
	for _, child in children[partName] or {} do
		buildPose(rig, child, pose, jointOf, children, easing, direction).Parent = node
	end
	return node
end

local function build(rig: Model, name: string, spec, jointOf, children): KeyframeSequence
	local sequence = Instance.new("KeyframeSequence")
	sequence.Name = name
	sequence.Loop = spec.Loop
	sequence.Priority = if name == "Idle" then Enum.AnimationPriority.Idle
		elseif name == "Walk" then Enum.AnimationPriority.Movement
		else Enum.AnimationPriority.Action
	for _, key in spec.Keyframes do
		local keyframe = Instance.new("Keyframe")
		keyframe.Time = key.Time
		buildPose(rig, (rig.PrimaryPart :: BasePart).Name, key.Pose, jointOf, children, key.Easing or CUBIC, key.Direction or IN_OUT).Parent = keyframe
		keyframe.Parent = sequence
	end
	return sequence
end

-- Builds every animation in `options.Animations` for `options.Rig` into
-- `options.Root`, then each folder of `options.Path` (made if missing),
-- replacing any of the same name. Undoable as one step. Returns a summary.
function buildPoseAnimations(options): string
	local rig = options.Rig :: Model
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
	local jointOf, children = readRig(rig)
	local built = {}
	for name, spec in options.Animations do
		local old = parent:FindFirstChild(name)
		if old then
			old:Destroy()
		end
		build(rig, name, spec, jointOf, children).Parent = parent
		table.insert(built, name)
	end
	if recording then
		ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
	end
	table.sort(built)
	print(`{options.Label}Animations: built {table.concat(built, ", ")} in {parent:GetFullName()}`)
	return `built {#built}: {table.concat(built, ", ")}`
end
