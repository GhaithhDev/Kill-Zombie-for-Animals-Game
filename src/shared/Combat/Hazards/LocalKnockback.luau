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
]]

local Players = game:GetService("Players")

local LocalKnockback = {}

-- Bumped by every throw, so an earlier throw's end doesn't cut a later one
-- short.
local generation = 0

-- Throws the local character away from `from` (flat) at `force` studs a
-- second, `up` studs a second upward, ragdolled for `stun` seconds.
function LocalKnockback.Apply(from: Vector3, force: number, up: number, stun: number)
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or not root or humanoid.Health <= 0 then
		return
	end

	local away = (root.Position - from) * Vector3.new(1, 0, 1)
	away = if away.Magnitude > 0.01 then away.Unit else root.CFrame.LookVector

	generation += 1
	local mine = generation
	humanoid.PlatformStand = true
	-- Flat on their back, head away from the hit.
	root.CFrame = CFrame.fromMatrix(root.Position, Vector3.yAxis:Cross(away), away)
	root.AssemblyLinearVelocity = away * force + Vector3.new(0, up, 0)

	task.delay(stun, function()
		if generation == mine and humanoid.Parent then
			humanoid.PlatformStand = false
		end
	end)
end

return LocalKnockback
