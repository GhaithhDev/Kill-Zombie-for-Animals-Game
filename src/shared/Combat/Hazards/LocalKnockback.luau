--[[
	LocalKnockback

	Throws the local player's character, on their own client: the same
	ragdoll as KnockbackService (flat on their back, PlatformStand, flung
	away and up) but at once, since each client runs its own character's
	physics. Used for hits the client judged itself (Hazards/LocalJudge) and
	for the ones the server applied (the Combat.Knockback remote).

	PlatformStand stops the player walking, jumping and attacking
	(WeaponController) until the stun ends. WalkSpeed is left alone, so it
	doesn't fight the other systems that hold it.

	Pull is the other way round, for an attack whose Knockback pulls (the
	Pharaoh Mummy's Bandage Lash): the character is dragged toward a point,
	upright and facing it, stopping StopShort studs before it, then held
	for the stun. It's real physics, so a wall or a coffin in the way stops
	it rather than letting it pass through.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)

local SETTINGS = CombatConfig.HAZARDS

local LocalKnockback = {}

-- Bumped by every throw, so an earlier throw's end doesn't cut a later one
-- short.
local generation = 0
-- What holds a pulled character upright, removed when it stands up or a
-- throw takes over.
local upright: Instance? = nil

local function releaseUpright()
	if upright then
		upright:Destroy()
		upright = nil
	end
end

-- Holds `root` upright facing `direction` (PlatformStand alone lets it tip).
local function holdUpright(root: BasePart, direction: Vector3)
	releaseUpright()
	local attachment = Instance.new("Attachment")
	attachment.Name = "PullUpright"
	local align = Instance.new("AlignOrientation")
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = attachment
	align.RigidityEnabled = false
	align.Responsiveness = SETTINGS.PULL_UPRIGHT_RESPONSIVENESS
	align.MaxTorque = math.huge
	align.CFrame = CFrame.lookAt(Vector3.zero, direction)
	align.Parent = attachment
	attachment.Parent = root
	upright = attachment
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

-- Gives the player back control `seconds` from now, unless a later throw
-- took over meanwhile.
local function standUpAfter(humanoid: Humanoid, seconds: number)
	local mine = generation
	task.delay(seconds, function()
		if generation == mine then
			releaseUpright()
			if humanoid.Parent then
				humanoid.PlatformStand = false
			end
		end
	end)
end

-- Throws the local character away from `from` (flat) at `force` studs a
-- second, `up` studs a second upward, ragdolled for `stun` seconds.
function LocalKnockback.Apply(from: Vector3, force: number, up: number, stun: number)
	local humanoid, root = living()
	if not humanoid or not root then
		return
	end

	local away = (root.Position - from) * Vector3.new(1, 0, 1)
	away = if away.Magnitude > 0.01 then away.Unit else root.CFrame.LookVector

	generation += 1
	releaseUpright()
	humanoid.PlatformStand = true
	-- Flat on their back, head away from the hit.
	root.CFrame = CFrame.fromMatrix(root.Position, Vector3.yAxis:Cross(away), away)
	root.AssemblyLinearVelocity = away * force + Vector3.new(0, up, 0)
	standUpAfter(humanoid, stun)
end

-- Drags the local character toward `to` (flat) at `speed` studs a second,
-- stopping `stopShort` studs before it, then holds it `stun` seconds more.
-- It's lifted just enough to stay off the ground for the trip, so the
-- ground doesn't slow it.
function LocalKnockback.Pull(to: Vector3, speed: number, stopShort: number, stun: number)
	local humanoid, root = living()
	if not humanoid or not root then
		return
	end

	local toward = (to - root.Position) * Vector3.new(1, 0, 1)
	local distance = toward.Magnitude
	local direction = if distance > 0.01 then toward.Unit else root.CFrame.LookVector
	local travel = math.max(distance - stopShort, 0)
	local seconds = math.max(travel / math.max(speed, 0.01), SETTINGS.MIN_PULL_TIME)

	generation += 1
	local mine = generation
	humanoid.PlatformStand = true
	root.CFrame = CFrame.lookAt(root.Position, root.Position + direction)
	holdUpright(root, direction)
	root.AssemblyLinearVelocity = direction * (travel / seconds) + Vector3.new(0, Workspace.Gravity * seconds / 2, 0)
	-- Stops it where it should land, keeping whatever fall it has left.
	task.delay(seconds, function()
		if generation == mine and root.Parent then
			root.AssemblyLinearVelocity = Vector3.new(0, math.min(root.AssemblyLinearVelocity.Y, 0), 0)
		end
	end)
	standUpAfter(humanoid, seconds + stun)
end

return LocalKnockback
