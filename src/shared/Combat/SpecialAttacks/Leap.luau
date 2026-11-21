--[[
	Leap (the Greatsword's Earthsplitter)

	The player leaps at the aim, at most LeapDistance away and short of
	walls, LeapHeight high at the top of its arc, lands AirTime later and
	slams: strike Slam, a Burst where they land.

	Show: Sound; a disc of Color the strike's BlastRadius wide on the landing
	spot (TelegraphTransparency) while they're in the air; on landing a ring
	swelling over RingTime, Particles of DustColor, SlamSound, Shake and for
	the user a camera Push.

	Flourishes (Common/Flourish; look values in SpecialAttacksConfig):
	Splinters, Cracks and Earthsplitter (BladeFlourish) on landing.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Effects = require(ReplicatedStorage.Shared.Combat.Juice.Effects)
local Fx = require(script.Parent.Common.Fx)
local Flourish = require(script.Parent.Common.Flourish)
local BladeFlourish = require(script.Parent.Common.BladeFlourish)

local Leap = {}

Leap.Strikes = { "Slam" }

local FLAT = Vector3.new(1, 0, 1)

function Leap.Plan(ctx)
	local origin = ctx.Root.Position
	local point = ctx:AimPoint(ctx:Get("LeapDistance"))
	local flat = (point - origin) * FLAT
	-- Short of walls on the way.
	if flat.Magnitude > 0.5 then
		local clear = ctx:ClearDistance(flat.Unit, flat.Magnitude)
		point = Fx.Ground(origin + flat.Unit * clear)
	end
	return { Point = point }
end

function Leap.Run(ctx, show)
	local root = ctx.Root
	local start = root.Position
	-- The root stays as high over the landing as it stood over the ground.
	local hipHeight = start.Y - Fx.Ground(start).Y
	local landing = show.Point + Vector3.yAxis * hipHeight
	local flat = (landing - start) * FLAT
	local facing = if flat.Magnitude > 0.1 then flat.Unit else root.CFrame.LookVector * FLAT
	local height = ctx:Get("LeapHeight")

	ctx:SetBusy(true)
	ctx:Lock(true)
	local done = ctx:Animate(ctx:Get("AirTime"), function(alpha: number)
		local position = start:Lerp(landing, alpha) + Vector3.yAxis * height * 4 * alpha * (1 - alpha)
		root.CFrame = CFrame.lookAt(position, position + facing)
		root.AssemblyLinearVelocity = Vector3.zero
	end)
	if done then
		ctx:Strike("Slam", { Center = show.Point })
	end
	ctx:Lock(false)
	ctx:SetBusy(false)
end

function Leap.Show(view, show)
	local point = show.Point
	if not point then
		return
	end
	local color = view:Get("Color")
	local radius = view:StrikeConfig("Slam").BlastRadius
	Fx.Sound(view, view:Get("Sound"), point)
	local telegraph = Fx.Disc(point, radius, color, view:Get("TelegraphTransparency"), view.Trove)
	local landed = view:Wait(view:Get("AirTime"))
	telegraph:Destroy()
	if not landed then
		return
	end
	local splinters, cracks, fissures = view:Get("Splinters"), view:Get("Cracks"), view:Get("Earthsplitter")
	if splinters then
		Flourish.Splinters(point, radius, color, splinters)
	end
	if cracks then
		local origin = point + Vector3.yAxis * cracks.Lift
		for i = 1, cracks.Count do
			local angle = i * 2 * math.pi / cracks.Count
			local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
			local side = Vector3.new(-out.Z, 0, out.X)
			local bend = origin + out * radius * cracks.InnerShare
			Fx.Line(origin, bend, cracks.Width, color, cracks.Time)
			Fx.Line(bend, bend + out * radius * cracks.OuterShare + side * cracks.Kink, cracks.TipWidth, color, cracks.TipTime)
		end
	end
	if fissures then
		BladeFlourish.Earthsplitter(point, radius, color, fissures)
	end
	Fx.Ring(point, radius, color, view:Get("RingTime"))
	Effects.Burst(point + Vector3.yAxis, view:Get("DustColor"), view:Get("Particles"))
	Fx.Sound(view, view:Get("SlamSound"), point)
	Fx.Shake(view, view:Get("Shake"), point)
	if view.IsLocal then
		Fx.Push(view:Get("Push"))
	end
end

return Leap
