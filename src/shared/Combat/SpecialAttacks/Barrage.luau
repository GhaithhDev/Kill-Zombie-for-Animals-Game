--[[
	Barrage (the Apocalypse Minigun's Armageddon)

	Shells shells rain down over Duration within Radius of where the player
	stood: TargetShare of them on enemies there (picked as it starts), the
	rest anywhere in it. Each appears DropHeight up, falls for FallTime and
	bursts where it lands: strike Shell (a Burst). The landing points are
	picked at the start (Plan) so teammates see the same rain. The player
	keeps fighting meanwhile.

	Show: Sound as it starts; for each shell a warning disc of Color
	(WarnTransparency) the strike's BlastRadius wide while it falls, the
	shell (ShellSize) dropping onto it, then a fireball fading over
	FireballTime with Particles sparks, BurstSound and a shake (LocalShake
	for the user, less for teammates).

	Flourishes (Common/Flourish; look values in SpecialAttacksConfig):
	BurstSplinters and BurstArc at each burst.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Effects = require(ReplicatedStorage.Shared.Combat.Juice.Effects)
local Fx = require(script.Parent.Common.Fx)
local Flourish = require(script.Parent.Common.Flourish)

local Barrage = {}

Barrage.Strikes = { "Shell" }

local FLAT = Vector3.new(1, 0, 1)

function Barrage.Plan(ctx)
	local origin = ctx.Root.Position
	local radius = ctx:Get("Radius")
	local random = Random.new()
	local near = {}
	for _, target in ctx:Targets() do
		if ((target:GetPosition() - origin) * FLAT).Magnitude <= radius then
			table.insert(near, target)
		end
	end
	local points = {}
	for _ = 1, ctx:Get("Shells") do
		local point
		if #near > 0 and random:NextNumber() < ctx:Get("TargetShare") then
			point = near[random:NextInteger(1, #near)]:GetPosition()
		else
			local angle = random:NextNumber() * 2 * math.pi
			local out = radius * math.sqrt(random:NextNumber())
			point = origin + Vector3.new(math.cos(angle), 0, math.sin(angle)) * out
		end
		table.insert(points, Fx.Ground(point))
	end
	return { Points = points }
end

-- When shell `i` of `count` starts to fall, in seconds from the start.
local function dropAt(view, i: number, count: number): number
	local spread = math.max(view:Get("Duration") - view:Get("FallTime"), 0)
	return if count > 1 then spread * (i - 1) / (count - 1) else 0
end

function Barrage.Run(ctx, show)
	local points = show.Points
	local fallTime = ctx:Get("FallTime")
	local elapsed = 0
	for i, point in points do
		local landAt = dropAt(ctx, i, #points) + fallTime
		if not ctx:Wait(landAt - elapsed) then
			return
		end
		elapsed = landAt
		ctx:Strike("Shell", { Center = point })
	end
end

local function dropShell(view, point: Vector3)
	local color = view:Get("Color")
	local radius = view:StrikeConfig("Shell").BlastRadius
	local top = point + Vector3.yAxis * view:Get("DropHeight")
	local warning = Fx.Disc(point, radius, color, view:Get("WarnTransparency"), view.Trove)
	local shell = Fx.Part(color, Vector3.one * view:Get("ShellSize"), CFrame.new(top), Enum.PartType.Ball, view.Trove)
	local landed = view:Animate(view:Get("FallTime"), function(alpha: number)
		shell.CFrame = CFrame.new(top:Lerp(point, alpha * alpha))
	end)
	warning:Destroy()
	shell:Destroy()
	if not landed then
		return
	end
	local splinters, arc = view:Get("BurstSplinters"), view:Get("BurstArc")
	if splinters then
		Flourish.Splinters(point, radius, color, splinters)
	end
	if arc then
		Flourish.Arc(CFrame.new(point + Vector3.yAxis * arc.Lift), radius * arc.RadiusShare, color, arc)
	end
	Effects.Fireball(point + Vector3.yAxis, radius, color, view:Get("FireballTime"), view:Get("Particles"))
	Fx.Sound(view, view:Get("BurstSound"), point)
	Fx.Shake(view, view:Get("LocalShake"), point)
end

function Barrage.Show(view, show)
	local points = show.Points
	if not points then
		return
	end
	Fx.Sound(view, view:Get("Sound"))
	local elapsed = 0
	for i, point in points do
		local startAt = dropAt(view, i, #points)
		if not view:Wait(startAt - elapsed) then
			return
		end
		elapsed = startAt
		task.spawn(dropShell, view, point)
	end
	-- Past the last shell's landing, so the session can't end under it.
	view:Wait(view:Get("FallTime") + view:Get("FireballTime"))
end

return Barrage
