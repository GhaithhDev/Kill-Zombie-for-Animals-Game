--[[
	Slash

	A melee weapon's slash effects (Combat/Juice/Slash, sizes and timings in
	SlashConfig, the look on the Effects.Slash templates). At each swing's hit
	moment (Fired) its chain step plays out in the world: a glowing crescent
	sweeping along the swing (Arc) or a spear of light shooting ahead (Thrust),
	and on a step with a Ring, a shockwave at the thrust's tip or on the ground
	under a smash. Every enemy the swing hits gets an impact: a flare, shards
	and a streak across it along the swing (local player only). A Finisher step
	is bigger, crosses its streaks and throws more shards. Teammates' swings
	play the same step (RemoteWeaponsController fires their Fired), without the
	impacts, unless they're further than REMOTE_MAX_DISTANCE from the camera. A
	special attack's strikes have their own visuals and play none of it.

	Params:
	  Color  the glow's colour (Color3); the cores stay CORE_COLOR
	  Size   multiplies every radius, width and length (default 1)
	  Steps  one entry per chain step (wrapping), each:
	    Style     "Arc" or "Thrust"
	    Tilt      degrees the arc's plane turns about the forward axis; positive
	              lifts its right side (90: a vertical swing, top to bottom)
	    Mirror    true sweeps left to right (default right to left)
	    Center    degrees along its sweep where the arc's middle ends (default 0,
	              straight ahead)
	    Height    studs above the HumanoidRootPart's centre (default ARC.HEIGHT,
	              THRUST.HEIGHT)
	    Ring      "Tip" (at a thrust's tip) or "Ground" (on the ground under
	              where the arc's middle ends, its Center, out at its edge)
	    Finisher  true for the chain's big last hit
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local SlashConfig = require(ReplicatedStorage.Shared.Configs.SlashConfig)

--//Modules
local Slash = script.Parent.Parent.Slash
local Arc = require(Slash.Arc)
local Impact = require(Slash.Impact)
local Ring = require(Slash.Ring)
local SlashAssets = require(Slash.SlashAssets)
local Thrust = require(Slash.Thrust)

local ARC, THRUST, RING, IMPACT, FINISHER =
	SlashConfig.ARC, SlashConfig.THRUST, SlashConfig.RING, SlashConfig.IMPACT, SlashConfig.FINISHER

type Step = {
	Style: string,
	Tilt: number?,
	Mirror: boolean?,
	Center: number?,
	Height: number?,
	Ring: string?,
	Finisher: boolean?,
}

type Swing = { Step: Step, Base: CFrame, Plane: CFrame, Scale: number, Impacts: number }

local warned = false

-- The step's plane: tipped toward the camera behind the player (ARC.PITCH,
-- fully on a flat swing, not at all on a vertical one, where it would only
-- turn the arc within its own plane), turned by its Tilt about the forward
-- axis, then flipped over for a right-to-left sweep (BeamArc runs left to
-- right as it is). The flip turns the plane's Y down too, which reverses its
-- turning, so the head still leads.
local function planeOf(step: Step): CFrame
	local tilt = math.rad(step.Tilt or 0)
	local pitch = math.rad(ARC.PITCH) * math.abs(math.cos(tilt))
	local plane = CFrame.Angles(pitch, 0, 0) * CFrame.Angles(0, 0, tilt)
	if not step.Mirror then
		plane *= CFrame.Angles(0, 0, math.pi)
	end
	return plane
end

-- Where the slash is centred: at the root, the step's height up, facing the
-- character's flat facing.
local function baseOf(root: BasePart, height: number): CFrame
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	if look.Magnitude < 1e-3 then
		look = Vector3.new(0, 0, -1)
	end
	local origin = root.Position + Vector3.yAxis * height
	return CFrame.lookAt(origin, origin + look.Unit)
end

-- Whether a teammate's slash at `position` is close enough to the camera to draw.
local function nearCamera(position: Vector3): boolean
	local camera = Workspace.CurrentCamera
	return camera == nil or (camera.CFrame.Position - position).Magnitude <= SlashConfig.REMOTE_MAX_DISTANCE
end

local function shards(count: number, step: Step): number
	return math.floor(count * (if step.Finisher then FINISHER.SPARKS_MULTIPLIER else 1) + 0.5)
end

return function(ctx, params)
	local steps: { Step }? = params.Steps
	if not steps or #steps == 0 or not SlashAssets.Check() then
		if not warned then
			warned = true
			warn(`Slash: {ctx.Model.Name} has no Steps, or Shared.Assets.Effects.Slash is incomplete`)
		end
		return
	end
	local stepList: { Step } = steps
	local color: Color3 = params.Color or SlashConfig.CORE_COLOR
	local size: number = params.Size or 1

	-- The swing that's landing, for its impacts.
	local swing: Swing? = nil

	local function stepOf(chainStep: number?): Step
		return stepList[((chainStep or 1) - 1) % #stepList + 1]
	end

	ctx.Trove:Connect(ctx.Events.Fired, function(intent)
		if intent.Strike then
			swing = nil
			return
		end
		local root = ctx.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root or (not ctx.IsLocal and not nearCamera(root.Position)) then
			return
		end
		local step = stepOf(intent.ChainStep)
		local scale = size * (if step.Finisher then FINISHER.SCALE else 1)
		local plane = planeOf(step)

		if step.Style == "Thrust" then
			local base = baseOf(root, step.Height or THRUST.HEIGHT)
			local tip = Thrust.Play(base, color, scale, shards(THRUST.TIP_SPARKS, step))
			if step.Ring == "Tip" then
				Ring.AtTip(tip, base.LookVector, color, scale, shards(RING.SPARKS, step))
			end
			swing = { Step = step, Base = base, Plane = plane, Scale = scale, Impacts = 0 }
		else
			local base = baseOf(root, step.Height or ARC.HEIGHT)
			local radius = ARC.RADIUS * scale
			local center = step.Center or 0
			Arc.Play(base, plane, color, radius, ARC.WIDTH * scale, center, shards(ARC.HEAD_SPARKS, step))
			if step.Ring == "Ground" then
				Ring.OnGround(Arc.EndPoint(base, plane, radius, center), { ctx.Character }, color, scale, shards(RING.SPARKS, step))
			end
			swing = { Step = step, Base = base, Plane = plane, Scale = scale, Impacts = 0 }
		end
	end)

	ctx.Trove:Connect(ctx.Events.HitPredicted, function(hit)
		local current = swing
		local model = hit.Target and hit.Target.Model
		if not current or hit.AttackConfig or not model or current.Impacts >= IMPACT.MAX_PER_SWING then
			return
		end
		current.Impacts += 1
		local step = current.Step
		local center, length = Impact.Measure(model, current.Scale)
		-- Along the swing: across the arc's plane, or straight across a thrust;
		-- crossed on a thrust or a finisher.
		local across = (current.Base * current.Plane).RightVector
		local directions = { across }
		if step.Style == "Thrust" or step.Finisher then
			local half = math.rad(IMPACT.CROSS_ANGLE / 2)
			local axis = current.Base.LookVector
			directions = {
				CFrame.fromAxisAngle(axis, half):VectorToWorldSpace(across),
				CFrame.fromAxisAngle(axis, -half):VectorToWorldSpace(across),
			}
		end
		Impact.Play(center, directions, color, length, current.Scale, shards(IMPACT.SPARKS, step))
	end)
end
