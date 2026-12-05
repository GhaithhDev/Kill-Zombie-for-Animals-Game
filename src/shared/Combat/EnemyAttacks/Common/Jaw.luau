--[[
	Jaw

	Opens and shuts an enemy's mouth for an attack (the Swampjaw's lunge and
	quake): turns the attack's JawJoint Motor6D (default "Jaw") about JawAxis
	in its C0 space, positive opening. On the Swampjaw the joint holds the
	upper snout, so opening lifts it to show the teeth. A model without the
	joint is left as it is. Look values are read from the attack
	(EnemyAttacksConfig.Get).

	Two ways to pose it:
	- Set/Close, for the code pose (no animation playing): only C0's rotation
	  is set, as in Common/Arms, so the hit squash's rescale is kept.
	- Hold/Release, over an animation: the Animator writes the joint's
	  Transform every frame, so a held jaw overwrites it on
	  RunService.PreSimulation (between the Animator and the joints being
	  placed, as Common/Arms does for the shoulders). One connection serves
	  every held jaw and is dropped once none is held.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local Joints = require(script.Parent.Joints)

local get = EnemyAttacksConfig.Get

local Jaw = {}

type Held = { Joint: Motor6D, Axis: Vector3, Degrees: number }

-- Every jaw held over its animation, by the attack State holding it.
local held: { [any]: Held } = {}
local holding: RBXScriptConnection? = nil

local function holdTransforms()
	for _, jaw in held do
		jaw.Joint.Transform = CFrame.fromAxisAngle(jaw.Axis, math.rad(jaw.Degrees))
	end
end

-- The attack's jaw joint, found once and kept on `state` (false: none).
local function findJoint(model: Model, config, state): Motor6D?
	if state.Jaw == nil then
		local joint = Joints.Find(model, get(config, "JawJoint") or "Jaw")
		state.Jaw = if joint then { Joint = joint, Rest = joint.C0.Rotation } else false
	end
	return if state.Jaw then state.Jaw.Joint else nil
end

-- Opens it `degrees` (0 is shut). `state` is the attack's State, where the
-- joint and its rest angle are kept.
function Jaw.Set(model: Model, config, state, degrees: number)
	if not findJoint(model, config, state) then
		return
	end
	local jaw = state.Jaw
	local axis = get(config, "JawAxis") or Vector3.xAxis
	jaw.Joint.C0 = CFrame.new(jaw.Joint.C0.Position) * jaw.Rest * CFrame.fromAxisAngle(axis, math.rad(degrees))
end

-- Back to shut.
function Jaw.Close(state)
	local jaw = state.Jaw
	if jaw then
		jaw.Joint.C0 = CFrame.new(jaw.Joint.C0.Position) * jaw.Rest
	end
end

-- Holds it `degrees` open over whatever animation is playing, until Release.
-- Call it every frame the angle changes.
function Jaw.Hold(model: Model, config, state, degrees: number)
	local existing = held[state]
	if existing then
		existing.Degrees = degrees
		return
	end
	local joint = findJoint(model, config, state)
	if not joint then
		return
	end
	held[state] = { Joint = joint, Axis = get(config, "JawAxis") or Vector3.xAxis, Degrees = degrees }
	if not holding then
		holding = RunService.PreSimulation:Connect(holdTransforms)
	end
end

-- Lets the animation have the jaw back.
function Jaw.Release(state)
	local jaw = held[state]
	if not jaw then
		return
	end
	held[state] = nil
	jaw.Joint.Transform = CFrame.identity
	if next(held) == nil and holding then
		holding:Disconnect()
		holding = nil
	end
end

return Jaw
