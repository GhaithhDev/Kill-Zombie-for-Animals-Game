--[[
	RigApocalypseMinigun

	Turns an imported Apocalypse Minigun (Import 3D of ApocalypseMinigun.fbx:
	the MeshParts Body and Barrels) into a weapon model, and puts it in
	ReplicatedStorage.Shared.Assets.Weapons.ApocalypseMinigun. Not synced by
	Rojo: run it in Edit mode (Studio's command bar, or an MCP execute_luau in
	the Edit DataModel) with the import in Workspace. A model already there
	moves to ServerStorage.OldWeaponModels.

	The rig (Handle space: +Y toward the muzzle, +Z up, +X right):
	  Handle   small invisible part in the middle of the pistol grip, the
	           PrimaryPart. WeaponService welds it to the hand.
	  Body     the gun, WeldConstrained to Handle.
	  Barrels  the 8-barrel cluster, held by BarrelsWeld (a Weld, Part0
	           Handle) whose C0 sits on the spin axis with its Y along it, the
	           convention BarrelSpin turns the Minigun's barrels by.
	  Muzzle   attachment on Handle at the barrels' tips, on the spin axis.

	Laid out like the rigged Minigun so its hold pose fits: the spin axis runs
	0.75 above the grip and the tips are 3.95 ahead of it. Positions come from
	the Blender model's bounds (bevel included), measured from the grip point.
	The import's scale is fixed from the Body's length, and the Barrels' place
	on the Body checks that it came in the right way round.
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local NAME = "ApocalypseMinigun"
local BODY_LENGTH = 4.906 -- studs, the Body's size along Y
-- The grip point, from the Body's centre (the ammo drum on the right side
-- moves the centre right of the barrels, hence the X).
local GRIP = Vector3.new(-0.25, -0.847, -0.68)
local BARRELS_FROM_BODY = Vector3.new(-0.25, 1.691, 0.07) -- the Barrels' centre, from the Body's
local SPIN_AXIS = Vector3.new(0, 2.538, 0.75) -- the Barrels' centre, on the spin axis, from the grip
local MUZZLE = Vector3.new(0, 3.95, 0.75) -- the barrels' tips on the spin axis, from the grip
local HANDLE_SIZE = Vector3.new(0.3, 0.45, 0.9)

local weapons = ReplicatedStorage.Shared.Assets.Weapons

local function findImport(): (Model?, MeshPart?, MeshPart?)
	for _, child in workspace:GetChildren() do
		if child:IsA("Model") then
			local body, barrels = child:FindFirstChild("Body", true), child:FindFirstChild("Barrels", true)
			if body and body:IsA("MeshPart") and barrels and barrels:IsA("MeshPart") then
				return child, body, barrels
			end
		end
	end
	return nil, nil, nil
end

local import, body, barrels = findImport()
assert(import and body and barrels, "RigApocalypseMinigun: no imported model with Body and Barrels MeshParts in Workspace")

local recording = ChangeHistoryService:TryBeginRecording("RigApocalypseMinigun")

if math.abs(body.Size.Y / BODY_LENGTH - 1) > 0.05 then
	import:ScaleTo(import:GetScale() * BODY_LENGTH / body.Size.Y)
end
local offset = body.CFrame:PointToObjectSpace(barrels.Position)
if (offset - BARRELS_FROM_BODY).Magnitude > 0.1 then
	if recording then
		ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Cancel)
	end
	error(`RigApocalypseMinigun: the Barrels are at {offset} from the Body, not {BARRELS_FROM_BODY}; re-export with export_roblox.py`)
end

local model = Instance.new("Model")
model.Name = NAME

local handle = Instance.new("Part")
handle.Name = "Handle"
handle.Size = HANDLE_SIZE
handle.Transparency = 1
handle.CanCollide = false
handle.Anchored = true
handle.CFrame = body.CFrame * CFrame.new(GRIP)
handle.Parent = model
model.PrimaryPart = handle

local muzzle = Instance.new("Attachment")
muzzle.Name = "Muzzle"
muzzle.Position = MUZZLE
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
barrelsWeld.C0 = CFrame.new(SPIN_AXIS) -- the Handle's Y already runs along the axis
barrelsWeld.C1 = barrels.CFrame:ToObjectSpace(handle.CFrame * barrelsWeld.C0)
barrelsWeld.Parent = barrels

-- Put it in, keeping any model already there.
local old = weapons:FindFirstChild(NAME)
if old then
	model:PivotTo(old:GetPivot())
	local backups = ServerStorage:FindFirstChild("OldWeaponModels")
	if not backups then
		backups = Instance.new("Folder")
		backups.Name = "OldWeaponModels"
		backups.Parent = ServerStorage
	end
	local n = 1
	while backups:FindFirstChild(old.Name) do
		n += 1
		old.Name = `{NAME}_{n}`
	end
	old.Parent = backups
end
model.Parent = weapons
import:Destroy()

if recording then
	ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
end

print(string.format("RigApocalypseMinigun: Body %s, Barrels at %s from the Body, Muzzle at %s", tostring(body.Size), tostring(offset), tostring(muzzle.Position)))
