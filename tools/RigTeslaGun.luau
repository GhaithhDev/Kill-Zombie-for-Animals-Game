--[[
	RigTeslaGun

	Turns an imported Tesla Gun (Import 3D of TeslaGun.fbx: the MeshParts Body,
	Charge and Electrodes) into a weapon model, and puts it in
	ReplicatedStorage.Shared.Assets.Weapons.TeslaGun. Not synced by Rojo: run
	it in Edit mode (Studio's command bar, or an MCP execute_luau in the Edit
	DataModel) with the import in Workspace. A model already there moves to
	ServerStorage.OldWeaponModels.

	The rig (Handle space: +Y toward the muzzle, +Z up, +X right):
	  Handle      small invisible part in the middle of the pistol grip, the
	              PrimaryPart. WeaponService welds it to the hand.
	  Body        the gun, WeldConstrained to Handle.
	  Charge      everything that glows electric violet (the orb, the core in
	              the cage, the stock's windows, the indicator lights),
	              WeldConstrained to Handle. Neon, casting no shadow, with a
	              PointLight (Glow).
	  Electrodes  the brass collar and four electrodes around the orb, held by
	              ElectrodesWeld (a Weld, Part0 Handle) whose C0 sits on the
	              barrel's axis with its Y along it, so turning C0 about Y spins
	              them in place (BarrelSpin with Part = "Electrodes").
	  Muzzle      attachment on Handle at the orb's front, on the axis, where
	              the lightning leaves.

	Positions come from the Blender model's bounds (bevel included), measured
	from the grip point, with the barrel's axis 0.75 above it. The import's
	scale is fixed from the Body's length, and the other parts' places on the
	Body check that it came in the right way round.
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local NAME = "TeslaGun"
local BODY_LENGTH = 4.83 -- studs, the Body's size along Y
-- The grip point, from the Body's centre (the conduit on the right side moves
-- the centre a touch right, hence the X).
local GRIP = Vector3.new(-0.01, -0.365, -0.55)
local CHARGE_FROM_BODY = Vector3.new(-0.01, 0.395, 0.47) -- the Charge's centre, from the Body's
local ELECTRODES_FROM_BODY = Vector3.new(-0.01, 2.675, 0.2) -- the Electrodes' centre, from the Body's
local SPIN_AXIS = Vector3.new(0, 3.04, 0.75) -- the Electrodes' centre, on the barrel's axis, from the grip
local MUZZLE = Vector3.new(0, 3.14, 0.75) -- the orb's front, from the grip
local HANDLE_SIZE = Vector3.new(0.3, 0.45, 0.9)
local GLOW_COLOR = Color3.fromRGB(150, 90, 255)

local weapons = ReplicatedStorage.Shared.Assets.Weapons

local function findImport(): (Model?, MeshPart?, MeshPart?, MeshPart?)
	for _, child in workspace:GetChildren() do
		if child:IsA("Model") then
			local body = child:FindFirstChild("Body", true)
			local charge = child:FindFirstChild("Charge", true)
			local electrodes = child:FindFirstChild("Electrodes", true)
			if
				body and body:IsA("MeshPart")
				and charge and charge:IsA("MeshPart")
				and electrodes and electrodes:IsA("MeshPart")
			then
				return child, body, charge, electrodes
			end
		end
	end
	return nil, nil, nil, nil
end

local import, body, charge, electrodes = findImport()
assert(import and body and charge and electrodes, "RigTeslaGun: no imported model with Body, Charge and Electrodes MeshParts in Workspace")

local recording = ChangeHistoryService:TryBeginRecording("RigTeslaGun")

if math.abs(body.Size.Y / BODY_LENGTH - 1) > 0.05 then
	import:ScaleTo(import:GetScale() * BODY_LENGTH / body.Size.Y)
end
local chargeOffset = body.CFrame:PointToObjectSpace(charge.Position)
local electrodesOffset = body.CFrame:PointToObjectSpace(electrodes.Position)
if (chargeOffset - CHARGE_FROM_BODY).Magnitude > 0.1 or (electrodesOffset - ELECTRODES_FROM_BODY).Magnitude > 0.1 then
	if recording then
		ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Cancel)
	end
	error(`RigTeslaGun: the Charge is at {chargeOffset} and the Electrodes at {electrodesOffset} from the Body, not {CHARGE_FROM_BODY} and {ELECTRODES_FROM_BODY}; re-export with export_roblox.py`)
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

for _, part in { body, charge, electrodes } do
	part.Anchored = true
	part.CanCollide = false
	part.Parent = model
end
for _, part in { body, charge } do
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = handle
	weld.Part1 = part
	weld.Parent = part
end

local electrodesWeld = Instance.new("Weld")
electrodesWeld.Name = "ElectrodesWeld"
electrodesWeld.Part0 = handle
electrodesWeld.Part1 = electrodes
electrodesWeld.C0 = CFrame.new(SPIN_AXIS) -- the Handle's Y already runs along the axis
electrodesWeld.C1 = electrodes.CFrame:ToObjectSpace(handle.CFrame * electrodesWeld.C0)
electrodesWeld.Parent = electrodes

charge.Material = Enum.Material.Neon
charge.CastShadow = false
local glow = Instance.new("PointLight")
glow.Name = "Glow"
glow.Color = GLOW_COLOR
glow.Range = 5
glow.Brightness = 1
glow.Parent = charge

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

print(string.format("RigTeslaGun: Body %s, Charge at %s and Electrodes at %s from the Body, Muzzle at %s", tostring(body.Size), tostring(chargeOffset), tostring(electrodesOffset), tostring(muzzle.Position)))
