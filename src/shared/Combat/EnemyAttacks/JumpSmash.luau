--[[
	JumpSmash

	The enemy leaps at the nearest member standing within MaxDistance and
	lands where they stood when it jumped (kept inside the area), hitting
	everyone within Radius of that spot. A red circle on the ground shows
	where it will land, its inner disc filling up as the landing gets close,
	so players can run out of it.

	The server moves the enemy across in X/Z while it's in the air (Step);
	the height is only drawn, by each client. Its look is in
	EnemyAttacksConfig.Kinds.JumpSmash.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local Effects = require(script.Parent.Parent.Juice.Effects)
local EnemyBrain = require(script.Parent.Parent.EnemyBrain)
local JuiceDirector = require(script.Parent.Parent.Juice.JuiceDirector)

local FLAT = Vector3.new(1, 0, 1)
local DISC_THICKNESS = 0.2

local get = EnemyAttacksConfig.Get

local JumpSmash = {}

------------------------------------------------------------------------
-- Server
------------------------------------------------------------------------

function JumpSmash.Validate(config, where: string)
	for _, field in { "Radius", "MaxDistance" } do
		if typeof(config[field]) ~= "number" then
			error(`{where}: a JumpSmash attack needs a {field}`)
		end
	end
	if config.Windup <= get(config, "CrouchTime") then
		error(`{where}: its Windup must be longer than its CrouchTime, or it never leaves the ground`)
	end
end

function JumpSmash.Plan(enemy, config, context)
	local nearest, nearestDistance = nil, config.MaxDistance
	for _, target in context.Targets do
		local distance = ((target.Root.Position - enemy.Position) * FLAT).Magnitude
		if distance <= nearestDistance then
			nearest, nearestDistance = target, distance
		end
	end
	if not nearest then
		return nil
	end
	local aim = nearest.Root.Position
	local landing = EnemyBrain.ClampToBounds(Vector3.new(aim.X, enemy.Position.Y, aim.Z), context.Bounds)
	return { FromX = enemy.Position.X, FromZ = enemy.Position.Z, X = landing.X, Z = landing.Z }
end

-- Seconds into the attack it leaves the ground.
local function leavesAt(attack): number
	return attack.StartAt + get(attack.Config, "CrouchTime")
end

function JumpSmash.Step(enemy, attack, now: number)
	local plan = attack.Plan
	local leave = leavesAt(attack)
	local alpha = math.clamp((now - leave) / (attack.LandsAt - leave), 0, 1)
	enemy.Position = Vector3.new(
		plan.FromX + (plan.X - plan.FromX) * alpha,
		enemy.Position.Y,
		plan.FromZ + (plan.Z - plan.FromZ) * alpha
	)
end

function JumpSmash.Hits(_enemy, attack, context): { Player }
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

local function disc(config, transparency: number): BasePart
	local part = Instance.new("Part")
	part.Name = "JumpSmashTelegraph"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Shape = Enum.PartType.Cylinder
	part.Color = get(config, "TelegraphColor")
	part.Transparency = transparency
	part.Parent = Workspace
	return part
end

-- A flat cylinder's circle lies in its local Y/Z plane, so it's turned onto
-- its side.
local function placeDisc(part: BasePart, ground: Vector3, diameter: number, lift: number)
	part.Size = Vector3.new(DISC_THICKNESS, diameter, diameter)
	part.CFrame = CFrame.new(ground + Vector3.new(0, lift, 0)) * CFrame.Angles(0, 0, math.pi / 2)
end

local function removeTelegraph(state)
	if state.Ring then
		state.Ring:Destroy()
		state.Fill:Destroy()
		state.Ring, state.Fill = nil, nil
	end
end

local function land(enemy, attack)
	local config = attack.Config
	local ground = attack.State.Ground
	Effects.Burst(ground + Vector3.new(0, 1, 0), get(config, "DustColor"), get(config, "DustParticles"))

	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local range = get(config, "ImpactRange")
	local distance = if root then (root.Position - ground).Magnitude else math.huge
	if distance < range then
		JuiceDirector.Shake(get(config, "LandShake") * (1 - distance / range))
		JuiceDirector.PlaySound(get(config, "LandSound"))
	end
end

function JumpSmash.Draw(enemy, attack, clock: number, now: number): (CFrame?, boolean)
	local config, plan, state = attack.Config, attack.Plan, attack.State
	local radius = config.Radius

	-- The circle goes by the server's time: it's full the moment the hit lands.
	if not state.Ground then
		state.Ground = Vector3.new(plan.X, enemy:GroundAt(plan.X, plan.Z), plan.Z)
		state.Ring = disc(config, get(config, "TelegraphTransparency"))
		state.Fill = disc(config, get(config, "TelegraphFillTransparency"))
		placeDisc(state.Ring, state.Ground, radius * 2, 0.05)
	end
	if state.Fill then
		local progress = math.clamp((now - attack.StartAt) / (attack.LandsAt - attack.StartAt), 0, 1)
		placeDisc(state.Fill, state.Ground, math.max(radius * 2 * progress, 0.05), 0.1)
	end

	if clock < attack.StartAt then
		return nil, false
	end
	local depth = get(config, "CrouchDepth")
	local leave = leavesAt(attack)
	if clock < leave then
		local alpha = (clock - attack.StartAt) / (leave - attack.StartAt)
		return CFrame.new(0, -depth * math.sin(alpha * math.pi / 2), 0), false
	end
	if clock < attack.LandsAt then
		local alpha = (clock - leave) / (attack.LandsAt - leave)
		local height = get(config, "JumpHeight") * 4 * alpha * (1 - alpha) - depth * (1 - alpha) ^ 2
		return CFrame.new(0, height, 0), false
	end

	if not state.Landed then
		state.Landed = true
		removeTelegraph(state)
		land(enemy, attack)
	end
	local alpha = (clock - attack.LandsAt) / get(config, "LandTime")
	if alpha >= 1 then
		return nil, true
	end
	return CFrame.new(0, -depth * math.sin(alpha * math.pi), 0), false
end

function JumpSmash.Stop(_enemy, attack)
	removeTelegraph(attack.State)
end

return JumpSmash
