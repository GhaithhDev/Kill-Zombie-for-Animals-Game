--[[
	RigGun

	Turns an imported gun mesh into the weapon model the combat code expects,
	and swaps it in for ReplicatedStorage.Shared.Assets.Weapons.<GUN>. The
	mesh is an Import 3D of <GUN>.fbx: one MeshPart named after the gun, with
	its barrel along +Y and its top toward +Z. Not synced by Rojo: set GUN,
	then run it in Edit mode (Studio's command bar, or an MCP execute_luau in
	the Edit DataModel) with the import in Workspace. The old model moves to
	ServerStorage.OldWeaponModels. The Minigun has its own script,
	RigMinigun, for its spinning barrels.

	The rig:
	  Handle  small invisible part at the grip point, the PrimaryPart.
	          WeaponService welds it to the hand, so its origin is where the
	          hand holds the gun.
	  Body    the mesh, WeldConstrained to Handle.
	  Muzzle  attachment on Handle at the bore.

	Per gun: Length scales the mesh. Grip and Muzzle are points on the mesh
	as fractions of its size from its centre (Y along the barrel, Z up),
	measured on the Blender model. Each Grip matches the placeholder's grip
	point, so the hold poses in GunPoses still fit.
]]

local GUN = "SubmachineGun"

local GUNS = {
	-- Grip in the middle of the pistol grip; scaled to the placeholder's length.
	Pistol = { Length = 1.95, Grip = Vector3.new(0, -0.263, -0.160), Muzzle = Vector3.new(0, 0.5, 0.333) },
	-- Grip under the receiver, 0.8 below the barrel axis, like the placeholder.
	Shotgun = { Length = 4.71, Grip = Vector3.new(0, -0.139, -0.369), Muzzle = Vector3.new(0, 0.5, 0.287) },
	-- Grip in the middle of the pistol grip, like the placeholder. The charging handle on the
	-- right side moves the mesh's centre right of the barrel, hence the -0.1 in X.
	Rifle = { Length = 5.456, Grip = Vector3.new(-0.1, -0.133, -0.247), Muzzle = Vector3.new(-0.1, 0.5, 0.205) },
	-- Laid out like the Rifle: grip in the middle of the pistol grip, barrel axis 0.75 above it.
	-- The bolt knob on the right side moves the mesh's centre right of the barrel.
	SniperRifle = { Length = 7.006, Grip = Vector3.new(-0.269, -0.150, -0.264), Muzzle = Vector3.new(-0.269, 0.5, 0.157) },
	-- Grip in the middle of the pistol grip, barrel axis 0.7 above it. The charging handle on the
	-- left side moves the mesh's centre left of the barrel, hence the +X.
	SubmachineGun = { Length = 3.92, Grip = Vector3.new(0.103, -0.074, -0.183), Muzzle = Vector3.new(0.103, 0.5, 0.168) },
}

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local HANDLE_SIZE = Vector3.new(0.3, 0.45, 0.9)

local spec = GUNS[GUN]
assert(spec, `RigGun: no settings for {GUN}`)
local weapons = ReplicatedStorage.Shared.Assets.Weapons

local function findImport(): (Model?, MeshPart?)
	for _, child in workspace:GetChildren() do
		if child:IsA("Model") then
			local mesh = child:FindFirstChild(GUN, true)
			if mesh and mesh:IsA("MeshPart") then
				return child, mesh
			end
		end
	end
	return nil, nil
end

-- Where the mesh's underside is at a point along its length, in its own space.
local function bottomAt(mesh: MeshPart, y: number): number?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { mesh }
	local origin = mesh.CFrame:PointToWorldSpace(Vector3.new(0, y, -mesh.Size.Z))
	local hit = workspace:Raycast(origin, mesh.CFrame:VectorToWorldSpace(Vector3.new(0, 0, 2 * mesh.Size.Z)), params)
	return hit and mesh.CFrame:PointToObjectSpace(hit.Position).Z
end

local import, mesh = findImport()
assert(import and mesh, `RigGun: no imported model with a {GUN} MeshPart in Workspace`)
assert(
	mesh.Size.Y > mesh.Size.X and mesh.Size.Y > mesh.Size.Z,
	"RigGun: the mesh's barrel isn't along its Y; re-export it with export_roblox.py"
)
-- The grip or stock hangs down at the back: the underside is lower at -Y than at +Y.
local back, front = bottomAt(mesh, -0.3 * mesh.Size.Y), bottomAt(mesh, 0.4 * mesh.Size.Y)
assert(back and front and back < front, "RigGun: the mesh is upside down or backwards")

local recording = ChangeHistoryService:TryBeginRecording("RigGun")

import:ScaleTo(import:GetScale() * spec.Length / mesh.Size.Y)
local size = mesh.Size

local model = Instance.new("Model")
model.Name = GUN

local handle = Instance.new("Part")
handle.Name = "Handle"
handle.Size = HANDLE_SIZE
handle.Transparency = 1
handle.CanCollide = false
handle.Anchored = true
handle.CFrame = mesh.CFrame * CFrame.new(spec.Grip * size)
handle.Parent = model
model.PrimaryPart = handle

local muzzle = Instance.new("Attachment")
muzzle.Name = "Muzzle"
muzzle.Position = (spec.Muzzle - spec.Grip) * size
muzzle.Parent = handle

mesh.Name = "Body"
mesh.Anchored = true
mesh.CanCollide = false
mesh.Parent = model

local weld = Instance.new("WeldConstraint")
weld.Part0 = handle
weld.Part1 = mesh
weld.Parent = mesh

-- Swap it in, keeping the old model.
local old = weapons:FindFirstChild(GUN)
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
		old.Name = `{GUN}_{n}`
	end
	old.Parent = backups
end
model.Parent = weapons
import:Destroy()

if recording then
	ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
end

print(string.format("RigGun %s: Body %s, Muzzle at %s", GUN, tostring(size), tostring(muzzle.Position)))
