--[[
	Jaw

	Opens and shuts an enemy's mouth for an attack (the Swampjaw's lunge and
	quake): turns the attack's JawJoint Motor6D (default "Jaw") about JawAxis
	in its C0 space, positive opening. On the Swampjaw the joint holds the
	upper snout, so opening lifts it to show the teeth. Only C0's rotation is
	set, as in Common/Arms, so the hit squash's rescale is kept. A model
	without the joint is left as it is. Look values are read from the attack
	(EnemyAttacksConfig.Get).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local Joints = require(script.Parent.Joints)

local get = EnemyAttacksConfig.Get

local Jaw = {}

-- Opens it `degrees` (0 is shut). `state` is the attack's State, where the
-- joint and its rest angle are kept.
function Jaw.Set(model: Model, config, state, degrees: number)
	if state.Jaw == nil then
		local joint = Joints.Find(model, get(config, "JawJoint") or "Jaw")
		state.Jaw = if joint then { Joint = joint, Rest = joint.C0.Rotation } else false
	end
	local jaw = state.Jaw
	if not jaw then
		return
	end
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

return Jaw
