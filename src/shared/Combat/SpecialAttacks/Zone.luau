--[[
	Zone (the Flamethrower's Ring of Fire, the Tesla Gun's Storm Field)

	A field round the player for Duration, while they keep fighting: every
	TickInterval, strike Tick (a Burst). Target:
	  Self         bursts on the player, hitting everything in its
	               BlastRadius (the ring)
	  RandomEnemy  bursts on one enemy picked at random within Radius of the
	               player (a zap), drawn as a lightning bolt from BoltHeight
	               above it, with ZapSound

	Show: Sound, looped till it ends; a disc of Color (RingTransparency) the
	field's size following the player. Style Fire throws Embers puffs of
	EmberParticles off its edge each tick; Style Storm drops Bolts bolts somewhere in it each
	tick on teammates' screens (the user sees the real zaps).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Effects = require(ReplicatedStorage.Shared.Combat.Juice.Effects)
local Lightning = require(ReplicatedStorage.Shared.Combat.Lightning)
local Fx = require(script.Parent.Common.Fx)

local Zone = {}

Zone.Strikes = { "Tick" }

local FLAT = Vector3.new(1, 0, 1)
local UP = Vector3.yAxis

-- The field's radius: the ring's blast, or how far a zap reaches.
local function radiusOf(view): number
	return if view:Get("Target") == "RandomEnemy" then view:Get("Radius") else view:StrikeConfig("Tick").BlastRadius
end

local function randomEnemy(ctx, random: Random): any?
	local origin = ctx.Root.Position
	local radius = ctx:Get("Radius")
	local near = {}
	for _, target in ctx:Targets() do
		if ((target:GetPosition() - origin) * FLAT).Magnitude - (target.Radius or 0) <= radius then
			table.insert(near, target)
		end
	end
	return if #near > 0 then near[random:NextInteger(1, #near)] else nil
end

local function tick(ctx, random: Random)
	if ctx:Get("Target") ~= "RandomEnemy" then
		ctx:Strike("Tick", { Center = ctx.Root.Position })
		return
	end
	local target = randomEnemy(ctx, random)
	if not target then
		return
	end
	local point = target:GetPosition()
	if ctx:Strike("Tick", { Center = point }) then
		Lightning.Strike({ point + UP * ctx:Get("BoltHeight"), point })
		Fx.Sound(ctx, ctx:Get("ZapSound"), point)
	end
end

function Zone.Run(ctx)
	local random = Random.new()
	local ticks = math.floor(ctx:Get("Duration") / ctx:Get("TickInterval"))
	for _ = 1, ticks do
		tick(ctx, random)
		if not ctx:Wait(ctx:Get("TickInterval")) then
			return
		end
	end
end

-- A random point `radius` from `center` (its edge) or within it.
local function around(center: Vector3, radius: number, random: Random, onEdge: boolean): Vector3
	local angle = random:NextNumber() * 2 * math.pi
	local out = if onEdge then radius else radius * math.sqrt(random:NextNumber())
	return center + Vector3.new(math.cos(angle), 0, math.sin(angle)) * out
end

function Zone.Show(view)
	local radius = radiusOf(view)
	local color = view:Get("Color")
	local random = Random.new()
	local root = view.Root
	local loop = Fx.Sound(view, view:Get("Sound"))
	view.Trove:Add(function()
		Fx.StopSound(loop)
	end)

	local disc = Fx.Disc(Fx.Ground(root.Position), radius, color, view:Get("RingTransparency"), view.Trove)
	view.Trove:Connect(RunService.Heartbeat, function()
		disc.CFrame = Fx.DiscCFrame(Fx.Ground(root.Position))
	end)

	local storm = view:Get("Style") == "Storm"
	local ticks = math.floor(view:Get("Duration") / view:Get("TickInterval"))
	for _ = 1, ticks do
		local center = Fx.Ground(root.Position)
		if storm then
			if not view.IsLocal then
				for _ = 1, view:Get("Bolts") do
					local point = around(center, radius, random, false)
					Lightning.Strike({ point + UP * view:Get("BoltHeight"), point })
				end
			end
		else
			for _ = 1, view:Get("Embers") do
				Effects.Burst(around(center, radius, random, true) + UP, color, view:Get("EmberParticles"))
			end
		end
		if not view:Wait(view:Get("TickInterval")) then
			return
		end
	end
end

return Zone
