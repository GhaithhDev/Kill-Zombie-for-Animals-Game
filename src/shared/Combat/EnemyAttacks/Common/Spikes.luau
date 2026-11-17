--[[
	Spikes

	Things an attack bursts out of the ground or calls down from the sky,
	on the client: Eruption's sand spikes, Grid's roots and crystals,
	Cage's root walls, Mark's petal burst. Effects only; the hazards decide
	who's hit.

	  Raise(config, ground)   one SpikeAsset (Shared.Assets.BossAttacks.
	      <AssetFolder>) bursting up at `ground` over RiseTime with an
	      overshoot, at SpikeScale (give or take SpikeScaleJitter), sunk
	      SpikeSink studs and turned at random, throwing SpikeDustParticles
	      of DustColor. It stands SpikeHold seconds and sinks away over
	      SinkTime. `facing` (a rotation) turns it instead of a random yaw
	      (a cage wall lying along its ring). Returns the part, for a kind
	      that keeps it (a cage wall made solid).
	  Bolt(config, ground)    one BoltAsset (a lightning strike) standing
	      on `ground` at BoltScale, flashing in and fading over BoltTime,
	      with BoltSparks of BoltColor.

	The fields are the attack's (EnemyAttacksConfig.Get), so a kind's
	defaults and an attack's own values both work.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local AttackAssets = require(script.Parent.AttackAssets)
local Effects = require(script.Parent.Parent.Parent.Juice.Effects)
local WorldFilter = require(script.Parent.Parent.Parent.WorldFilter)

local UP = Vector3.yAxis

local get = EnemyAttacksConfig.Get

local Spikes = {}

-- Sinks `part` back into the ground (and fades it) over SinkTime, then
-- destroys it.
function Spikes.Sink(config, part: BasePart)
	local sink = get(config, "SinkTime")
	local info = TweenInfo.new(sink, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	TweenService:Create(part, info, { CFrame = part.CFrame - UP * part.Size.Y, Transparency = 1 }):Play()
	task.delay(sink, function()
		part:Destroy()
	end)
end

-- Bursts it up and lets it stand; `hold` (default SpikeHold) is how long
-- before it sinks, or false to leave that to the caller (Spikes.Sink).
function Spikes.Raise(config, ground: Vector3, hold: (number | boolean)?, facing: CFrame?): BasePart
	local spike = AttackAssets.Clone(config.AssetFolder, get(config, "SpikeAsset"))
	local scale = get(config, "SpikeScale") * (1 + (math.random() * 2 - 1) * get(config, "SpikeScaleJitter"))
	spike.Size *= scale
	local height = spike.Size.Y
	local turn = facing or CFrame.Angles(0, math.random() * math.pi * 2, 0)
	local final = CFrame.new(ground + UP * (height / 2 - get(config, "SpikeSink"))) * turn.Rotation
	spike.CFrame = final - UP * height
	spike.Parent = WorldFilter.PropsFolder()
	TweenService:Create(spike, TweenInfo.new(get(config, "RiseTime"), Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		CFrame = final,
	}):Play()
	Effects.Burst(ground + UP, get(config, "DustColor"), get(config, "SpikeDustParticles"))

	if hold ~= false then
		local standFor = if typeof(hold) == "number" then hold else get(config, "SpikeHold")
		task.delay(get(config, "RiseTime") + standFor, function()
			if spike.Parent then
				Spikes.Sink(config, spike)
			end
		end)
	end
	return spike
end

-- A lightning bolt striking `ground`: it stands there lit, then fades.
function Spikes.Bolt(config, ground: Vector3)
	local bolt = AttackAssets.Clone(config.AssetFolder, get(config, "BoltAsset"))
	bolt.Size *= get(config, "BoltScale")
	bolt.CFrame = CFrame.new(ground + UP * (bolt.Size.Y / 2)) * CFrame.Angles(0, math.random() * math.pi * 2, 0)
	bolt.Parent = WorldFilter.PropsFolder()
	local fade = get(config, "BoltTime")
	TweenService:Create(bolt, TweenInfo.new(fade, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 1 }):Play()
	task.delay(fade, function()
		bolt:Destroy()
	end)
	Effects.Burst(ground + UP, get(config, "BoltColor"), get(config, "BoltSparks"))
end

return Spikes
