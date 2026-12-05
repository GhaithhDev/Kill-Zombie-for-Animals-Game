--[[
	Puddle

	A puddle an attack leaves on the ground (MudBomb's mud, DeathBurst's
	acid or lava): the attack's PuddleAsset (Shared.Assets.BossAttacks.
	<AssetFolder>) scaled to PuddleRadius, spreading out of the ground over
	PuddleSpreadTime, recoloured PuddleColor when the attack sets one. While
	it lasts (PuddleTime) it slows the local player standing in it to
	SlowMultiplier (Common/PuddleSlow), then sinks away over PuddleFadeTime.
	It outlives the attack. All read through EnemyAttacksConfig.Get. With
	PuddleBubbles on the attack, bubbles (the folder's MudBubble) swell and
	pop on it meanwhile (EnemyAttacksConfig.PUDDLE_BUBBLES).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local AttackAssets = require(script.Parent.AttackAssets)
local PuddleSlow = require(script.Parent.PuddleSlow)
local WorldFilter = require(script.Parent.Parent.Parent.WorldFilter)

local FLAT = Vector3.new(1, 0, 1)
local UP = Vector3.yAxis
local BUBBLES = EnemyAttacksConfig.PUDDLE_BUBBLES
-- Roblox's smallest part size: a bubble starts and ends this thin.
local MIN_BUBBLE_SIZE = 0.05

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
	if config.PuddleBubbles then
		AttackAssets.Check(config.AssetFolder, BUBBLES.ASSET, where)
	end
end

-- One bubble swelling up through the puddle's surface, then popping flat.
-- It's parented to the puddle, so it goes with it.
local function bubbleUp(config, puddle: BasePart, center: CFrame, radius: number, random: Random)
	local angle = random:NextNumber(0, math.pi * 2)
	local distance = math.sqrt(random:NextNumber()) * radius * BUBBLES.SPREAD_SHARE
	local width = radius * random:NextNumber(BUBBLES.MIN_WIDTH_SHARE, BUBBLES.MAX_WIDTH_SHARE)
	local bubble = AttackAssets.Clone(config.AssetFolder, BUBBLES.ASSET)
	bubble.Size = Vector3.one * MIN_BUBBLE_SIZE
	bubble.Position = center * Vector3.new(math.cos(angle) * distance, puddle.Size.Y * BUBBLES.SURFACE_SHARE, math.sin(angle) * distance)
	bubble.Parent = puddle
	TweenService:Create(bubble, TweenInfo.new(BUBBLES.GROW_TIME, Enum.EasingStyle.Sine), {
		Size = Vector3.new(width, width * BUBBLES.HEIGHT_SHARE, width),
	}):Play()
	task.delay(BUBBLES.GROW_TIME, function()
		if not bubble.Parent then
			return
		end
		local popped = width * BUBBLES.POP_SCALE
		local pop = TweenService:Create(bubble, TweenInfo.new(BUBBLES.POP_TIME), {
			Size = Vector3.new(popped, MIN_BUBBLE_SIZE, popped),
			Transparency = 1,
		})
		pop.Completed:Once(function()
			bubble:Destroy()
		end)
		pop:Play()
	end)
end

-- Bubbles keep rising for `seconds`, the last one popping before the end.
local function gurgle(config, puddle: BasePart, center: CFrame, radius: number, seconds: number)
	local deadline = os.clock() + seconds - BUBBLES.GROW_TIME - BUBBLES.POP_TIME
	local random = Random.new()
	while puddle.Parent and os.clock() < deadline do
		bubbleUp(config, puddle, center, radius, random)
		task.wait(random:NextNumber(BUBBLES.MIN_GAP, BUBBLES.MAX_GAP))
	end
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
	if config.PuddleBubbles then
		local spread = get(config, "PuddleSpreadTime")
		task.delay(spread, gurgle, config, puddle, final, config.PuddleRadius, config.PuddleTime - spread - fade)
	end
	task.delay(math.max(config.PuddleTime - fade, 0), function()
		local info = TweenInfo.new(fade, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		TweenService:Create(puddle, info, { Transparency = 1, CFrame = final * CFrame.new(0, -puddle.Size.Y, 0) }):Play()
		task.delay(fade, function()
			puddle:Destroy()
		end)
	end)
end

return Puddle
