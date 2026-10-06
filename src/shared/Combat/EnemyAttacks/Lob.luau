--[[
	Lob

	The enemy throws something in an arc (a glob of acid, a boulder) at a
	member standing between MinDistance and MaxDistance away, aimed where they
	stood when it threw. It hits everyone within Radius of that spot as it
	lands. A circle on the ground shows where (Common/GroundCircle), so a
	player who keeps moving dodges it.

	It glows and leans back through the wind-up, throws at LaunchTime (the
	projectile leaves its mouth, Common/Mouth) and the projectile lands when
	the Windup ends. It faces its aim throughout (Step). Its look is in
	EnemyAttacksConfig.Kinds.Lob.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local EnemyBrain = require(script.Parent.Parent.EnemyBrain)
local GroundCircle = require(script.Parent.Common.GroundCircle)
local Impact = require(script.Parent.Common.Impact)
local JuiceDirector = require(script.Parent.Parent.Juice.JuiceDirector)
local Lean = require(script.Parent.Common.Lean)
local Mouth = require(script.Parent.Common.Mouth)
local WindupGlow = require(script.Parent.Common.WindupGlow)

local FLAT = Vector3.new(1, 0, 1)

local get = EnemyAttacksConfig.Get

local Lob = {}

------------------------------------------------------------------------
-- Server
------------------------------------------------------------------------

function Lob.Validate(config, where: string)
	for _, field in { "Radius", "MaxDistance" } do
		if typeof(config[field]) ~= "number" then
			error(`{where}: a Lob attack needs a {field}`)
		end
	end
	if get(config, "LaunchTime") >= config.Windup then
		error(`{where}: its LaunchTime must be shorter than its Windup, or it lands before it's thrown`)
	end
end

function Lob.Plan(enemy, config, context)
	local minimum = config.MinDistance or 0
	local options = {}
	for _, target in context.Targets do
		local distance = ((target.Root.Position - enemy.Position) * FLAT).Magnitude
		if distance >= minimum and distance <= config.MaxDistance then
			table.insert(options, target)
		end
	end
	if #options == 0 then
		return nil
	end
	local aim = options[math.random(#options)].Root.Position
	local landing = EnemyBrain.ClampToBounds(Vector3.new(aim.X, enemy.Position.Y, aim.Z), context.Bounds)
	return { X = landing.X, Z = landing.Z }
end

-- Keeps it facing where it threw.
function Lob.Step(enemy, attack)
	local toward = (Vector3.new(attack.Plan.X, 0, attack.Plan.Z) - enemy.Position) * FLAT
	if toward.Magnitude > 0.01 then
		enemy.Facing = toward.Unit
	end
end

function Lob.Hits(_enemy, attack, context): { Player }
	local plan = attack.Plan
	local reach = attack.Config.Radius - get(attack.Config, "EdgeGrace")
	local hit = {}
	for _, target in context.Targets do
		local position = target.Root.Position
		if Vector2.new(position.X - plan.X, position.Z - plan.Z).Magnitude <= reach then
			table.insert(hit, target.Player)
		end
	end
	return hit
end

------------------------------------------------------------------------
-- Client
------------------------------------------------------------------------

local function projectile(config): BasePart
	local part = Instance.new("Part")
	part.Name = "LobProjectile"
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.one * get(config, "ProjectileSize")
	part.Color = get(config, "ProjectileColor")
	part.Material = Enum.Material.Neon
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = Workspace
	return part
end

local function cleanUp(state)
	if state.Circle then
		state.Circle:Destroy()
		state.Circle = nil
	end
	if state.Projectile then
		state.Projectile:Destroy()
		state.Projectile = nil
	end
end

-- The projectile, by the server's time so it lands with the hit: thrown at
-- LaunchTime, on an arc ArcHeight studs high.
local function drawProjectile(enemy, attack, now: number)
	local config, state = attack.Config, attack.State
	local launchAt = attack.StartAt + get(config, "LaunchTime")
	if now < launchAt or state.Landed then
		return
	end
	if now >= attack.LandsAt then
		state.Landed = true
		cleanUp(state)
		Impact.Land(config, state.Ground)
		return
	end
	if not state.Projectile then
		state.From = Mouth.Position(enemy)
		state.Projectile = projectile(config)
		if Impact.DistanceTo(state.From) < get(config, "ImpactRange") then
			JuiceDirector.PlaySound(get(config, "ThrowSound"), 0.1)
		end
	end
	local alpha = (now - launchAt) / (attack.LandsAt - launchAt)
	local position = state.From:Lerp(state.Ground, alpha)
		+ Vector3.new(0, get(config, "ArcHeight") * 4 * alpha * (1 - alpha), 0)
	state.Projectile.CFrame = CFrame.new(position)
end

function Lob.Draw(enemy, attack, clock: number, now: number): (CFrame?, boolean)
	local config, plan, state = attack.Config, attack.Plan, attack.State
	local launchAt = attack.StartAt + get(config, "LaunchTime")

	if not state.Ground then
		state.Ground = Vector3.new(plan.X, enemy:GroundAt(plan.X, plan.Z), plan.Z)
		state.Circle = GroundCircle.new(config, state.Ground, config.Radius)
		-- The glow peaks as it throws, not as the projectile lands.
		state.GlowTiming = { StartAt = attack.StartAt, LandsAt = launchAt }
	end
	if state.Circle then
		state.Circle:SetProgress((now - attack.StartAt) / (attack.LandsAt - attack.StartAt))
	end
	drawProjectile(enemy, attack, now)

	local glowing = WindupGlow.Update(enemy, state.GlowTiming, clock)
	if clock < attack.StartAt then
		return nil, false
	end
	local leanBack = get(config, "WindupLean")
	if clock < launchAt then
		local alpha = (clock - attack.StartAt) / math.max(launchAt - attack.StartAt, 0.01)
		return Lean.Pose(enemy, 0, -leanBack * (1 - (1 - alpha) ^ 2)), false
	end
	-- From leaning back, a snap forward that settles to standing.
	local alpha = math.clamp((clock - launchAt) / get(config, "ThrowTime"), 0, 1)
	local throw = math.sin(math.pi * math.sqrt(alpha))
	local settled = alpha >= 1
	return Lean.Pose(enemy, 0, -leanBack * (1 - alpha) ^ 3 + get(config, "ThrowLean") * throw),
		settled and state.Landed == true and not glowing
end

function Lob.Stop(enemy, attack)
	cleanUp(attack.State)
	WindupGlow.Stop(enemy)
end

return Lob
