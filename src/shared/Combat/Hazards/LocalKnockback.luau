--[[
	LocalKnockback

	Throws or pulls the local player's character, on their own client (each
	client runs its own character's physics, so it happens at once). Used for
	hits the client judged itself (Hazards/LocalJudge) and for the ones the
	server applied (the Combat.Knockback and Combat.Thrown remotes).

	A throw knocks the player off their feet: they hop up and slide away from
	the hit on their backside, facing it, and are stunned (Shared.Combat.Stun
	with its dazed pose: sitting, stars round the head, the stun bar). A pull
	(an attack whose Knockback pulls: the Pharaoh Mummy's Bandage Lash, a
	zombie's grab) drags them upright toward a point, facing it, stopping
	StopShort studs before it, then holds them for the stun.

	The character never leaves its Humanoid's control: the slide is a
	LinearVelocity in the ground's plane (gravity still works on the hop),
	so it's real physics and a wall in the way stops it. A player locked in a
	cage (Shared.Combat.Trap) is never thrown or pulled. One push at a time:
	a new one replaces the last. Tunables: CombatConfig.STUN, HAZARDS.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

--//Configs
local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)

--//Modules
local Stun = require(script.Parent.Parent.Stun)
local Trap = require(script.Parent.Parent.Trap)

local STUN = CombatConfig.STUN
local SETTINGS = CombatConfig.HAZARDS
local FLAT = Vector3.new(1, 0, 1)

local LocalKnockback = {}

-- The push running now: its Attachment (holding the LinearVelocity) and the
-- Heartbeat connection steering it.
local current: { Attachment: Attachment, Connection: RBXScriptConnection }? = nil

local function stopPush()
	if current then
		current.Connection:Disconnect()
		current.Attachment:Destroy()
		current = nil
	end
end

local function living(): (Humanoid?, BasePart?)
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or not root or humanoid.Health <= 0 then
		return nil, nil
	end
	return humanoid, root
end

-- Drives `root` across the ground for `seconds`: `velocityAt(elapsed)` is the
-- flat velocity (studs a second) at each moment. Up and down stay free.
local function push(root: BasePart, humanoid: Humanoid, seconds: number, velocityAt: (number) -> Vector3)
	stopPush()
	local attachment = Instance.new("Attachment")
	attachment.Name = "KnockbackPush"
	local mover = Instance.new("LinearVelocity")
	mover.Attachment0 = attachment
	mover.RelativeTo = Enum.ActuatorRelativeTo.World
	mover.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	mover.PrimaryTangentAxis = Vector3.xAxis
	mover.SecondaryTangentAxis = Vector3.zAxis
	mover.ForceLimitMode = Enum.ForceLimitMode.Magnitude
	mover.MaxForce = STUN.PUSH_MAX_FORCE
	local function aim(elapsed: number)
		local velocity = velocityAt(elapsed)
		mover.PlaneVelocity = Vector2.new(velocity.X, velocity.Z)
	end
	aim(0)
	mover.Parent = attachment
	attachment.Parent = root

	local startedAt = os.clock()
	local record
	record = {
		Attachment = attachment,
		Connection = RunService.Heartbeat:Connect(function()
			local elapsed = os.clock() - startedAt
			if elapsed >= seconds or not attachment.Parent or humanoid.Health <= 0 then
				if current == record then
					stopPush()
				end
				return
			end
			aim(elapsed)
		end),
	}
	current = record
end

-- Throws the local character away from `from` (flat) at `force` studs a
-- second, `up` studs a second upward, stunned for `stun` seconds. The slide
-- slows evenly to a stop over STUN.PUSH_TIME, so it covers force x
-- PUSH_TIME / 2 studs.
function LocalKnockback.Apply(from: Vector3, force: number, up: number, stun: number)
	local humanoid, root = living()
	if not humanoid or not root or Trap.IsTrapped() then
		return
	end

	local away = (root.Position - from) * FLAT
	away = if away.Magnitude > 0.01 then away.Unit else -root.CFrame.LookVector * FLAT

	-- Facing the hit, so they slide backwards on their backside.
	root.CFrame = CFrame.lookAt(root.Position, root.Position - away)
	root.AssemblyLinearVelocity = away * force + Vector3.new(0, up, 0)
	local seconds = STUN.PUSH_TIME
	push(root, humanoid, seconds, function(elapsed)
		return away * force * (1 - elapsed / seconds)
	end)
	Stun.Apply(stun, { Pose = true })
end

-- Drags the local character toward `to` (flat) at `speed` studs a second,
-- stopping `stopShort` studs before it, then holds it `stun` seconds more.
function LocalKnockback.Pull(to: Vector3, speed: number, stopShort: number, stun: number)
	local humanoid, root = living()
	if not humanoid or not root or Trap.IsTrapped() then
		return
	end

	local toward = (to - root.Position) * FLAT
	local distance = toward.Magnitude
	local direction = if distance > 0.01 then toward.Unit else root.CFrame.LookVector * FLAT
	local travel = math.max(distance - stopShort, 0)
	local seconds = math.max(travel / math.max(speed, 0.01), SETTINGS.MIN_PULL_TIME)
	local velocity = direction * (travel / seconds)

	root.CFrame = CFrame.lookAt(root.Position, root.Position + direction)
	push(root, humanoid, seconds, function()
		return velocity
	end)
	-- A pull with no stun of its own (a zombie's grab) shows no bar for the
	-- trip: what follows it shows its own (the grab's escape bar).
	Stun.Apply(seconds + stun, { Bar = stun > 0 })
end

return LocalKnockback
