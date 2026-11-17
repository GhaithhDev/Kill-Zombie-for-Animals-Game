--[[
	Sweep (the Laser Rifle's Sweeping Beam)

	The player stands still and a beam sweeps ArcAngle degrees across the aim
	(from its left to its right) over SweepTime, the character turning with
	it. Every TickInterval it strikes along where it points: strike Sweep, an
	Area Line from the player.

	Show: Sound, looped while it sweeps; the beam (Color, BeamWidth wide, the
	strike's Length long) flickering to FlickerTransparency; every tick
	SparkParticles where it ends and a Shake.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Effects = require(ReplicatedStorage.Shared.Combat.Juice.Effects)
local Fx = require(script.Parent.Common.Fx)

local Sweep = {}

Sweep.Strikes = { "Sweep" }

function Sweep.Plan(ctx)
	return { Direction = ctx:AimDirection() }
end

-- Where the beam points `alpha` of the way through its sweep.
local function directionAt(view, aim: Vector3, alpha: number): Vector3
	local arc = view:Get("ArcAngle")
	local angle = math.rad(arc / 2 - arc * alpha)
	return CFrame.Angles(0, angle, 0):VectorToWorldSpace(aim)
end

function Sweep.Run(ctx, show)
	local aim = show.Direction
	local sweepTime = ctx:Get("SweepTime")
	local interval = ctx:Get("TickInterval")
	local nextTick = 0
	ctx:SetBusy(true)
	ctx:Lock(true)
	ctx:Animate(sweepTime, function(alpha: number)
		local direction = directionAt(ctx, aim, alpha)
		ctx:Face(direction)
		if alpha * sweepTime >= nextTick then
			nextTick += interval
			ctx:Strike("Sweep", { Origin = ctx.Root.Position, Direction = direction })
		end
	end)
	ctx:Lock(false)
	ctx:SetBusy(false)
end

function Sweep.Show(view, show)
	local aim = show.Direction or view.Root.CFrame.LookVector
	local color = view:Get("Color")
	local length = view:StrikeConfig("Sweep").Length
	local width = view:Get("BeamWidth")
	local flicker = view:Get("FlickerTransparency")
	local sweepTime = view:Get("SweepTime")
	local interval = view:Get("TickInterval")
	local loop = Fx.Sound(view, view:Get("Sound"))
	view.Trove:Add(function()
		Fx.StopSound(loop)
	end)

	local beam = Fx.Part(color, Vector3.one, CFrame.identity, nil, view.Trove)
	local nextShake = 0
	view:Animate(sweepTime, function(alpha: number)
		local from = view:Muzzle()
		local tip = from + directionAt(view, aim, alpha) * length
		Fx.PlaceLine(beam, from, tip, width)
		beam.Transparency = math.random() * flicker
		if alpha * sweepTime >= nextShake then
			nextShake += interval
			Effects.Burst(tip, color, view:Get("SparkParticles"))
			Fx.Shake(view, view:Get("Shake"))
		end
	end)
	beam:Destroy()
end

return Sweep
