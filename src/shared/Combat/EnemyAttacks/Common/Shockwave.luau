--[[
	Shockwave

	A roar's blast (Roar, Howl): a flat neon ring of RingColor (RingTransparency,
	RingLift studs off the ground) swelling to `radius` as it fades over
	RingTime, a burst of DustParticles in DustColor, and for a local player
	within ImpactRange, `sound`, a `shake` and a camera `push` that fade to
	nothing at ImpactRange. The look is read from the attack
	(EnemyAttacksConfig.Get).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local Effects = require(script.Parent.Parent.Parent.Juice.Effects)
local Impact = require(script.Parent.Impact)
local JuiceDirector = require(script.Parent.Parent.Parent.Juice.JuiceDirector)
local WorldFilter = require(script.Parent.Parent.Parent.WorldFilter)

local UP = Vector3.yAxis

local get = EnemyAttacksConfig.Get

local Shockwave = {}

function Shockwave.Play(config, ground: Vector3, radius: number, sound: any, shake: number, push: number)
	local disc = Instance.new("Part")
	disc.Name = "Shockwave"
	disc.Shape = Enum.PartType.Cylinder
	disc.Anchored = true
	disc.CanCollide = false
	disc.CanQuery = false
	disc.CanTouch = false
	disc.CastShadow = false
	disc.Material = Enum.Material.Neon
	disc.Color = get(config, "RingColor")
	disc.Transparency = get(config, "RingTransparency")
	disc.Size = Vector3.new(0.3, 2, 2)
	-- A cylinder's height runs along X: tipped up, it lies flat.
	disc.CFrame = CFrame.new(ground + UP * get(config, "RingLift")) * CFrame.Angles(0, 0, math.pi / 2)
	disc.Parent = WorldFilter.PropsFolder()
	local spread = get(config, "RingTime")
	local size = radius * 2
	TweenService:Create(disc, TweenInfo.new(spread, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.3, size, size),
		Transparency = 1,
	}):Play()
	task.delay(spread, function()
		disc:Destroy()
	end)
	Effects.Burst(ground + UP, get(config, "DustColor"), get(config, "DustParticles"))
	local distance = Impact.DistanceTo(ground)
	local range = get(config, "ImpactRange")
	if distance < range then
		JuiceDirector.PlaySound(sound, 0.05)
		local closeness = 1 - distance / range
		JuiceDirector.Shake(shake * closeness)
		JuiceDirector.Push(push * closeness, 0.05, 0.1, 0.3)
	end
end

return Shockwave
