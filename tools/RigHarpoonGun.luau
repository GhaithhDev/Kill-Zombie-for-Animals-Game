--[[
	RigHarpoonGun

	Turns an imported Harpoon Gun (Import 3D of HarpoonGun.fbx: the MeshParts
	Body, Harpoon and Reel) into a weapon model, and puts it in
	ReplicatedStorage.Shared.Assets.Weapons.HarpoonGun. Not synced by Rojo: run
	it in Edit mode (Studio's command bar, or an MCP execute_luau in the Edit
	DataModel) with the import in Workspace. A model already there moves to
	ServerStorage.OldWeaponModels.

	The rig (Handle space: +Y toward the muzzle, +Z up, +X right):
	  Handle    small invisible part in the middle of the pistol grip, the
	            PrimaryPart. WeaponService welds it to the hand.
	  Body      the gun, WeldConstrained to Handle.
	  Harpoon   the harpoon resting on top, WeldConstrained to Handle, so the
	            GDD's model effect can hide it on a shot and fly a copy out.
	  Reel      the spool and crank on the right side, held by ReelWeld (a Weld,
	            Part0 Handle) whose C0 sits on the axle with its Y along it, the
	            convention BarrelSpin uses for the Minigun's BarrelsWeld: turning
	            C0 about its own Y spins the reel in place.
	  Muzzle    attachment on Handle at the harpoon's tip, where the shot leaves.
	  RopeStart attachment on Handle on top of the reel's drum, where the rope
	            the harpoon flies out on leaves the gun.

	Positions come from the Blender model's bounds (bevel included), measured
	from the grip point. The import's scale is fixed from the Body's length,
	and the Harpoon's place on the Body checks that it came in the right way
	round.
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local NAME = "HarpoonGun"
local BODY_LENGTH = 5.036 -- studs, the Body's size along Y
local GRIP = Vector3.new(0.015, -0.688, -0.24) -- the grip point, from the Body's centre
local HARPOON_FROM_BODY = Vector3.new(0.015, 1.448, 0.66) -- the Harpoon's centre, from the Body's
local MUZZLE = Vector3.new(0, 4.53, 0.9) -- the harpoon's tip, from the grip
local REEL_AXLE = Vector3.new(0.28, 1.15, 0.42) -- on the reel's axle, from the grip; the axle runs along X
local ROPE_START = REEL_AXLE + Vector3.new(0, 0, 0.15) -- the top of the reel's drum (radius 0.15)
local HANDLE_SIZE = Vector3.new(0.3, 0.45, 0.9)

local weapons = ReplicatedStorage.Shared.Assets.Weapons

local function findImport(): (Model?, MeshPart?, MeshPart?, MeshPart?)
	for _, child in workspace:GetChildren() do
		if child:IsA("Model") then
			local body, harpoon, reel = child:FindFirstChild("Body", true), child:FindFirstChild("Harpoon", true), child:FindFirstChild("Reel", true)
			if body and body:IsA("MeshPart") and harpoon and harpoon:IsA("MeshPart") and reel and reel:IsA("MeshPart") then
				return child, body, harpoon, reel
			end
		end
	end
	return nil, nil, nil, nil
end

local import, body, harpoon, reel = findImport()
assert(import and body and harpoon and reel, "RigHarpoonGun: no imported model with Body, Harpoon and Reel MeshParts in Workspace")

local recording = ChangeHistoryService:TryBeginRecording("RigHarpoonGun")

if math.abs(body.Size.Y / BODY_LENGTH - 1) > 0.05 then
	import:ScaleTo(import:GetScale() * BODY_LENGTH / body.Size.Y)
end
local offset = body.CFrame:PointToObjectSpace(harpoon.Position)
if (offset - HARPOON_FROM_BODY).Magnitude > 0.1 then
	if recording then
		ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Cancel)
	end
	error(`RigHarpoonGun: the Harpoon is at {offset} from the Body, not {HARPOON_FROM_BODY}; re-export with export_roblox.py`)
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

local ropeStart = Instance.new("Attachment")
ropeStart.Name = "RopeStart"
ropeStart.Position = ROPE_START
ropeStart.Parent = handle

for _, part in { body, harpoon, reel } do
	part.Anchored = true
	part.CanCollide = false
	part.Parent = model
end

for _, part in { body, harpoon } do
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = handle
	weld.Part1 = part
	weld.Parent = part
end

local reelWeld = Instance.new("Weld")
reelWeld.Name = "ReelWeld"
reelWeld.Part0 = handle
reelWeld.Part1 = reel
reelWeld.C0 = CFrame.fromMatrix(REEL_AXLE, Vector3.yAxis, Vector3.xAxis) -- Y along the axle
reelWeld.C1 = reel.CFrame:ToObjectSpace(handle.CFrame * reelWeld.C0)
reelWeld.Parent = reel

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

print(string.format("RigHarpoonGun: Body %s, Harpoon at %s from the Body, Muzzle at %s", tostring(body.Size), tostring(offset), tostring(muzzle.Position)))
