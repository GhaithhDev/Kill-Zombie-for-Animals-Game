--[[
	RigGrenadeLauncher

	Turns an imported Grenade Launcher (Import 3D of GrenadeLauncher.fbx: the
	MeshParts Body, Cylinder and Grenade) into a weapon model, and puts it in
	ReplicatedStorage.Shared.Assets.Weapons.GrenadeLauncher. Not synced by Rojo:
	run it in Edit mode (Studio's command bar, or an MCP execute_luau in the
	Edit DataModel) with the import in Workspace. A model already there moves
	to ServerStorage.OldWeaponModels.

	The rig (Handle space: +Y toward the muzzle, +Z up, +X right):
	  Handle    small invisible part in the middle of the pistol grip, the
	            PrimaryPart. WeaponService welds it to the hand.
	  Body      the gun, WeldConstrained to Handle.
	  Grenade   the round in the barrel, its nose out of the muzzle,
	            WeldConstrained to Handle, so a shot can fly it out (a
	            Projectile Part, like the Harpoon Gun's harpoon).
	  Cylinder  the 6-chamber drum, held by CylinderWeld (a Weld, Part0
	            Handle) whose C0 sits on the axle with its Y along it, the
	            convention BarrelSpin uses for the Minigun's BarrelsWeld:
	            turning C0 about its own Y turns the drum in place, 60 degrees
	            a chamber. Its top chamber lines up with the barrel.
	  Muzzle    attachment on Handle at the grenade's tip, where the shot
	            leaves.

	Positions come from the Blender model's bounds (bevel included), measured
	from the grip point, with the barrel 0.75 above it like the Rifle's. The
	import's scale is fixed from the Body's length, and the Grenade's place on
	the Body checks that it came in the right way round.
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local NAME = "GrenadeLauncher"
local BODY_LENGTH = 4.916 -- studs, the Body's size along Y
local GRIP = Vector3.new(0, -0.798, -0.4) -- the grip point, from the Body's centre
local GRENADE_FROM_BODY = Vector3.new(0, 2.452, 0.35) -- the Grenade's centre, from the Body's
local MUZZLE = Vector3.new(0, 3.53, 0.75) -- the grenade's tip, from the grip
local CYLINDER_AXLE = Vector3.new(0, 1.108, 0.53) -- on the drum's axle, from the grip; the axle runs along Y
local HANDLE_SIZE = Vector3.new(0.3, 0.45, 0.9)

local weapons = ReplicatedStorage.Shared.Assets.Weapons

local function findImport(): (Model?, MeshPart?, MeshPart?, MeshPart?)
	for _, child in workspace:GetChildren() do
		if child:IsA("Model") then
			local body, grenade, cylinder = child:FindFirstChild("Body", true), child:FindFirstChild("Grenade", true), child:FindFirstChild("Cylinder", true)
			if body and body:IsA("MeshPart") and grenade and grenade:IsA("MeshPart") and cylinder and cylinder:IsA("MeshPart") then
				return child, body, grenade, cylinder
			end
		end
	end
	return nil, nil, nil, nil
end

local import, body, grenade, cylinder = findImport()
assert(import and body and grenade and cylinder, "RigGrenadeLauncher: no imported model with Body, Grenade and Cylinder MeshParts in Workspace")

local recording = ChangeHistoryService:TryBeginRecording("RigGrenadeLauncher")

if math.abs(body.Size.Y / BODY_LENGTH - 1) > 0.05 then
	import:ScaleTo(import:GetScale() * BODY_LENGTH / body.Size.Y)
end
local offset = body.CFrame:PointToObjectSpace(grenade.Position)
if (offset - GRENADE_FROM_BODY).Magnitude > 0.1 then
	if recording then
		ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Cancel)
	end
	error(`RigGrenadeLauncher: the Grenade is at {offset} from the Body, not {GRENADE_FROM_BODY}; re-export with export_roblox.py`)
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

for _, part in { body, grenade, cylinder } do
	part.Anchored = true
	part.CanCollide = false
	part.Parent = model
end

for _, part in { body, grenade } do
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = handle
	weld.Part1 = part
	weld.Parent = part
end

local cylinderWeld = Instance.new("Weld")
cylinderWeld.Name = "CylinderWeld"
cylinderWeld.Part0 = handle
cylinderWeld.Part1 = cylinder
cylinderWeld.C0 = CFrame.new(CYLINDER_AXLE) -- the Handle's Y already runs along the axle
cylinderWeld.C1 = cylinder.CFrame:ToObjectSpace(handle.CFrame * cylinderWeld.C0)
cylinderWeld.Parent = cylinder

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

print(string.format("RigGrenadeLauncher: Body %s, Grenade at %s from the Body, Muzzle at %s", tostring(body.Size), tostring(offset), tostring(muzzle.Position)))
