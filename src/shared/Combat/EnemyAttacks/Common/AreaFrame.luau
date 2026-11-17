--[[
	AreaFrame

	The fight's area as plain numbers, for attacks that cover the whole of it
	(Grid, Flood): its middle on the floor, its two flat axes and its size.
	The server builds one from the area's box (context.Bounds) into the
	attack's plan, so clients, which may not have the box streamed in, place
	everything the same.

	  FromBounds(bounds) -> Area           server: the plan's copy
	  Point(area, x, z) -> Vector3          flat world point, x across the
	                                        area's width (its local X), z
	                                        along its length (its local Z)
	  ToLocal(area, point) -> (x, z)        the other way
	  Right(area), Back(area) -> Vector3    its flat X and Z axes
	  Reach(seconds) -> number              studs a player can run in that
	                                        long, with AREA_ATTACKS.REACH_SHARE
	                                        to spare: how far a safe spot may
	                                        be from where they stand when it's
	                                        shown
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local UP = Vector3.yAxis

export type Area = { X: number, Z: number, RX: number, RZ: number, BX: number, BZ: number, W: number, L: number }

local AreaFrame = {}

function AreaFrame.FromBounds(bounds): Area
	local cframe: CFrame = bounds.CFrame
	local right = (cframe.XVector * Vector3.new(1, 0, 1)).Unit
	-- The box's own +Z, kept square to `right` on the flat.
	local back = right:Cross(UP)
	return {
		X = cframe.Position.X,
		Z = cframe.Position.Z,
		RX = right.X,
		RZ = right.Z,
		BX = back.X,
		BZ = back.Z,
		W = bounds.Size.X,
		L = bounds.Size.Z,
	}
end

function AreaFrame.Right(area: Area): Vector3
	return Vector3.new(area.RX, 0, area.RZ)
end

function AreaFrame.Back(area: Area): Vector3
	return Vector3.new(area.BX, 0, area.BZ)
end

function AreaFrame.Point(area: Area, x: number, z: number): Vector3
	return Vector3.new(area.X, 0, area.Z) + AreaFrame.Right(area) * x + AreaFrame.Back(area) * z
end

function AreaFrame.ToLocal(area: Area, point: Vector3): (number, number)
	local offset = (point - Vector3.new(area.X, point.Y, area.Z)) * Vector3.new(1, 0, 1)
	return offset:Dot(AreaFrame.Right(area)), offset:Dot(AreaFrame.Back(area))
end

function AreaFrame.Reach(seconds: number): number
	return StarterPlayer.CharacterWalkSpeed * seconds * EnemyAttacksConfig.AREA_ATTACKS.REACH_SHARE
end

return AreaFrame
