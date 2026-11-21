--[[
	Dash (the Katana's Phantom Dash)

	The player dashes DashDistance along the aim in DashTime, stopping short
	of walls (enemies are passed through), and everything on the way is cut
	CutDelay after the dash ends: strike Cut, an Area Line from where the
	dash started.

	Show: Sound; a streak of Color TrailWidth wide following the dash and
	fading over TrailTime; then at the cut a slash SlashWidth wide down the
	whole path (SlashColor) fading over SlashTime, Particles sparks along it, CutSound
	and Shake.

	Flourishes (Common/Flourish; look values in SpecialAttacksConfig): CutArcs
	across the path and PhantomCuts (BladeFlourish) as it is cut.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Effects = require(ReplicatedStorage.Shared.Combat.Juice.Effects)
local Fx = require(script.Parent.Common.Fx)
local Flourish = require(script.Parent.Common.Flourish)
local BladeFlourish = require(script.Parent.Common.BladeFlourish)

local Dash = {}

Dash.Strikes = { "Cut" }

function Dash.Plan(ctx)
	local direction = ctx:AimDirection()
	local start = ctx.Root.Position
	local distance = ctx:ClearDistance(direction, ctx:Get("DashDistance"))
	return { Points = { start, start + direction * distance }, Direction = direction }
end

function Dash.Run(ctx, show)
	local start, finish = show.Points[1], show.Points[2]
	local direction = show.Direction
	local root = ctx.Root
	ctx:SetBusy(true)
	ctx:Lock(true)
	local done = ctx:Animate(ctx:Get("DashTime"), function(alpha: number)
		local position = start:Lerp(finish, alpha)
		root.CFrame = CFrame.lookAt(position, position + direction)
		root.AssemblyLinearVelocity = Vector3.zero
	end)
	ctx:Lock(false)
	ctx:SetBusy(false)
	if done and ctx:Wait(ctx:Get("CutDelay")) then
		ctx:Strike("Cut", { Origin = start, Direction = direction })
	end
end

function Dash.Show(view, show)
	local points = show.Points
	if not points or #points < 2 then
		return
	end
	local start, finish = points[1], points[2]
	local color = view:Get("Color")
	Fx.Sound(view, view:Get("Sound"), start)

	local trail = Fx.Part(color, Vector3.one, CFrame.identity, nil, view.Trove)
	local width = view:Get("TrailWidth")
	view:Animate(view:Get("DashTime"), function(alpha: number)
		Fx.PlaceLine(trail, start, start:Lerp(finish, alpha), width)
	end)
	Fx.FadeOut(trail, view:Get("TrailTime"), { Size = Vector3.new(0, 0, trail.Size.Z) })

	if not view:Wait(view:Get("CutDelay")) then
		return
	end
	local facing = view.Root.CFrame.LookVector
	local path = finish - start
	local along = if path.Magnitude > 0.05 then path.Unit else facing
	local arcs = view:Get("CutArcs")
	if arcs then
		for i = 1, arcs.Count do
			local point = start:Lerp(finish, i / (arcs.Count + 1))
			local frame = CFrame.lookAt(point, point + along) * CFrame.Angles(0, 0, math.rad(i * arcs.Roll))
			Flourish.Arc(frame, arcs.Radius, color, arcs)
		end
	end
	local cuts = view:Get("PhantomCuts")
	if cuts then
		BladeFlourish.PhantomCuts(start, finish, facing, color, cuts)
	end
	-- A dash blocked at once has no path to draw a line along.
	if path.Magnitude > 0.05 then
		Fx.Line(start, finish, view:Get("SlashWidth"), view:Get("SlashColor"), view:Get("SlashTime"))
	end
	for i = 0, 2 do
		Effects.Burst(start:Lerp(finish, (i + 0.5) / 3), color, view:Get("Particles"))
	end
	Fx.Sound(view, view:Get("CutSound"), finish)
	Fx.Shake(view, view:Get("Shake"), finish)
end

return Dash
