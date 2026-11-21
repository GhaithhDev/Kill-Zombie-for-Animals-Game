--[[
	Railshot (the Rifle's Railshot)

	The player stands still, turned along the aim, charging for ChargeTime;
	then one shot goes through everything in a line: strike Rail, an Area
	Line from where they stand. Time slows on it for the user (SlowMo:
	{ Scale, Hold, Ease }).

	Show: ChargeSound and the gun glowing Color (ChargeGlowTransparency)
	through the charge, with
	ChargeBursts puffs of ChargeParticles at the muzzle; then Sound, a beam
	of Color BeamWidth wide the strike's Length long fading over BeamTime,
	SparkParticles at the muzzle, and Shake.

	Flourishes (Common/Flourish; look values in SpecialAttacksConfig):
	RailArcs round the rail.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Effects = require(ReplicatedStorage.Shared.Combat.Juice.Effects)
local JuiceDirector = require(ReplicatedStorage.Shared.Combat.Juice.JuiceDirector)
local Tint = require(ReplicatedStorage.Shared.Combat.Juice.Tint)
local Fx = require(script.Parent.Common.Fx)
local Flourish = require(script.Parent.Common.Flourish)

local Railshot = {}

Railshot.Strikes = { "Rail" }

function Railshot.Plan(ctx)
	return { Direction = ctx:AimDirection() }
end

function Railshot.Run(ctx, show)
	local direction = show.Direction
	ctx:SetBusy(true)
	ctx:Lock(true)
	local charged = ctx:Animate(ctx:Get("ChargeTime"), function()
		ctx:Face(direction)
	end)
	if charged then
		ctx:Strike("Rail", { Origin = ctx.Root.Position, Direction = direction })
		local slowMo = ctx:Get("SlowMo")
		if slowMo then
			JuiceDirector.SlowMo(slowMo.Scale, slowMo.Hold, slowMo.Ease)
		end
		ctx:Wait(ctx:Get("BeamTime"))
	end
	ctx:Lock(false)
	ctx:SetBusy(false)
end

function Railshot.Show(view, show)
	local direction = show.Direction or view.Root.CFrame.LookVector
	local color = view:Get("Color")
	local model = view.Weapon and view.Weapon.Model
	Fx.Sound(view, view:Get("ChargeSound"))
	if model then
		Tint.SetGlow(model, color, view:Get("ChargeGlowTransparency"))
		view.Trove:Add(function()
			Tint.SetGlow(model, nil)
		end)
	end
	local bursts = view:Get("ChargeBursts")
	local chargeTime = view:Get("ChargeTime")
	for _ = 1, bursts do
		Effects.Burst(view:Muzzle(), color, view:Get("ChargeParticles"))
		if not view:Wait(chargeTime / bursts) then
			return
		end
	end
	if model then
		Tint.SetGlow(model, nil)
	end

	local from = view:Muzzle()
	local length = view:StrikeConfig("Rail").Length
	local arcs = view:Get("RailArcs")
	for i = 1, if arcs then arcs.Count else 0 do
		local point = from + direction * (length * i / (arcs.Count + 1))
		Flourish.Arc(Flourish.Across(point, direction), arcs.Radius + i * arcs.RadiusStep, color, arcs)
	end
	Fx.Line(from, from + direction * length, view:Get("BeamWidth"), color, view:Get("BeamTime"))
	Effects.Burst(from, color, view:Get("SparkParticles"))
	Fx.Sound(view, view:Get("Sound"))
	Fx.Shake(view, view:Get("Shake"))
end

return Railshot
