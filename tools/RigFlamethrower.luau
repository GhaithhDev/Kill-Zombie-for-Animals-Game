--[[
	RigFlamethrower

	Turns an imported Flamethrower (Import 3D of Flamethrower.fbx: the
	MeshParts Body and Pilot) into a weapon model, and puts it in
	ReplicatedStorage.Shared.Assets.Weapons.Flamethrower. Not synced by Rojo:
	run it in Edit mode (Studio's command bar, or an MCP execute_luau in the
	Edit DataModel) with the import in Workspace. A model already there moves
	to ServerStorage.OldWeaponModels.

	The rig (Handle space: +Y toward the muzzle, +Z up, +X right):
	  Handle      small invisible part in the middle of the pistol grip, the
	              PrimaryPart. WeaponService welds it to the hand.
	  Body        the flamethrower, WeldConstrained to Handle.
	  Pilot       the igniter's tip under the nozzle, WeldConstrained to
	              Handle. Neon, casting no shadow, with a PointLight (Glow).
	  PilotFlame  attachment on the Pilot at its front, +Y forward, with the
	              Flame ParticleEmitter: the small pilot flame, always lit,
	              that licks forward and curls up.
	  Muzzle      attachment on Handle at the nozzle's face, where the flames
	              leave.

	Positions come from the Blender model's bounds (bevel included), measured
	from the grip point, with the barrel 0.75 above it. The import's scale is
	fixed from the Body's length, and the Pilot's place on the Body checks
	that it came in the right way round.
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local NAME = "Flamethrower"
local BODY_LENGTH = 5.606 -- studs, the Body's size along Y
local GRIP = Vector3.new(0, -0.603, -0.609) -- the grip point, from the Body's centre
local PILOT_FROM_BODY = Vector3.new(0, 2.747, -0.329) -- the Pilot's centre, from the Body's
local PILOT_FLAME = Vector3.new(0, 0.05, 0) -- the Pilot's front, from its centre
local MUZZLE = Vector3.new(0, 3.406, 0.75) -- the nozzle's face, from the grip
local HANDLE_SIZE = Vector3.new(0.3, 0.45, 0.9)
local GLOW_COLOR = Color3.fromRGB(255, 140, 40)

-- The pilot flame: small, yellow at its root and red at its tip, curling up,
-- and locked to the gun so it doesn't smear behind a running player. Half
-- light-emitting and unlit, so it still reads as fire against a bright sky
-- (fully additive washes out to white there).
local function addPilotFlame(pilot: BasePart)
	local attachment = Instance.new("Attachment")
	attachment.Name = "PilotFlame"
	attachment.Position = PILOT_FLAME
	attachment.Parent = pilot

	local flame = Instance.new("ParticleEmitter")
	flame.Name = "Flame"
	flame.Texture = "rbxasset://textures/particles/fire_main.dds"
	flame.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 230, 140)),
		ColorSequenceKeypoint.new(0.4, Color3.fromRGB(255, 140, 30)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(220, 50, 10)),
	})
	flame.LightEmission = 0.8
	flame.LightInfluence = 0
	flame.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.6, 0.3),
		NumberSequenceKeypoint.new(1, 1),
	})
	flame.Size = NumberSequence.new(0.25, 0.05)
	flame.Lifetime = NumberRange.new(0.15, 0.22)
	flame.Rate = 80
	flame.Speed = NumberRange.new(1.5, 2.2)
	flame.SpreadAngle = Vector2.new(10, 10)
	flame.Rotation = NumberRange.new(0, 360)
	flame.Acceleration = Vector3.new(0, 10, 0)
	flame.LockedToPart = true
	flame.EmissionDirection = Enum.NormalId.Top
	flame.Parent = attachment
end

local weapons = ReplicatedStorage.Shared.Assets.Weapons

local function findImport(): (Model?, MeshPart?, MeshPart?)
	for _, child in workspace:GetChildren() do
		if child:IsA("Model") then
			local body, pilot = child:FindFirstChild("Body", true), child:FindFirstChild("Pilot", true)
			if body and body:IsA("MeshPart") and pilot and pilot:IsA("MeshPart") then
				return child, body, pilot
			end
		end
	end
	return nil, nil, nil
end

local import, body, pilot = findImport()
assert(import and body and pilot, "RigFlamethrower: no imported model with Body and Pilot MeshParts in Workspace")

local recording = ChangeHistoryService:TryBeginRecording("RigFlamethrower")

if math.abs(body.Size.Y / BODY_LENGTH - 1) > 0.05 then
	import:ScaleTo(import:GetScale() * BODY_LENGTH / body.Size.Y)
end
local offset = body.CFrame:PointToObjectSpace(pilot.Position)
if (offset - PILOT_FROM_BODY).Magnitude > 0.1 then
	if recording then
		ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Cancel)
	end
	error(`RigFlamethrower: the Pilot is at {offset} from the Body, not {PILOT_FROM_BODY}; re-export with export_roblox.py`)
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

for _, part in { body, pilot } do
	part.Anchored = true
	part.CanCollide = false
	part.Parent = model
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = handle
	weld.Part1 = part
	weld.Parent = part
end

pilot.Material = Enum.Material.Neon
pilot.CastShadow = false
local glow = Instance.new("PointLight")
glow.Name = "Glow"
glow.Color = GLOW_COLOR
glow.Range = 4
glow.Brightness = 1
glow.Parent = pilot
addPilotFlame(pilot)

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

print(string.format("RigFlamethrower: Body %s, Pilot at %s from the Body, Muzzle at %s", tostring(body.Size), tostring(offset), tostring(muzzle.Position)))
