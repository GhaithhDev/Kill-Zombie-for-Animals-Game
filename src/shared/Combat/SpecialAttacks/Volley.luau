--[[
	Volley (the Pistol's Fan the Hammer, the Grenade Launcher's Cluster
	Barrage, the Rocket Launcher's Missile Swarm)

	Shots shots of strike Shot, ShotInterval apart, through the gun's own
	fire mode with its juice (muzzle flash, recoil, sound). The player stands
	turned to each shot meanwhile. Pattern:
	  EachTarget  each shot at a different enemy within the strike's Range,
	              nearest first, round again when there are fewer; with none,
	              at the aim
	  Spread      the first at the aim, the rest round it in a ring
	              SpreadRadius wide
	The shots draw themselves (and reach teammates as shots do).

	Show: Sound as it starts.
]]

local Fx = require(script.Parent.Common.Fx)

local Volley = {}

Volley.Strikes = { "Shot" }

local FLAT = Vector3.new(1, 0, 1)

-- Enemies within `range` of `origin`, nearest first.
local function inRange(ctx, origin: Vector3, range: number): { any }
	local found = {}
	for _, target in ctx:Targets() do
		local distance = ((target:GetPosition() - origin) * FLAT).Magnitude - (target.Radius or 0)
		if distance <= range then
			table.insert(found, { Target = target, Distance = distance })
		end
	end
	table.sort(found, function(a, b)
		return a.Distance < b.Distance
	end)
	local targets = {}
	for _, entry in found do
		table.insert(targets, entry.Target)
	end
	return targets
end

-- The i-th shot's target and aim point.
local function aimOf(ctx, i: number, targets: { any }, center: Vector3): (any?, Vector3?)
	if ctx:Get("Pattern") == "Spread" then
		if i == 1 then
			return nil, center
		end
		local shots = ctx:Get("Shots")
		local angle = (i - 2) / math.max(shots - 1, 1) * 2 * math.pi
		return nil, center + Vector3.new(math.cos(angle), 0, math.sin(angle)) * ctx:Get("SpreadRadius")
	end
	if #targets > 0 then
		for offset = 0, #targets - 1 do
			local target = targets[(i - 1 + offset) % #targets + 1]
			if target.Alive then
				return target, nil
			end
		end
	end
	local target, point = ctx:Aim()
	return target, point
end

function Volley.Run(ctx)
	local config = ctx:StrikeConfig("Shot")
	local targets = inRange(ctx, ctx.Root.Position, config.Range)
	local center = ctx:AimPoint(config.Range)
	ctx:SetBusy(true)
	for i = 1, ctx:Get("Shots") do
		local target, point = aimOf(ctx, i, targets, center)
		local toward = if target then target:GetPosition() elseif point then point else nil
		if toward then
			ctx:Face(toward - ctx.Root.Position)
		end
		ctx:Strike("Shot", { Target = target, AimPoint = point, Events = true })
		-- Timed from the start, so frame rounding doesn't drift the shots off
		-- the animation's kicks.
		local nextAt = ctx.Start + i * ctx:Get("ShotInterval")
		if i < ctx:Get("Shots") and not ctx:Wait(nextAt - os.clock()) then
			break
		end
	end
	ctx:SetBusy(false)
end

function Volley.Show(view)
	Fx.Sound(view, view:Get("Sound"))
end

return Volley
