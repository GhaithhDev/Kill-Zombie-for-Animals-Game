--[[
	Puddle

	A puddle an attack leaves on the ground (MudBomb's mud, DeathBurst's
	acid or lava): the attack's PuddleAsset (Shared.Assets.BossAttacks.
	<AssetFolder>) scaled to PuddleRadius, spreading out of the ground over
	PuddleSpreadTime, recoloured PuddleColor when the attack sets one. While
	it lasts (PuddleTime) it slows the local player standing in it to
	SlowMultiplier (Common/PuddleSlow), then sinks away over PuddleFadeTime.
	It outlives the attack. All read through EnemyAttacksConfig.Get.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local AttackAssets = require(script.Parent.AttackAssets)
local PuddleSlow = require(script.Parent.PuddleSlow)
local WorldFilter = require(script.Parent.Parent.Parent.WorldFilter)

local FLAT = Vector3.new(1, 0, 1)
local UP = Vector3.yAxis

local get = EnemyAttacksConfig.Get

local Puddle = {}

-- Checks the attack's puddle fields when the game loads.
function Puddle.Validate(config, where: string)
	for _, field in { "PuddleRadius", "PuddleTime", "SlowMultiplier" } do
		if typeof(config[field]) ~= "number" then
			error(`{where}: a puddle needs a {field}`)
		end
	end
	AttackAssets.Check(config.AssetFolder, get(config, "PuddleAsset"), where)
end

-- Leaves the attack's puddle on the ground at `ground`.
function Puddle.Leave(config, ground: Vector3)
	local puddle = AttackAssets.Clone(config.AssetFolder, get(config, "PuddleAsset"))
	local color = config.PuddleColor
	if typeof(color) == "Color3" then
		puddle.Color = color
		if puddle:IsA("MeshPart") then
			puddle.TextureID = ""
		end
	end
	-- By its narrow side, so the slow never reaches past what's visible.
	local across = math.min(puddle.Size.X, puddle.Size.Z)
	puddle.Size *= (config.PuddleRadius * 2) / across
	local final = CFrame.new(ground + UP * (puddle.Size.Y / 2 - get(config, "PuddleSink")))
		* CFrame.Angles(0, math.random() * math.pi * 2, 0)
	puddle.CFrame = final * CFrame.new(0, -puddle.Size.Y, 0)
	puddle.Parent = WorldFilter.PropsFolder()
	TweenService:Create(puddle, TweenInfo.new(get(config, "PuddleSpreadTime"), Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		CFrame = final,
	}):Play()
	PuddleSlow.Add(ground * FLAT, config.PuddleRadius, config.SlowMultiplier, config.PuddleTime)

	local fade = get(config, "PuddleFadeTime")
	task.delay(math.max(config.PuddleTime - fade, 0), function()
		local info = TweenInfo.new(fade, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		TweenService:Create(puddle, info, { Transparency = 1, CFrame = final * CFrame.new(0, -puddle.Size.Y, 0) }):Play()
		task.delay(fade, function()
			puddle:Destroy()
		end)
	end)
end

return Puddle
