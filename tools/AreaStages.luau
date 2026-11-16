--[[
	AreaStages (Edit mode, run once; not synced by Rojo)

	Turns each map area into three stages in a row along the path: the area
	itself, shrunk (half as wide, a fifth shorter), then two copies of it with
	the same props in slightly different shades. Green Fields 1 -> 2 -> 3 ->
	Wet Lands 1 and so on, starting where Green Fields started.

	Reads and rewrites:
	  Workspace.Map.Areas.<Area>             -> <Area>_1, plus <Area>_2 and _3
	  Workspace.Functional.Areas.<Area>      -> the stage boxes, same names
	  Workspace.Functional.AreaEndAt.<Area>  -> a marker at each stage's far edge
	Before shrinking, Cherry Blossom is copied whole to
	Workspace.Map.CutsceneStage (CUTSCENE_OFFSET to the side), because the
	opening cutscene is filmed across its full width. CutsceneConfig.Stage.Origin
	points there.

	How a piece moves, measured from its area's centre (dx across, dz along):
	  - Walls, and anything standing on or behind them, keep their distance
	    from the edge, so the cliffs close in with it.
	  - Flat floor art (sand, water, moss: under FLAT_HEIGHT tall) shrinks with
	    the floor, so it keeps covering the same share of it.
	  - A prop wider than HUGE_SHARE of the area (the Ancient Lands skeleton
	    arch) is scaled by WIDTH_SCALE.
	  - Everything else keeps its size and moves to the same share of the way
	    across and along.
	Folders named "Nests" (Steal an Egg leftovers, under the ground) move with
	stage 1 but aren't copied.

	Run it as one chunk in the Edit DataModel (command bar or MCP execute_luau).
	It stops if Map.Areas already has a "<Area>_1", so it can't run twice.

	Done by hand once after it ran (2026-11-16): the hub's back wall
	(Map.Hub.Walls.FrontWalls) got one more module on each side, 38 studs in
	from the innermost one, so it meets the narrower first stage's cliffs, and
	Map.Hub.StartLine was cut to the first stage's width.
]]

--//Services
local Workspace = game:GetService("Workspace")

--//Settings
local AREAS = {
	"GreenFields",
	"WetLands",
	"SandLands",
	"WildWoods",
	"FrozenLands",
	"LavaLands",
	"OceanDepths",
	"AncientLands",
	"CosmicLands",
	"CherryBlossom",
	"Enchanted Mushroom Forest",
	"Stormpeak Highlands",
}
local STAGES = 3
local WIDTH_SCALE = 0.5 -- new width / old width (local X)
local LENGTH_SCALE = 0.8 -- new length / old length (local Z)
local FLAT_HEIGHT = 4 -- studs: a decoration lower than this is floor art
local HUGE_SHARE = 0.75 -- a decoration wider than this share of the area is scaled down
local EDGE_SLACK = 2 -- studs: a decoration this close to the edge (or past it) counts as on the wall
local CUTSCENE_AREA = "CherryBlossom"
local CUTSCENE_OFFSET = Vector3.new(-1200, 0, 0) -- studs from the original area to its cutscene copy
-- Each copy's shade: hue shift (0-1 turn), then saturation and brightness multipliers.
local SHADES = {
	[2] = { Hue = 0.01, Saturation = 1.08, Value = 0.88 },
	[3] = { Hue = -0.012, Saturation = 0.85, Value = 1.1 },
}

local map = Workspace.Map.Areas
local boxes = Workspace.Functional.Areas
local markers = Workspace.Functional.AreaEndAt

local function stageName(area: string, stage: number): string
	return `{area}_{stage}`
end

-- Things a decoration folder holds, opening sub-folders.
local function units(folder: Instance, list: { Instance }): { Instance }
	for _, child in folder:GetChildren() do
		if child:IsA("Folder") then
			units(child, list)
		else
			table.insert(list, child)
		end
	end
	return list
end

local function bounds(unit: Instance): (CFrame?, Vector3?)
	if unit:IsA("Model") then
		return unit:GetBoundingBox()
	elseif unit:IsA("BasePart") then
		return unit.CFrame, unit.Size
	end
	return nil, nil
end

local function moveBy(unit: Instance, offset: Vector3)
	if unit:IsA("Model") then
		unit:PivotTo(unit:GetPivot() + offset)
	elseif unit:IsA("BasePart") then
		unit.CFrame += offset
	end
end

-- Squashes every part of a floor decoration about the area's centre: its
-- position and its size along each world axis.
local function squashFlat(unit: Instance, centre: Vector3, scale: Vector3)
	local parts = if unit:IsA("BasePart") then { unit } else {}
	for _, d in unit:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(parts, d)
		end
	end
	for _, part in parts do
		local cf = part.CFrame
		local rel = cf.Position - centre
		local size = part.Size
		part.Size = Vector3.new(
			size.X * (cf.RightVector * scale).Magnitude,
			size.Y * (cf.UpVector * scale).Magnitude,
			size.Z * (cf.LookVector * scale).Magnitude
		)
		part.CFrame = cf.Rotation + centre + rel * scale
	end
end

-- Moves one area's folder from its old box to the stage-1 box.
local function shrink(folder: Instance, oldBox: BasePart, newCentre: Vector3)
	local old = oldBox.Position
	local halfW = oldBox.Size.X / 2
	local scale = Vector3.new(WIDTH_SCALE, 1, LENGTH_SCALE)
	local edgeShift = halfW * (1 - WIDTH_SCALE)

	local function wallTarget(position: Vector3): Vector3
		local dx = position.X - old.X
		local dz = position.Z - old.Z
		local dxNew = dx - math.sign(dx) * edgeShift
		return Vector3.new(newCentre.X + dxNew, position.Y, newCentre.Z + dz * LENGTH_SCALE)
	end
	local function scaledTarget(position: Vector3): Vector3
		local rel = position - old
		return Vector3.new(newCentre.X + rel.X * WIDTH_SCALE, position.Y, newCentre.Z + rel.Z * LENGTH_SCALE)
	end

	for _, ground in folder.Ground:GetChildren() do
		if ground:IsA("BasePart") then
			ground.Size = ground.Size * scale
			ground.CFrame = ground.CFrame.Rotation + scaledTarget(ground.Position)
		end
	end

	for _, side in folder.Walls:GetChildren() do
		for _, unit in units(side, {}) do
			local cf = bounds(unit)
			if cf then
				moveBy(unit, wallTarget(cf.Position) - cf.Position)
			end
		end
	end

	for _, groupName in { "Decorations", "Nests" } do
		local group = folder:FindFirstChild(groupName)
		if not group then
			continue
		end
		for _, unit in units(group, {}) do
			local cf, size = bounds(unit)
			if not cf or not size then
				continue
			end
			local dx = math.abs(cf.X - old.X)
			if dx > halfW - EDGE_SLACK then
				moveBy(unit, wallTarget(cf.Position) - cf.Position)
			elseif size.Y < FLAT_HEIGHT then
				squashFlat(unit, old, scale)
				moveBy(unit, (newCentre - old) * Vector3.new(1, 0, 1))
			else
				if size.X > oldBox.Size.X * HUGE_SHARE and unit:IsA("Model") then
					unit:ScaleTo(unit:GetScale() * WIDTH_SCALE)
					cf = unit:GetBoundingBox()
				end
				moveBy(unit, scaledTarget(cf.Position) - cf.Position)
			end
		end
	end
end

local function shade(color: Color3, spec): Color3
	local h, s, v = color:ToHSV()
	return Color3.fromHSV((h + spec.Hue) % 1, math.clamp(s * spec.Saturation, 0, 1), math.clamp(v * spec.Value, 0, 1))
end

local function recolor(root: Instance, spec)
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") then
			d.Color = shade(d.Color, spec)
		elseif d:IsA("Decal") then -- Textures are Decals
			d.Color3 = shade(d.Color3, spec)
		end
	end
end

local function removeNests(root: Instance)
	for _, d in root:GetDescendants() do
		if d:IsA("Folder") and d.Name == "Nests" and d.Parent then
			d:Destroy()
		end
	end
end

------------------------------------------------------------------------

assert(not map:FindFirstChild(stageName(AREAS[1], 1)), "AreaStages has already run on this place")
for _, area in AREAS do
	assert(map:FindFirstChild(area) and boxes:FindFirstChild(area) and markers:FindFirstChild(area), `missing parts for {area}`)
end

-- The cutscene's own full-size copy of its area, before anything shrinks.
local stageFolder = Instance.new("Folder")
stageFolder.Name = "CutsceneStage"
local cutsceneCopy = map[CUTSCENE_AREA]:Clone()
removeNests(cutsceneCopy)
for _, d in cutsceneCopy:GetDescendants() do
	if d:IsA("BasePart") then
		d.CFrame += CUTSCENE_OFFSET
	end
end
cutsceneCopy.Parent = stageFolder
stageFolder.Parent = Workspace.Map

local first = boxes[AREAS[1]]
local cursorZ = first.Position.Z + first.Size.Z / 2 -- the path's start: the front (+Z) of the first area
local report = {}

for _, area in AREAS do
	local folder = map[area]
	local box = boxes[area]
	local marker = markers[area]
	local newSize = box.Size * Vector3.new(WIDTH_SCALE, 1, LENGTH_SCALE)

	local centres = {}
	for stage = 1, STAGES do
		centres[stage] = Vector3.new(box.Position.X, box.Position.Y, cursorZ - newSize.Z / 2)
		cursorZ -= newSize.Z
	end

	shrink(folder, box, centres[1])
	folder.Name = stageName(area, 1)

	for stage = 2, STAGES do
		local copy = folder:Clone()
		removeNests(copy)
		local offset = centres[stage] - centres[1]
		for _, d in copy:GetDescendants() do
			if d:IsA("BasePart") then
				d.CFrame += offset
			end
		end
		recolor(copy, SHADES[stage])
		copy.Name = stageName(area, stage)
		copy.Parent = map
	end

	for stage = 1, STAGES do
		local stageBox = if stage == 1 then box else box:Clone()
		stageBox.Size = newSize
		stageBox.CFrame = box.CFrame.Rotation + centres[stage]
		stageBox.Name = stageName(area, stage)
		stageBox.Parent = boxes

		local stageMarker = if stage == 1 then marker else marker:Clone()
		local farEdge = centres[stage].Z - newSize.Z / 2
		stageMarker.CFrame = marker.CFrame.Rotation + Vector3.new(marker.Position.X, marker.Position.Y, farEdge)
		stageMarker.Name = stageName(area, stage)
		stageMarker.Parent = markers
	end

	table.insert(report, `{area}: {math.round(newSize.X)} x {math.round(newSize.Z)}, centres z {math.round(centres[1].Z)} / {math.round(centres[2].Z)} / {math.round(centres[3].Z)}`)
	task.wait()
end

return table.concat(report, "\n")
