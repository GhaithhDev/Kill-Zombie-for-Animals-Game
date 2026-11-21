--[[
	Haul (the Harpoon Gun's Grand Haul)

	The player stands turned along the aim and fires a harpoon on a rope. It
	flies the strike's Length at FlySpeed, and as it gets there everything on
	its line is struck and dragged in: strike Haul, an Area Line with Pull.
	It reels back at ReelSpeed.

	Show: Sound; a harpoon head of Color (HeadSize) on a rope RopeWidth wide
	from the muzzle, out and back; at the far end HitSound, Particles and
	Shake.

	Flourishes (Common/Flourish; look values in SpecialAttacksConfig): TipArc
	and TipRipples where the head lands.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Effects = require(ReplicatedStorage.Shared.Combat.Juice.Effects)
local Fx = require(script.Parent.Common.Fx)
local Flourish = require(script.Parent.Common.Flourish)

local Haul = {}

Haul.Strikes = { "Haul" }

function Haul.Plan(ctx)
	return { Direction = ctx:AimDirection(), Point = ctx.Root.Position }
end

local function flightTime(view): number
	return view:StrikeConfig("Haul").Length / view:Get("FlySpeed")
end

local function reelTime(view): number
	return view:StrikeConfig("Haul").Length / view:Get("ReelSpeed")
end

function Haul.Run(ctx, show)
	local direction = show.Direction
	ctx:SetBusy(true)
	ctx:Face(direction)
	if ctx:Wait(flightTime(ctx)) then
		ctx:Strike("Haul", { Origin = show.Point, Direction = direction })
		ctx:Wait(reelTime(ctx))
	end
	ctx:SetBusy(false)
end

function Haul.Show(view, show)
	local direction = show.Direction or view.Root.CFrame.LookVector
	local color = view:Get("Color")
	local length = view:StrikeConfig("Haul").Length
	local width = view:Get("RopeWidth")
	Fx.Sound(view, view:Get("Sound"))

	local head = Fx.Part(color, view:Get("HeadSize"), CFrame.identity, nil, view.Trove)
	local rope = Fx.Part(color, Vector3.one, CFrame.identity, nil, view.Trove)
	local function place(out: number)
		local from = view:Muzzle()
		local tip = from + direction * out
		head.CFrame = CFrame.lookAt(tip, tip + direction)
		Fx.PlaceLine(rope, from, tip, width)
	end

	local reached = view:Animate(flightTime(view), function(alpha: number)
		place(length * alpha)
	end)
	if not reached then
		return
	end
	local tip = view:Muzzle() + direction * length
	local tipArc, ripples = view:Get("TipArc"), view:Get("TipRipples")
	local plane = Flourish.Across(tip, direction)
	if tipArc then
		Flourish.Arc(plane, tipArc.Radius, tipArc.Color or color, tipArc)
	end
	if ripples then
		for i = 1, ripples.Count do
			local radius = ripples.Radius - i * ripples.RadiusStep
			Flourish.Arc(plane * CFrame.new(0, i * ripples.Spacing, 0), radius, ripples.Color or color, ripples)
		end
	end
	Effects.Burst(tip, color, view:Get("Particles"))
	Fx.Sound(view, view:Get("HitSound"), tip)
	Fx.Shake(view, view:Get("Shake"), tip)
	view:Animate(reelTime(view), function(alpha: number)
		place(length * (1 - alpha))
	end)
end

return Haul
