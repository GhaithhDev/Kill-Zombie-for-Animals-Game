--[[
	Singularity (the Plasma Cannon's Singularity)

	An orb flies from the muzzle to the aim (at most Range away) at
	OrbSpeed and becomes a black hole: for PullTime it drags enemies toward
	it, strike Pull (a Burst with Pull) every PullInterval, then it bursts,
	strike Detonate. The player keeps fighting meanwhile.

	Show: Sound; the orb (Color, OrbSize across); then the hole: a dark ball
	(HoleColor) HoleLift up, swelling to HoleSize inside a disc of Color the Pull's
	BlastRadius wide (SwirlTransparency) turning SwirlTurnsPerSecond, with
	PullSound; then BurstSound, a fireball the Detonate's BlastRadius fading
	over FireballTime with Particles sparks, a ring and Shake.

	Flourishes (Common/Flourish; look values in SpecialAttacksConfig):
	OrbitArcs round the hole through the pull.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Effects = require(ReplicatedStorage.Shared.Combat.Juice.Effects)
local Fx = require(script.Parent.Common.Fx)
local Flourish = require(script.Parent.Common.Flourish)

local Singularity = {}

Singularity.Strikes = { "Pull", "Detonate" }

function Singularity.Plan(ctx)
	return { Point = ctx:AimPoint(ctx:Get("Range")) }
end

-- Seconds from the muzzle to the point.
local function flightTime(view, point: Vector3): number
	return (point - view:Muzzle()).Magnitude / view:Get("OrbSpeed")
end

function Singularity.Run(ctx, show)
	local point = show.Point
	if not ctx:Wait(flightTime(ctx, point)) then
		return
	end
	local pulls = math.floor(ctx:Get("PullTime") / ctx:Get("PullInterval"))
	for _ = 1, pulls do
		ctx:Strike("Pull", { Center = point })
		if not ctx:Wait(ctx:Get("PullInterval")) then
			return
		end
	end
	ctx:Strike("Detonate", { Center = point })
end

function Singularity.Show(view, show)
	local point = show.Point
	if not point then
		return
	end
	local color = view:Get("Color")
	local hole = point + Vector3.yAxis * view:Get("HoleLift")
	Fx.Sound(view, view:Get("Sound"))

	local from = view:Muzzle()
	local orb = Fx.Part(color, Vector3.one * view:Get("OrbSize"), CFrame.new(from), Enum.PartType.Ball, view.Trove)
	if not view:Animate(flightTime(view, point), function(alpha: number)
		orb.CFrame = CFrame.new(from:Lerp(hole, alpha))
	end) then
		return
	end
	orb:Destroy()

	local pullRadius = view:StrikeConfig("Pull").BlastRadius
	local ball = Fx.Part(view:Get("HoleColor"), Vector3.one, CFrame.new(hole), Enum.PartType.Ball, view.Trove)
	local swirl = Fx.Disc(point, pullRadius, color, view:Get("SwirlTransparency"), view.Trove)
	local pullSound = Fx.Sound(view, view:Get("PullSound"), point)
	view.Trove:Add(function()
		Fx.StopSound(pullSound)
	end)
	local turns = view:Get("SwirlTurnsPerSecond")
	local pullTime = view:Get("PullTime")
	local holeSize = view:Get("HoleSize")
	local orbit = view:Get("OrbitArcs")
	local nextOrbit = 0
	if not view:Animate(pullTime, function(alpha: number)
		if orbit and alpha >= nextOrbit then
			nextOrbit += orbit.Every
			local frame = CFrame.new(hole) * CFrame.Angles(math.rad(orbit.TiltX), math.rad(orbit.Spin * alpha), math.rad(orbit.TiltZ))
			local share = orbit.StartShare + (orbit.EndShare - orbit.StartShare) * alpha
			Flourish.Arc(frame, holeSize * share, color, orbit)
		end
		ball.Size = Vector3.one * holeSize * math.min(1, alpha * 4)
		swirl.CFrame = Fx.DiscCFrame(point) * CFrame.Angles(alpha * pullTime * turns * 2 * math.pi, 0, 0)
	end) then
		return
	end
	ball:Destroy()
	swirl:Destroy()
	Fx.StopSound(pullSound)

	local blastRadius = view:StrikeConfig("Detonate").BlastRadius
	Effects.Fireball(hole, blastRadius, color, view:Get("FireballTime"), view:Get("Particles"))
	Fx.Ring(point, blastRadius, color, view:Get("FireballTime"))
	Fx.Sound(view, view:Get("BurstSound"), point)
	Fx.Shake(view, view:Get("Shake"), point)
end

return Singularity
