--[[
	RigMinigun

	Turns an imported Minigun mesh (Import 3D of Minigun.fbx, which holds the
	MeshParts Body and Barrels) into the weapon model the combat code expects,
	and swaps it in for ReplicatedStorage.Shared.Assets.Weapons.Minigun. Not
	synced by Rojo: run it in Edit mode (Studio's command bar, or an MCP
	execute_luau in the Edit DataModel) with the import in Workspace. The old
	model moves to ServerStorage.OldWeaponModels.

	The rig:
	  Handle   small invisible grip part, the PrimaryPart. WeaponService welds
	           it to the hand, so its origin is where the hand holds the gun.
	  Body     the static mesh, WeldConstrained to Handle.
	  Barrels  the spinning mesh. BarrelsWeld (a Weld, Part0 Handle) turns it:
	           BarrelSpin rotates C0 about its own Y, so C0 sits on the spin
	           axis with Y along the barrels.
	  Muzzle   attachment on Handle at the barrel tip, on the spin axis.

	The gun sits where the placeholder did, so the MiniGunHold pose in
	GunPoses still fits: the barrel axis runs 0.75 above the grip (Handle Z)
	and the muzzle is 3.95 ahead of it (Handle Y).

	The barrels' axes come from the mesh, not from assumptions about the
	import: forward is the long axis, pointing away from Body, and right is
	the side Body leans toward (the ammo box hangs on the gun's right). If the
	import came in at the wrong scale, the model is scaled so the barrels are
	BARRELS_LENGTH long.
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local BARRELS_LENGTH = 2.32 -- studs, as built in Blender
local AXIS_HEIGHT = 0.75 -- barrel axis above the grip
local MUZZLE_AHEAD = 3.95 -- barrel tip ahead of the grip
local HANDLE_SIZE = Vector3.new(0.3, 0.45, 0.9)

local weapons = ReplicatedStorage.Shared.Assets.Weapons

local function findImport(): Model?
	for _, child in workspace:GetChildren() do
		if child:IsA("Model") then
			local body = child:FindFirstChild("Body", true)
			local barrels = child:FindFirstChild("Barrels", true)
			if body and body:IsA("MeshPart") and barrels and barrels:IsA("MeshPart") then
				return child
			end
		end
	end
	return nil
end

-- The signed unit axis closest to `direction`, skipping the one along `exclude`.
local function nearestAxis(direction: Vector3, exclude: Vector3?): Vector3
	local best, bestDot = Vector3.zero, -1
	for _, axis in { Vector3.xAxis, Vector3.yAxis, Vector3.zAxis } do
		if not (exclude and math.abs(axis:Dot(exclude)) > 0.5) then
			local d = math.abs(direction:Dot(axis))
			if d > bestDot then
				best = if direction:Dot(axis) < 0 then -axis else axis
				bestDot = d
			end
		end
	end
	return best
end

local import = findImport()
assert(import, "RigMinigun: no imported model with Body and Barrels MeshParts in Workspace")
local body = import:FindFirstChild("Body", true) :: MeshPart
local barrels = import:FindFirstChild("Barrels", true) :: MeshPart

local recording = ChangeHistoryService:TryBeginRecording("RigMinigun")

-- Fix the scale first: the barrels' longest side is their length.
local length = math.max(barrels.Size.X, barrels.Size.Y, barrels.Size.Z)
if math.abs(length / BARRELS_LENGTH - 1) > 0.05 then
	import:ScaleTo(import:GetScale() * BARRELS_LENGTH / length)
	length = BARRELS_LENGTH
end

-- The barrels' frame: Y forward along the spin axis, Z toward the gun's top.
local bodyOffset = barrels.CFrame:PointToObjectSpace(body.Position)
local forward = -nearestAxis(bodyOffset)
local right = nearestAxis(bodyOffset - forward * bodyOffset:Dot(forward), forward)
local axisFix = CFrame.fromMatrix(Vector3.zero, right, forward) -- Z = right x forward = up
local barrelsFrame = barrels.CFrame * axisFix

local model = Instance.new("Model")
model.Name = "Minigun"

local handle = Instance.new("Part")
handle.Name = "Handle"
handle.Size = HANDLE_SIZE
handle.Transparency = 1
handle.CanCollide = false
handle.Anchored = true
handle.CFrame = barrelsFrame * CFrame.new(0, MUZZLE_AHEAD - length / 2, AXIS_HEIGHT):Inverse()
handle.Parent = model
model.PrimaryPart = handle

local muzzle = Instance.new("Attachment")
muzzle.Name = "Muzzle"
muzzle.Position = Vector3.new(0, MUZZLE_AHEAD, AXIS_HEIGHT)
muzzle.Parent = handle

for _, part in { body, barrels } do
	part.Anchored = true
	part.CanCollide = false
	part.Parent = model
end

local bodyWeld = Instance.new("WeldConstraint")
bodyWeld.Part0 = handle
bodyWeld.Part1 = body
bodyWeld.Parent = body

local barrelsWeld = Instance.new("Weld")
barrelsWeld.Name = "BarrelsWeld"
barrelsWeld.Part0 = handle
barrelsWeld.Part1 = barrels
barrelsWeld.C0 = handle.CFrame:ToObjectSpace(barrelsFrame)
barrelsWeld.C1 = axisFix
barrelsWeld.Parent = barrels

-- Swap it in, keeping the old model.
local old = weapons:FindFirstChild("Minigun")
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
		old.Name = `Minigun_{n}`
	end
	old.Parent = backups
end
model.Parent = weapons
import:Destroy()

if recording then
	ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
end

print(string.format(
	"RigMinigun: barrels %.2f long, axis fix %s, Body %s, Barrels %s",
	length,
	if axisFix == CFrame.identity then "none" else "applied",
	tostring(body.Size),
	tostring(barrels.Size)
))
