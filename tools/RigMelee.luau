--[[
	RigMelee

	Turns an imported melee mesh into the weapon model the combat code
	expects, and swaps it in for ReplicatedStorage.Shared.Assets.Weapons.<WEAPON>.
	The mesh is an Import 3D of <WEAPON>.fbx: one MeshPart named after the
	weapon, blade along +Y, blade width along X, flat facing Z (like the
	placeholders). Not synced by Rojo: set WEAPON, then run it in Edit mode
	(Studio's command bar, or an MCP execute_luau in the Edit DataModel) with
	the import in Workspace. The old model moves to ServerStorage.OldWeaponModels.

	The rig:
	  Handle       invisible part over the grip, the PrimaryPart. WeaponService
	               welds it to the hand (melee weapons use the default Grip).
	  Body         the mesh, WeldConstrained to Handle.
	  TrailBottom  attachments on Handle that SwingTrail draws the swing trail
	  TrailTop     between: just above the guard and near the tip.

	Per weapon, in Handle space (studs, at Length): Grip is the middle of the
	grip measured from the mesh's centre, from the Blender model's bounds (the
	katana's curve moves its centre off the grip's line). GuardY and
	GuardReach are where a wide part is (a sword's crossguard, the Scythe's
	head) and how far it reaches toward -X; a backwards import fails that, or
	finds the part just short of TrailTop wider than half of it.
	HandleSize matches the placeholder's grip part.
]]

local WEAPON = "Sword"

local WEAPONS = {
	Sword = {
		Length = 5.506, Grip = Vector3.new(0, -1.853, 0), HandleSize = Vector3.new(0.3, 1.2, 0.3),
		TrailBottom = Vector3.new(0, 1.0, 0), TrailTop = Vector3.new(0, 4.55, 0),
		GuardY = 0.7, GuardReach = 0.7,
	},
	Katana = {
		-- The blade curves toward +X (the edge faces -X), so the tip's trail point is off-axis,
		-- in the middle of the blade where it narrows into the tip.
		Length = 6.09, Grip = Vector3.new(-0.041, -2.205, 0), HandleSize = Vector3.new(0.3, 1.4, 0.3),
		TrailBottom = Vector3.new(0, 1.02, 0), TrailTop = Vector3.new(0.33, 5.15, 0),
		GuardY = 0.75, GuardReach = 0.3,
	},
	Greatsword = {
		Length = 8.529, Grip = Vector3.new(0, -2.914, 0), HandleSize = Vector3.new(0.3, 1.8, 0.3),
		TrailBottom = Vector3.new(0, 1.6, 0), TrailTop = Vector3.new(0, 7.05, 0),
		GuardY = 1.1, GuardReach = 1.3,
	},
	Scythe = {
		-- The staff runs along +Y; the blade reaches out from its top along -X and curves back
		-- down, so the trail runs from the blade's base to near its tip, and the check's wide part
		-- is the head rather than a crossguard.
		Length = 7.616, Grip = Vector3.new(1.71, -1.188, -0.025), HandleSize = Vector3.new(0.3, 1.4, 0.3),
		TrailBottom = Vector3.new(-0.37, 4.39, 0), TrailTop = Vector3.new(-4.02, 2.93, 0),
		GuardY = 4.45, GuardReach = 1.8,
	},
}

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local spec = WEAPONS[WEAPON]
assert(spec, `RigMelee: no settings for {WEAPON}`)
local weapons = ReplicatedStorage.Shared.Assets.Weapons

local function findImport(): (Model?, MeshPart?)
	for _, child in workspace:GetChildren() do
		if child:IsA("Model") then
			local mesh = child:FindFirstChild(WEAPON, true)
			if mesh and mesh:IsA("MeshPart") then
				return child, mesh
			end
		end
	end
	return nil, nil
end

local import, mesh = findImport()
assert(import and mesh, `RigMelee: no imported model with a {WEAPON} MeshPart in Workspace`)
assert(
	mesh.Size.Y > mesh.Size.X and mesh.Size.Y > mesh.Size.Z,
	"RigMelee: the blade isn't along the mesh's Y; re-export it with export_roblox.py"
)

local recording = ChangeHistoryService:TryBeginRecording("RigMelee")

import:ScaleTo(import:GetScale() * spec.Length / mesh.Size.Y)
local grip = mesh.CFrame * CFrame.new(spec.Grip)

-- How far the mesh reaches sideways (along X) at a point along the blade, in Handle space.
local function reachAt(y: number): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { mesh }
	local from = grip:PointToWorldSpace(Vector3.new(-5, y, 0))
	local hit = workspace:Raycast(from, grip:VectorToWorldSpace(Vector3.xAxis * 10), params)
	return if hit then -grip:PointToObjectSpace(hit.Position).X else 0
end
-- The crossguard is wide and near the grip; the blade near the tip is narrow.
local guard, nearTip = reachAt(spec.GuardY), reachAt(spec.TrailTop.Y - 0.3)
if not (guard > 0.8 * spec.GuardReach and nearTip < 0.5 * spec.GuardReach) then
	if recording then
		ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Cancel)
	end
	error(string.format("RigMelee: the mesh is backwards (guard reach %.2f, near the tip %.2f)", guard, nearTip))
end

local model = Instance.new("Model")
model.Name = WEAPON

local handle = Instance.new("Part")
handle.Name = "Handle"
handle.Size = spec.HandleSize
handle.Transparency = 1
handle.CanCollide = false
handle.Anchored = true
handle.CFrame = grip
handle.Parent = model
model.PrimaryPart = handle

for _, name in { "TrailBottom", "TrailTop" } do
	local attachment = Instance.new("Attachment")
	attachment.Name = name
	attachment.Position = spec[name]
	attachment.Parent = handle
end

mesh.Name = "Body"
mesh.Anchored = true
mesh.CanCollide = false
mesh.Parent = model

local weld = Instance.new("WeldConstraint")
weld.Part0 = handle
weld.Part1 = mesh
weld.Parent = mesh

-- Swap it in, keeping the old model.
local old = weapons:FindFirstChild(WEAPON)
if old then
	model:PivotTo(old:GetPivot())
	local backups = ServerStorage:FindFirstChild("OldWeaponModels")
	if not backups then
		backups = Instance.new("Folder")
		backups.Name = "OldWeaponModels"
		backups.Parent = ServerStorage
	end
	-- A rerun backs up the previous rig too, without replacing the original.
	local n = 1
	while backups:FindFirstChild(old.Name) do
		n += 1
		old.Name = `{WEAPON}_{n}`
	end
	old.Parent = backups
end
model.Parent = weapons
import:Destroy()

if recording then
	ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
end

print(string.format("RigMelee %s: Body %s, guard reach %.2f, near the tip %.2f", WEAPON, tostring(mesh.Size), guard, nearTip))
