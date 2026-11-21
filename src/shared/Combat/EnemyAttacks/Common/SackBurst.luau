--[[
	SackBurst

	A feed sack bursting where it lands (the Cagebreaker's Feeding Frenzy): a
	copy of the SackBurst template (Shared.Assets.BossAttacks.<AssetFolder>,
	Common/AttackAssets) fires its particles (VFXUtils) - feed dust, a pop, kibble thrown
	up and falling back, burlap scraps - while its flat dust ring spreads over
	the ground, then is destroyed on its own timer. Settings:
	EnemyAttacksConfig.SackBurst. Client only (it's an effect).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local AttackAssets = require(script.Parent.AttackAssets)
local Impact = require(script.Parent.Impact)
local JuiceDirector = require(ReplicatedStorage.Shared.Combat.Juice.JuiceDirector)
local WorldFilter = require(ReplicatedStorage.Shared.Combat.WorldFilter)
local VFXUtils = require(ReplicatedStorage.Shared.Packages.VFXUtils)

local CONFIG = EnemyAttacksConfig.SackBurst

local SackBurst = {}

-- Bursts a sack on the ground at `ground`; `color` tints the dust (the
-- config's Color when nil).
function SackBurst.Play(ground: Vector3, color: Color3?)
	local burst = AttackAssets.Clone(CONFIG.AssetFolder, CONFIG.Asset)
	burst:PivotTo(CFrame.new(ground))
	burst.Parent = WorldFilter.PropsFolder()

	local particleTime = VFXUtils.Emit(burst, { Tint = color or CONFIG.Color, TimeScale = JuiceDirector.TimeScale() })

	local ringTime = CONFIG.RingTime / JuiceDirector.TimeScale()
	local ring = burst:FindFirstChild("Ring") :: BasePart?
	if ring then
		ring.Size = Vector3.new(CONFIG.RingStartSize, ring.Size.Y, CONFIG.RingStartSize)
		local info = TweenInfo.new(ringTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(ring, info, { Size = Vector3.new(CONFIG.RingEndSize, ring.Size.Y, CONFIG.RingEndSize) }):Play()
		for _, image in ring:GetDescendants() do
			if image:IsA("ImageLabel") then
				image.ImageTransparency = CONFIG.RingTransparency
				TweenService:Create(image, info, { ImageTransparency = 1 }):Play()
			end
		end
	end

	local distance = Impact.DistanceTo(ground)
	if distance < CONFIG.ImpactRange then
		JuiceDirector.Shake(CONFIG.Shake * (1 - distance / CONFIG.ImpactRange))
		JuiceDirector.PlaySound(CONFIG.Sound)
	end

	task.delay(math.max(particleTime, ringTime) + 0.1, function()
		burst:Destroy()
	end)
end

return SackBurst
