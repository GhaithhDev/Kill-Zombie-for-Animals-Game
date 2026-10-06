--[[
	RigLaserRifle

	Turns an imported Laser Rifle (Import 3D of LaserRifle.fbx: the MeshParts
	Body, Emitter and Prongs) into a weapon model, and puts it in
	ReplicatedStorage.Shared.Assets.Weapons.LaserRifle. Not synced by Rojo:
	run it in Edit mode (Studio's command bar, or an MCP execute_luau in the
	Edit DataModel) with the import in Workspace. A model already there moves
	to ServerStorage.OldWeaponModels.

	The rig (Handle space: +Y toward the muzzle, +Z up, +X right):
	  Handle   small invisible part in the middle of the pistol grip, the
	           PrimaryPart. WeaponService welds it to the hand.
	  Body     the rifle, WeldConstrained to Handle.
	  Emitter  everything that glows laser red (the lens, the coils' bands,
	           the receiver's stripes and lights, the cells), WeldConstrained
	           to Handle. Neon, casting no shadow, with a PointLight (Glow).
	  Prongs   the two prongs around the lens and the collar holding them,
	           held by ProngsWeld (a Weld, Part0 Handle) whose C0 sits on the
	           barrel's axis with its Y along it, so turning C0 about Y spins
	           them in place (the BarrelsWeld convention BarrelSpin uses).
	  Muzzle   attachment on Handle at the lens's face, on the axis, where the
	           beam leaves.

	Positions come from the Blender model's bounds (bevel included), measured
	from the grip point, with the barrel's axis 0.75 above it. The import's
	scale is fixed from the Body's length, and the Prongs' place on the Body
	checks that it came in the right way round.
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local NAME = "LaserRifle"
local BODY_LENGTH = 5.09 -- studs, the Body's size along Y
local GRIP = Vector3.new(0, -0.295, -0.52) -- the grip point, from the Body's centre
local EMITTER_FROM_BODY = Vector3.new(0, 0.21, 0.03) -- the Emitter's centre, from the Body's
local PRONGS_FROM_BODY = Vector3.new(0, 2.65, 0.23) -- the Prongs' centre, from the Body's
local SPIN_AXIS = Vector3.new(0, 2.945, 0.75) -- the Prongs' centre, on the barrel's axis, from the grip
local MUZZLE = Vector3.new(0, 2.86, 0.75) -- the lens's face, from the grip
local HANDLE_SIZE = Vector3.new(0.3, 0.45, 0.9)
local GLOW_COLOR = Color3.fromRGB(255, 40, 70)

local weapons = ReplicatedStorage.Shared.Assets.Weapons

local function findImport(): (Model?, MeshPart?, MeshPart?, MeshPart?)
	for _, child in workspace:GetChildren() do
		if child:IsA("Model") then
			local body = child:FindFirstChild("Body", true)
			local emitter = child:FindFirstChild("Emitter", true)
			local prongs = child:FindFirstChild("Prongs", true)
			if
				body and body:IsA("MeshPart")
				and emitter and emitter:IsA("MeshPart")
				and prongs and prongs:IsA("MeshPart")
			then
				return child, body, emitter, prongs
			end
		end
	end
	return nil, nil, nil, nil
end

local import, body, emitter, prongs = findImport()
assert(import and body and emitter and prongs, "RigLaserRifle: no imported model with Body, Emitter and Prongs MeshParts in Workspace")

local recording = ChangeHistoryService:TryBeginRecording("RigLaserRifle")

if math.abs(body.Size.Y / BODY_LENGTH - 1) > 0.05 then
	import:ScaleTo(import:GetScale() * BODY_LENGTH / body.Size.Y)
end
local emitterOffset = body.CFrame:PointToObjectSpace(emitter.Position)
local prongsOffset = body.CFrame:PointToObjectSpace(prongs.Position)
if (prongsOffset - PRONGS_FROM_BODY).Magnitude > 0.1 or (emitterOffset - EMITTER_FROM_BODY).Magnitude > 0.1 then
	if recording then
		ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Cancel)
	end
	error(`RigLaserRifle: the Prongs are at {prongsOffset} and the Emitter at {emitterOffset} from the Body, not {PRONGS_FROM_BODY} and {EMITTER_FROM_BODY}; re-export with export_roblox.py`)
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

for _, part in { body, emitter, prongs } do
	part.Anchored = true
	part.CanCollide = false
	part.Parent = model
end
for _, part in { body, emitter } do
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = handle
	weld.Part1 = part
	weld.Parent = part
end

local prongsWeld = Instance.new("Weld")
prongsWeld.Name = "ProngsWeld"
prongsWeld.Part0 = handle
prongsWeld.Part1 = prongs
prongsWeld.C0 = CFrame.new(SPIN_AXIS) -- the Handle's Y already runs along the axis
prongsWeld.C1 = prongs.CFrame:ToObjectSpace(handle.CFrame * prongsWeld.C0)
prongsWeld.Parent = prongs

emitter.Material = Enum.Material.Neon
emitter.CastShadow = false
local glow = Instance.new("PointLight")
glow.Name = "Glow"
glow.Color = GLOW_COLOR
glow.Range = 5
glow.Brightness = 1
glow.Parent = emitter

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

print(string.format("RigLaserRifle: Body %s, Emitter at %s and Prongs at %s from the Body, Muzzle at %s", tostring(body.Size), tostring(emitterOffset), tostring(prongsOffset), tostring(muzzle.Position)))
