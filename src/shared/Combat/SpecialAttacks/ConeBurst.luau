--[[
	ConeBurst (the Shotgun's Dragon's Breath)

	A blast of fire in a cone along the aim, with the gun's own shot juice:
	strike Breath, an Area Cone from where the player stands (turned along
	it for FaceTime). The fire then
	keeps burning there: strike Burn over the same cone, BurnTicks times,
	BurnInterval apart.

	Show: Sound and Shake; Fireballs fireballs of Color racing out along the
	cone FireballStagger apart, each FireballWidthShare of the cone's width
	there (at least FireballMinRadius) with FireballParticles sparks, fading
	over FireballTime; then every BurnInterval,
	EmberParticles embers somewhere in it.

	Flourishes (Common/Flourish; look values in SpecialAttacksConfig):
	FireballArc round each fireball.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Effects = require(ReplicatedStorage.Shared.Combat.Juice.Effects)
local Fx = require(script.Parent.Common.Fx)
local Flourish = require(script.Parent.Common.Flourish)

local ConeBurst = {}

ConeBurst.Strikes = { "Breath", "Burn" }

function ConeBurst.Plan(ctx)
	return { Direction = ctx:AimDirection(), Point = ctx.Root.Position }
end

function ConeBurst.Run(ctx, show)
	local direction, origin = show.Direction, show.Point
	ctx:SetBusy(true)
	ctx:Face(direction)
	ctx:Strike("Breath", { Origin = origin, Direction = direction, Events = true })
	ctx:Wait(ctx:Get("FaceTime"))
	ctx:SetBusy(false)
	for _ = 1, ctx:Get("BurnTicks") do
		if not ctx:Wait(ctx:Get("BurnInterval")) then
			return
		end
		ctx:Strike("Burn", { Origin = origin, Direction = direction })
	end
end

-- A random point in the cone, `share` of the way out at most.
local function pointIn(origin: Vector3, direction: Vector3, range: number, angle: number, share: number, random: Random): Vector3
	local turn = math.rad((random:NextNumber() - 0.5) * angle)
	local out = range * share * (0.35 + 0.65 * random:NextNumber())
	return origin + CFrame.Angles(0, turn, 0):VectorToWorldSpace(direction) * out
end

function ConeBurst.Show(view, show)
	local direction = show.Direction or view.Root.CFrame.LookVector
	local origin = show.Point or view.Root.Position
	local config = view:StrikeConfig("Breath")
	local color = view:Get("Color")
	local random = Random.new()
	Fx.Sound(view, view:Get("Sound"), origin)
	Fx.Shake(view, view:Get("Shake"), origin)

	local count = view:Get("Fireballs")
	local halfWidth = math.tan(math.rad(config.ConeAngle / 2))
	for i = 1, count do
		local out = config.Range * i / count
		local point = origin + direction * out
		local radius = math.max(view:Get("FireballMinRadius"), out * halfWidth * view:Get("FireballWidthShare"))
		local arc = view:Get("FireballArc")
		if arc then
			Flourish.Arc(Flourish.Across(point, direction, i * arc.Roll), radius * arc.RadiusShare, color, arc)
		end
		Effects.Fireball(point, radius, color, view:Get("FireballTime"), view:Get("FireballParticles"))
		if not view:Wait(view:Get("FireballStagger")) then
			return
		end
	end
	for _ = 1, view:Get("BurnTicks") do
		if not view:Wait(view:Get("BurnInterval")) then
			return
		end
		local point = pointIn(origin, direction, config.Range, config.ConeAngle, 1, random)
		Effects.Burst(point, color, view:Get("EmberParticles"))
	end
end

return ConeBurst
