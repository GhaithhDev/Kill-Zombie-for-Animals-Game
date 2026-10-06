--[[
	RigFreezeGun

	Turns an imported Freeze Gun (Import 3D of FreezeGun.fbx: the MeshParts
	Body and Coolant) into a weapon model, and puts it in
	ReplicatedStorage.Shared.Assets.Weapons.FreezeGun. Not synced by Rojo: run
	it in Edit mode (Studio's command bar, or an MCP execute_luau in the Edit
	DataModel) with the import in Workspace. A model already there moves to
	ServerStorage.OldWeaponModels.

	The rig (Handle space: +Y toward the muzzle, +Z up, +X right):
	  Handle     small invisible part in the middle of the pistol grip, the
	             PrimaryPart. WeaponService welds it to the hand.
	  Body       the gun, WeldConstrained to Handle.
	  Coolant    everything that glows cyan (the tank's window, the receiver's
	             stripes, the top pipe's windows, the bands between the barrel's
	             fins, the canister's band and the nozzle's face),
	             WeldConstrained to Handle. Neon, casting no shadow, with a
	             PointLight (Glow).
	  Muzzle     attachment on Handle at the nozzle's face, where the snow
	             leaves.
	  FrostMist  attachment on Handle at the nozzle's face, +Y forward, with
	             the Mist ParticleEmitter: cold vapour, always on, that seeps
	             out and sinks.

	Laid out like the Flamethrower, so the same hold pose fits. Positions come
	from the Blender model's bounds (bevel included), measured from the grip
	point, with the barrel 0.75 above it. The import's scale is fixed from the
	Body's length, and the Coolant's place on the Body checks that it came in
	the right way round.
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local NAME = "FreezeGun"
local BODY_LENGTH = 5.6 -- studs, the Body's size along Y
local GRIP = Vector3.new(0, -0.6, -0.529) -- the grip point, from the Body's centre
local COOLANT_FROM_BODY = Vector3.new(0, 0.328, 0.161) -- the Coolant's centre, from the Body's
local MUZZLE = Vector3.new(0, 3.406, 0.75) -- the nozzle's face, from the grip
local HANDLE_SIZE = Vector3.new(0.3, 0.45, 0.9)
local GLOW_COLOR = Color3.fromRGB(90, 220, 255)

-- Cold vapour seeping from the nozzle: slow pale puffs that sink and fade,
-- locked to the gun so they don't smear behind a running player. Unlit, so
-- it stays white in shade. (fire_main and the explosion smoke textures go
-- dark or vanish when tinted white; smoke_main doesn't.)
local function addFrostMist(handle: BasePart)
	local attachment = Instance.new("Attachment")
	attachment.Name = "FrostMist"
	attachment.Position = MUZZLE
	attachment.Parent = handle

	local mist = Instance.new("ParticleEmitter")
	mist.Name = "Mist"
	mist.Texture = "rbxasset://textures/particles/smoke_main.dds"
	mist.Color = ColorSequence.new(Color3.fromRGB(225, 245, 255), Color3.fromRGB(170, 215, 255))
	mist.LightEmission = 0.4
	mist.LightInfluence = 0
	mist.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.2, 0.5),
		NumberSequenceKeypoint.new(1, 1),
	})
	mist.Size = NumberSequence.new(0.3, 1.1)
	mist.Lifetime = NumberRange.new(0.8, 1.2)
	mist.Rate = 14
	mist.Speed = NumberRange.new(0.4, 0.9)
	mist.SpreadAngle = Vector2.new(30, 30)
	mist.Rotation = NumberRange.new(0, 360)
	mist.RotSpeed = NumberRange.new(-30, 30)
	mist.Acceleration = Vector3.new(0, -1.5, 0)
	mist.LockedToPart = true
	mist.EmissionDirection = Enum.NormalId.Top
	mist.Parent = attachment
end

local weapons = ReplicatedStorage.Shared.Assets.Weapons

local function findImport(): (Model?, MeshPart?, MeshPart?)
	for _, child in workspace:GetChildren() do
		if child:IsA("Model") then
			local body, coolant = child:FindFirstChild("Body", true), child:FindFirstChild("Coolant", true)
			if body and body:IsA("MeshPart") and coolant and coolant:IsA("MeshPart") then
				return child, body, coolant
			end
		end
	end
	return nil, nil, nil
end

local import, body, coolant = findImport()
assert(import and body and coolant, "RigFreezeGun: no imported model with Body and Coolant MeshParts in Workspace")

local recording = ChangeHistoryService:TryBeginRecording("RigFreezeGun")

if math.abs(body.Size.Y / BODY_LENGTH - 1) > 0.05 then
	import:ScaleTo(import:GetScale() * BODY_LENGTH / body.Size.Y)
end
local offset = body.CFrame:PointToObjectSpace(coolant.Position)
if (offset - COOLANT_FROM_BODY).Magnitude > 0.1 then
	if recording then
		ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Cancel)
	end
	error(`RigFreezeGun: the Coolant is at {offset} from the Body, not {COOLANT_FROM_BODY}; re-export with export_roblox.py`)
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
addFrostMist(handle)

for _, part in { body, coolant } do
	part.Anchored = true
	part.CanCollide = false
	part.Parent = model
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = handle
	weld.Part1 = part
	weld.Parent = part
end

coolant.Material = Enum.Material.Neon
coolant.CastShadow = false
local glow = Instance.new("PointLight")
glow.Name = "Glow"
glow.Color = GLOW_COLOR
glow.Range = 5
glow.Brightness = 1
glow.Parent = coolant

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

print(string.format("RigFreezeGun: Body %s, Coolant at %s from the Body, Muzzle at %s", tostring(body.Size), tostring(offset), tostring(muzzle.Position)))
