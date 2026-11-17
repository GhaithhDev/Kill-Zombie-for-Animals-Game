--[[
	FirstPersonView

	What the player sees of themselves when they zoom all the way in. Roblox
	hides the whole character in first person; this shows the arms and the
	weapon in hand again, and tilts both shoulders with the camera so the
	weapon points where the player looks, up or down. The weapon's own hold and
	swing animations keep playing on top, so a gun sits in view the way its
	hold pose carries it and a sword swings through the screen.

	Only this client sees the tilt, and nothing is sent. An avatar's shoulders
	are Motor6Ds or AnimationConstraints, depending on the rig. A Motor6D's C0
	is turned and put back on zooming out. An AnimationConstraint has only its
	Transform, which the Animator writes every frame, so the tilt is turned
	into it on PreSimulation: after the Animator wrote the pose, before the
	joints are placed. Shots leave from the weapon's Muzzle as it's drawn
	here, so they come out of the gun on screen.

	IsActive is what the rest of the combat code asks (WeaponController stops
	turning the character and aims at the crosshair). It's false while anything
	else has the camera (a cutscene, the cage drop, the weapon reveal).

	Parts another module hides on purpose stay hidden: a gun's juice
	(ReloadPart, HarpoonReel, DrumTurn) hides its shell fully and shows it "as
	transparent as the Handle", so only parts hidden exactly like the Handle
	are shown again. A weapon hidden because a Tool is held is hidden through
	Transparency, which this never touches.

	Tunables: CombatConfig.FIRST_PERSON.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

--//Configs
local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)

--//Modules
local JuiceDirector = require(ReplicatedStorage.Shared.Combat.Juice.JuiceDirector)

local FIRST_PERSON = CombatConfig.FIRST_PERSON
local STEP_NAME = "FirstPersonView"
local WEAPON_ID_ATTRIBUTE = "WeaponId"
-- Below this many degrees the shoulders count as back at rest.
local REST_EPSILON = 0.05

local localPlayer = Players.LocalPlayer

local FirstPersonView = {}

-- A shoulder being tilted. A Motor6D keeps the C0 it had (Base). An
-- AnimationConstraint keeps the pose the Animator last gave it (Posed) and
-- what was written over it (Written), to tell a fresh pose from its own
-- write on a frame the Animator skipped: tilting that again would wind the
-- arm round and round.
type Joint = { Motor: Motor6D?, Base: CFrame?, Constraint: any, Posed: CFrame?, Written: CFrame? }

local active = false
-- Degrees the shoulders are tilted right now, easing toward the camera's pitch.
local pitch = 0
-- The shoulders being tilted and the C0 each had before, while pitch isn't 0.
local joints: { Joint }? = nil

function FirstPersonView.IsActive(): boolean
	return active
end

-- Zoomed all the way in on the player's own character, with the default
-- camera in charge.
local function isFirstPerson(camera: Camera, character: Model): boolean
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 or camera.CameraSubject ~= humanoid then
		return false
	end
	if camera.CameraType ~= Enum.CameraType.Custom then
		return false
	end
	-- Where the camera scripts put it, before JuiceDirector's push moved it
	-- along its look (a push would otherwise flip first person off for its
	-- length). This step runs after JuiceDirector's, so this frame's push is in.
	local placed = camera.CFrame.Position - camera.CFrame.LookVector * JuiceDirector.AppliedPush()
	return (placed - camera.Focus.Position).Magnitude <= FIRST_PERSON.MAX_CAMERA_DISTANCE
end

local function heldWeapon(character: Model): Model?
	for _, child in character:GetChildren() do
		if child:IsA("Model") and child:GetAttribute(WEAPON_ID_ATTRIBUTE) then
			return child
		end
	end
	return nil
end

-- Undoes the camera hiding the arms and the weapon. The camera only writes
-- when its zoom changes, so most frames this finds nothing to do.
local function showParts(character: Model)
	for _, name in FIRST_PERSON.VISIBLE_PARTS do
		local part = character:FindFirstChild(name)
		if part and part:IsA("BasePart") and part.LocalTransparencyModifier ~= 0 then
			part.LocalTransparencyModifier = 0
		end
	end

	local weapon = heldWeapon(character)
	local handle = weapon and weapon.PrimaryPart
	local hiddenAs = if handle then handle.LocalTransparencyModifier else 0
	if weapon and hiddenAs ~= 0 then
		for _, part in weapon:GetDescendants() do
			if part:IsA("BasePart") and part.LocalTransparencyModifier == hiddenAs then
				part.LocalTransparencyModifier = 0
			end
		end
	end
end

local function findJoints(character: Model): { Joint }
	local found = {}
	for _, name in FIRST_PERSON.PITCH_JOINTS do
		local joint = character:FindFirstChild(name, true)
		if joint and joint:IsA("Motor6D") then
			table.insert(found, { Motor = joint, Base = joint.C0 })
		elseif joint and joint:IsA("AnimationConstraint") then
			table.insert(found, { Constraint = joint })
		end
	end
	return found
end

local function restoreJoints()
	for _, joint in joints or {} do
		local motor, constraint = joint.Motor, joint.Constraint
		if motor and motor.Parent then
			motor.C0 = joint.Base :: CFrame
		elseif constraint and constraint.Parent and joint.Written and constraint.Transform == joint.Written then
			-- Still holding this module's write: back to the Animator's pose.
			constraint.Transform = joint.Posed
		end
	end
	joints = nil
	pitch = 0
end

-- Eases the shoulders toward `goal` degrees of tilt (0 puts them back).
local function tiltArms(character: Model, goal: number, dt: number)
	if not joints then
		if goal == 0 then
			return
		end
		joints = findJoints(character)
	end
	pitch += (goal - pitch) * math.min(1, dt * FIRST_PERSON.PITCH_RATE)
	if goal == 0 and math.abs(pitch) < REST_EPSILON then
		restoreJoints()
		return
	end
	-- About the torso's own left-right axis through each shoulder, whichever
	-- way the joint's C0 is turned (R6's are), so both arms tilt as one.
	local turn = CFrame.Angles(math.rad(pitch), 0, 0)
	for _, joint in joints :: { Joint } do
		local motor, base = joint.Motor, joint.Base
		if motor and base then
			motor.C0 = CFrame.new(base.Position) * turn * base.Rotation
		end
	end
end

-- The same tilt for AnimationConstraint shoulders, on PreSimulation: turned
-- into the pose the Animator just wrote, about the shoulder (the joint's own
-- frame is the torso's).
local function tiltConstraints()
	if not joints then
		return
	end
	local turn = CFrame.Angles(math.rad(pitch), 0, 0)
	for _, joint in joints do
		local constraint = joint.Constraint
		if not constraint or not constraint.Parent then
			continue
		end
		local current: CFrame = constraint.Transform
		-- Unchanged since this wrote it: the Animator skipped the frame, so the
		-- pose under it is still the one seen before.
		local posed = if joint.Written and current == joint.Written then joint.Posed :: CFrame else current
		joint.Posed = posed
		joint.Written = turn * posed
		constraint.Transform = joint.Written
	end
end

local function update(dt: number)
	local camera = Workspace.CurrentCamera
	local character = localPlayer.Character
	if not camera or not character then
		active = false
		restoreJoints()
		return
	end

	active = isFirstPerson(camera, character)
	local goal = 0
	if active then
		showParts(character)
		local look = math.deg(math.asin(math.clamp(camera.CFrame.LookVector.Y, -1, 1)))
		goal = math.clamp(look, -FIRST_PERSON.MAX_PITCH, FIRST_PERSON.MAX_PITCH)
	end
	tiltArms(character, goal, dt)
end

function FirstPersonView.Start()
	-- After the camera has moved and hidden the character for this frame, and
	-- after JuiceDirector's shake and push (Camera + 1), so isFirstPerson can
	-- take this frame's push back out.
	RunService:BindToRenderStep(STEP_NAME, Enum.RenderPriority.Camera.Value + 2, update)
	RunService.PreSimulation:Connect(tiltConstraints)
	localPlayer.CharacterRemoving:Connect(function()
		active = false
		restoreJoints()
	end)
end

return FirstPersonView
