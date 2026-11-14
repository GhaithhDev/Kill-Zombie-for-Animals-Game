--[[
	Impact

	Something landing hard on the ground (JumpSmash's landing, Lob's glob):
	a burst of DustParticles in DustColor, and for a local player within
	ImpactRange, LandSound and a LandShake that fades to nothing at
	ImpactRange. All read from the attack (EnemyAttacksConfig.Get). LandSound
	can be a list of sounds, one played at random each time (JuiceDirector).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local Effects = require(ReplicatedStorage.Shared.Combat.Juice.Effects)
local JuiceDirector = require(ReplicatedStorage.Shared.Combat.Juice.JuiceDirector)

local get = EnemyAttacksConfig.Get

local Impact = {}

-- Studs from the local player's character to `position` (huge without one).
function Impact.DistanceTo(position: Vector3): number
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return if root then (root.Position - position).Magnitude else math.huge
end

-- `ground` is the point on the ground it lands on.
function Impact.Land(config, ground: Vector3)
	Effects.Burst(ground + Vector3.new(0, 1, 0), get(config, "DustColor"), get(config, "DustParticles"))

	local range = get(config, "ImpactRange")
	local distance = Impact.DistanceTo(ground)
	if distance < range then
		JuiceDirector.Shake(get(config, "LandShake") * (1 - distance / range))
		JuiceDirector.PlaySound(get(config, "LandSound"))
	end
end

return Impact
