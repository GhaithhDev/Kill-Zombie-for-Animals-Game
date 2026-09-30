--[[
	WorldBossController

	The local side of the world boss fight, apart from its UI
	(WorldBossHudController):

	  - While the local player is in the fight and the boss exists, a
	    SharedContext is the active combat context, so weapons attack the boss.
	  - Fight juice: the server's attack telegraphs fill up as their wind-up
	    runs and hit with a shake and a sound when they land; the boss flashes
	    whenever its health drops (so everyone's hits show, not just yours);
	    the intro and the boss's death get their own moments.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

--//Configs
local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)
local WorldBossConfig = require(ReplicatedStorage.Shared.Configs.WorldBossConfig)

--//Packages
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

--//Combat
local ContextRouter = require(ReplicatedStorage.Shared.Combat.ContextRouter)
local JuiceDirector = require(ReplicatedStorage.Shared.Combat.Juice.JuiceDirector)
local SharedContext = require(ReplicatedStorage.Shared.Combat.SharedContext)
local WeaponStats = require(ReplicatedStorage.Shared.Combat.WeaponStats)

local localPlayer = Players.LocalPlayer

local BossConfig = WorldBossConfig.Boss
local JUICE = WorldBossConfig.JUICE
local IN_WORLD_BOSS_ATTRIBUTE = "InWorldBoss"
local FLASH_TWEEN = TweenInfo.new(JUICE.HIT_FLASH_DURATION, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local WorldBossController = {}

local state: Instance
local context = nil -- SharedContext
local bossTrove = Trove.new()
-- WeaponStats.PickVariant's no-repeat memory for the boss's sounds.
local soundMemory = {}

------------------------------------------------------------------------
-- Effects
------------------------------------------------------------------------

local function isInFight(): boolean
	return localPlayer:GetAttribute(IN_WORLD_BOSS_ATTRIBUTE) == true
end

local function localRootPosition(): Vector3?
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return root and root.Position
end

local function playSound(variants: (string | { string })?)
	local name = variants and WeaponStats.PickVariant(variants, soundMemory)
	if name then
		JuiceDirector.PlaySound(name, CombatConfig.SOUND_PITCH_VARIATION)
	end
end

local function burst(position: Vector3, color: Color3, count: number, speed: number, size: number)
	local anchor = Instance.new("Attachment")
	anchor.WorldPosition = position
	anchor.Parent = Workspace.Terrain

	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(color)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new(0.2, 1)
	emitter.Lifetime = NumberRange.new(0.5, 0.9)
	emitter.Speed = NumberRange.new(speed * 0.5, speed)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Drag = 3
	emitter.Enabled = false
	emitter.Parent = anchor
	emitter:Emit(count)

	task.delay(1.5, function()
		anchor:Destroy()
	end)
end

local function flash(model: Model, color: Color3, fromTransparency: number, tweenInfo: TweenInfo)
	local highlight = model:FindFirstChild("HitFlash") :: Highlight?
	if not highlight then
		highlight = Instance.new("Highlight")
		highlight.Name = "HitFlash"
		highlight.OutlineTransparency = 1
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight.Parent = model
	end
	highlight.FillColor = color
	highlight.FillTransparency = fromTransparency
	TweenService:Create(highlight, tweenInfo, { FillTransparency = 1 }):Play()
end

local function playDeath(model: Model)
	if isInFight() then
		JuiceDirector.Shake(JUICE.DEATH_SHAKE)
		JuiceDirector.HitStop(JUICE.DEATH_HIT_STOP)
		playSound(BossConfig.DeathSound)
	end
	flash(model, Color3.new(1, 1, 1), 0, TweenInfo.new(0.8))

	local root = model.PrimaryPart
	if not root then
		return
	end
	local baseScale = model:GetScale()
	for i = 1, 3 do
		task.delay(0.15 * i, function()
			if model.Parent then
				local offset = Vector3.new(math.random(-6, 6), math.random(-4, 8), math.random(-6, 6))
				burst(root.Position + offset, BossConfig.DeathColor, 30, 40, 2)
			end
		end)
	end

	-- Local only, on every client: swells, then shrinks away.
	local start = os.clock()
	local connection
	connection = RunService.Heartbeat:Connect(function()
		local elapsed = os.clock() - start
		if not model.Parent or elapsed > 1.2 then
			connection:Disconnect()
			return
		end
		local scale = if elapsed < 0.25 then 1 + 0.15 * (elapsed / 0.25) else 1.15 * (1 - math.min(1, (elapsed - 0.25) / 0.9)) + 0.01
		model:ScaleTo(baseScale * scale)
	end)
end

------------------------------------------------------------------------
-- Telegraphs
------------------------------------------------------------------------

-- The server's telegraph is the outline; this adds a brighter fill that grows
-- to the full shape as the wind-up runs out.
local function trackTelegraph(telegraph: BasePart)
	local windupStart = telegraph:GetAttribute("WindupStart") or Workspace:GetServerTimeNow()
	local landsAt = telegraph:GetAttribute("LandsAt") or windupStart
	local isSlam = telegraph.Shape == Enum.PartType.Cylinder

	local fill = telegraph:Clone()
	fill:ClearAllChildren()
	fill.Transparency = 0.35
	fill.Parent = Workspace.Terrain

	local connection
	connection = RunService.RenderStepped:Connect(function()
		if not telegraph.Parent then
			connection:Disconnect()
			fill:Destroy()
			return
		end
		local alpha = math.clamp((Workspace:GetServerTimeNow() - windupStart) / math.max(landsAt - windupStart, 0.01), 0, 1)
		local full = telegraph.Size
		if isSlam then
			fill.Size = Vector3.new(full.X + 0.02, full.Y * alpha, full.Z * alpha)
			fill.CFrame = telegraph.CFrame
		else
			-- Grows outward from the boss's side of the box.
			local length = full.Z * alpha
			fill.Size = Vector3.new(full.X, full.Y + 0.02, length)
			fill.CFrame = telegraph.CFrame * CFrame.new(0, 0, (full.Z - length) / 2)
		end
	end)

	telegraph.AncestryChanged:Connect(function(_, parent)
		if parent then
			return
		end
		-- Removed early means the attack was cancelled (the fight ended).
		if Workspace:GetServerTimeNow() < landsAt - 0.2 then
			return
		end
		local attackConfig = BossConfig.Attacks[telegraph:GetAttribute("Attack")]
		if not attackConfig then
			return
		end
		local position = telegraph.Position
		local dust = attackConfig.ImpactDust
		burst(position + Vector3.new(0, 1, 0), JUICE.IMPACT_DUST_COLOR, dust.Count, dust.Speed, dust.Size)

		local myPosition = localRootPosition()
		if isInFight() and myPosition then
			local distance = (myPosition - position).Magnitude
			local falloff = 1 - math.clamp(distance / JUICE.IMPACT_RANGE, 0, 1)
			if falloff > 0 then
				JuiceDirector.Shake(attackConfig.ImpactShake * falloff)
				playSound(attackConfig.Sound)
			end
		end
	end)
end

------------------------------------------------------------------------
-- The boss and the combat context
------------------------------------------------------------------------

local function refreshContext()
	local boss = (state:FindFirstChild("Boss") :: ObjectValue).Value :: Model?
	local wanted = isInFight() and boss and boss.PrimaryPart ~= nil

	if context and (not wanted or context.Boss.Model ~= boss) then
		if ContextRouter.Get() == context then
			ContextRouter.Set(nil)
		end
		context:Destroy()
		context = nil
	end
	if wanted and not context then
		context = SharedContext.new(boss :: Model, state)
		ContextRouter.Set(context)
	end
end

local function watchBoss(boss: Model?)
	bossTrove:Clean()
	refreshContext()
	if not boss then
		return
	end

	-- The PrimaryPart reference can land a moment after the model itself.
	if not boss.PrimaryPart then
		bossTrove:Connect(boss:GetPropertyChangedSignal("PrimaryPart"), refreshContext)
	end

	local lastHealth = boss:GetAttribute("Health") or 0
	local lastFlash = 0
	bossTrove:Connect(boss:GetAttributeChangedSignal("Health"), function()
		local health = boss:GetAttribute("Health") or 0
		if health < lastHealth and os.clock() - lastFlash >= JUICE.HIT_FLASH_INTERVAL then
			lastFlash = os.clock()
			flash(boss, Color3.new(1, 1, 1), 0.2, FLASH_TWEEN)
		end
		lastHealth = health
	end)
end

local function onPhaseChanged()
	local phase = state:GetAttribute("Phase")
	local boss = (state:FindFirstChild("Boss") :: ObjectValue).Value :: Model?
	refreshContext()

	if phase == "Intro" and isInFight() then
		JuiceDirector.Shake(JUICE.INTRO_SHAKE)
		playSound(BossConfig.IntroSound)
	elseif phase == "Defeated" and boss then
		playDeath(boss)
	end
end

function WorldBossController.Start()
	state = ReplicatedStorage:WaitForChild("WorldBossState")
	local bossValue = state:WaitForChild("Boss") :: ObjectValue

	bossValue.Changed:Connect(function()
		watchBoss(bossValue.Value :: Model?)
	end)
	watchBoss(bossValue.Value :: Model?)

	state:GetAttributeChangedSignal("Phase"):Connect(onPhaseChanged)
	localPlayer:GetAttributeChangedSignal(IN_WORLD_BOSS_ATTRIBUTE):Connect(refreshContext)

	local arena = Workspace:WaitForChild("Functional"):WaitForChild("WorldBossArena")
	local telegraphs = arena:WaitForChild("Telegraphs")
	telegraphs.ChildAdded:Connect(function(child)
		if child:IsA("BasePart") then
			trackTelegraph(child)
		end
	end)
end

return WorldBossController
