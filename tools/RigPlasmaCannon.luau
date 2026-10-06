--[[
	RigPlasmaCannon

	Turns an imported Plasma Cannon (Import 3D of PlasmaCannon.fbx: the
	MeshParts Body and Core) into a weapon model, and puts it in
	ReplicatedStorage.Shared.Assets.Weapons.PlasmaCannon. Not synced by Rojo:
	run it in Edit mode (Studio's command bar, or an MCP execute_luau in the
	Edit DataModel) with the import in Workspace. A model already there moves
	to ServerStorage.OldWeaponModels.

	The rig (Handle space: +Y toward the muzzle, +Z up, +X right):
	  Handle  small invisible part in the middle of the pistol grip, the
	          PrimaryPart. WeaponService welds it to the hand.
	  Body    the cannon, WeldConstrained to Handle.
	  Core    the plasma capsule in the cage on top, WeldConstrained to
	          Handle. Neon, casting no shadow, with a PointLight (Glow), so it
	          shines; resizing it swells it about its middle, which stays put,
	          for the charge's effect.
	  Muzzle  attachment on Handle at the emitter's face, where the shot
	          leaves.

	Positions come from the Blender model's bounds (bevel included), measured
	from the grip point, with the barrel 0.75 above it. The import's scale is
	fixed from the Body's length, and the Core's place on the Body checks that
	it came in the right way round.
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local NAME = "PlasmaCannon"
local BODY_LENGTH = 5.212 -- studs, the Body's size along Y
local GRIP = Vector3.new(0, -0.85, -0.69) -- the grip point, from the Body's centre
local CORE_FROM_BODY = Vector3.new(0, -0.9, 0.82) -- the Core's centre, from the Body's
local MUZZLE = Vector3.new(0, 3.456, 0.75) -- the emitter's face, from the grip
local HANDLE_SIZE = Vector3.new(0.3, 0.45, 0.9)
local GLOW_COLOR = Color3.fromRGB(80, 220, 255)

local weapons = ReplicatedStorage.Shared.Assets.Weapons

local function findImport(): (Model?, MeshPart?, MeshPart?)
	for _, child in workspace:GetChildren() do
		if child:IsA("Model") then
			local body, core = child:FindFirstChild("Body", true), child:FindFirstChild("Core", true)
			if body and body:IsA("MeshPart") and core and core:IsA("MeshPart") then
				return child, body, core
			end
		end
	end
	return nil, nil, nil
end

local import, body, core = findImport()
assert(import and body and core, "RigPlasmaCannon: no imported model with Body and Core MeshParts in Workspace")

local recording = ChangeHistoryService:TryBeginRecording("RigPlasmaCannon")

if math.abs(body.Size.Y / BODY_LENGTH - 1) > 0.05 then
	import:ScaleTo(import:GetScale() * BODY_LENGTH / body.Size.Y)
end
local offset = body.CFrame:PointToObjectSpace(core.Position)
if (offset - CORE_FROM_BODY).Magnitude > 0.1 then
	if recording then
		ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Cancel)
	end
	error(`RigPlasmaCannon: the Core is at {offset} from the Body, not {CORE_FROM_BODY}; re-export with export_roblox.py`)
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

for _, part in { body, core } do
	part.Anchored = true
	part.CanCollide = false
	part.Parent = model
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = handle
	weld.Part1 = part
	weld.Parent = part
end

core.Material = Enum.Material.Neon
core.CastShadow = false
local glow = Instance.new("PointLight")
glow.Name = "Glow"
glow.Color = GLOW_COLOR
glow.Range = 6
glow.Brightness = 1
glow.Parent = core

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

print(string.format("RigPlasmaCannon: Body %s, Core at %s from the Body, Muzzle at %s", tostring(body.Size), tostring(offset), tostring(muzzle.Position)))
