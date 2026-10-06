--[[
	RigRocketLauncher

	Turns an imported Rocket Launcher (Import 3D of RocketLauncher.fbx: the
	MeshParts Body and Rocket) into a weapon model, and puts it in
	ReplicatedStorage.Shared.Assets.Weapons.RocketLauncher. Not synced by Rojo:
	run it in Edit mode (Studio's command bar, or an MCP execute_luau in the
	Edit DataModel) with the import in Workspace. A model already there moves
	to ServerStorage.OldWeaponModels.

	The rig (Handle space: +Y toward the muzzle, +Z up, +X right):
	  Handle     small invisible part in the middle of the trigger grip, the
	             PrimaryPart. WeaponService welds it to the hand.
	  Body       the launcher, WeldConstrained to Handle.
	  Rocket     the warhead out of the front of the tube (its motor inside),
	             WeldConstrained to Handle, so a shot can fly it out (a
	             Projectile Part, like the Grenade Launcher's grenade).
	  Muzzle     attachment on Handle at the rocket's tip, where the shot
	             leaves.
	  Backblast  attachment on Handle at the open back of the blast cone,
	             facing back, for the backblast's effects.
	  Exhaust    attachment on the Rocket at the back of its motor, its +Y
	             facing back, with the Smoke and Flame ParticleEmitters of its
	             trail. They're off here; the flying copy switches them on
	             (Explosives).

	Positions come from the Blender model's bounds (bevel included), measured
	from the grip point, with the tube 0.70 above it. The import's scale is
	fixed from the Body's length, and the Rocket's place on the Body checks
	that it came in the right way round.
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local NAME = "RocketLauncher"
local BODY_LENGTH = 4.082 -- studs, the Body's size along Y
-- The grip point, from the Body's centre (the scope on the left side moves
-- the centre left of the tube, hence the X).
local GRIP = Vector3.new(0.06, 0.415, -0.3)
local ROCKET_FROM_BODY = Vector3.new(0.06, 2.365, 0.4) -- the Rocket's centre, from the Body's
local MUZZLE = Vector3.new(0, 2.8, 0.7) -- the rocket's tip, from the grip
local BACKBLAST = Vector3.new(0, -2.456, 0.7) -- the blast cone's open back, from the grip
local EXHAUST = Vector3.new(0, -0.85, 0) -- the back of the motor, from the Rocket's centre
local HANDLE_SIZE = Vector3.new(0.3, 0.45, 0.9)

-- The trail the flying rocket leaves: grey smoke that swells, drifts up and
-- fades, and a short flame jet at the motor.
local function addExhaust(rocket: BasePart)
	local exhaust = Instance.new("Attachment")
	exhaust.Name = "Exhaust"
	exhaust.CFrame = CFrame.fromMatrix(EXHAUST, Vector3.xAxis, -Vector3.yAxis) -- its +Y backward
	exhaust.Parent = rocket

	local smoke = Instance.new("ParticleEmitter")
	smoke.Name = "Smoke"
	smoke.Enabled = false
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Color = ColorSequence.new(Color3.fromRGB(210, 210, 210), Color3.fromRGB(140, 140, 140))
	smoke.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(0.6, 0.65),
		NumberSequenceKeypoint.new(1, 1),
	})
	smoke.Size = NumberSequence.new(0.5, 2.2)
	smoke.Lifetime = NumberRange.new(0.9, 1.3)
	smoke.Rate = 70
	smoke.Speed = NumberRange.new(0.5, 1.5)
	smoke.SpreadAngle = Vector2.new(10, 10)
	smoke.Rotation = NumberRange.new(0, 360)
	smoke.RotSpeed = NumberRange.new(-30, 30)
	smoke.Acceleration = Vector3.new(0, 1.5, 0)
	smoke.Drag = 1
	smoke.EmissionDirection = Enum.NormalId.Top
	smoke.Parent = exhaust

	local flame = Instance.new("ParticleEmitter")
	flame.Name = "Flame"
	flame.Enabled = false
	flame.Texture = "rbxasset://textures/particles/fire_main.dds"
	flame.Color = ColorSequence.new(Color3.fromRGB(255, 210, 90), Color3.fromRGB(255, 90, 20))
	flame.LightEmission = 1
	flame.Transparency = NumberSequence.new(0.1, 1)
	flame.Size = NumberSequence.new(0.45, 0.1)
	flame.Lifetime = NumberRange.new(0.08, 0.15)
	flame.Rate = 120
	flame.Speed = NumberRange.new(4, 6)
	flame.SpreadAngle = Vector2.new(8, 8)
	flame.EmissionDirection = Enum.NormalId.Top
	flame.Parent = exhaust
end

local weapons = ReplicatedStorage.Shared.Assets.Weapons

local function findImport(): (Model?, MeshPart?, MeshPart?)
	for _, child in workspace:GetChildren() do
		if child:IsA("Model") then
			local body, rocket = child:FindFirstChild("Body", true), child:FindFirstChild("Rocket", true)
			if body and body:IsA("MeshPart") and rocket and rocket:IsA("MeshPart") then
				return child, body, rocket
			end
		end
	end
	return nil, nil, nil
end

local import, body, rocket = findImport()
assert(import and body and rocket, "RigRocketLauncher: no imported model with Body and Rocket MeshParts in Workspace")

local recording = ChangeHistoryService:TryBeginRecording("RigRocketLauncher")

if math.abs(body.Size.Y / BODY_LENGTH - 1) > 0.05 then
	import:ScaleTo(import:GetScale() * BODY_LENGTH / body.Size.Y)
end
local offset = body.CFrame:PointToObjectSpace(rocket.Position)
if (offset - ROCKET_FROM_BODY).Magnitude > 0.1 then
	if recording then
		ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Cancel)
	end
	error(`RigRocketLauncher: the Rocket is at {offset} from the Body, not {ROCKET_FROM_BODY}; re-export with export_roblox.py`)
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

local backblast = Instance.new("Attachment")
backblast.Name = "Backblast"
backblast.CFrame = CFrame.lookAt(BACKBLAST, BACKBLAST - Vector3.yAxis) -- facing back
backblast.Parent = handle

for _, part in { body, rocket } do
	part.Anchored = true
	part.CanCollide = false
	part.Parent = model
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = handle
	weld.Part1 = part
	weld.Parent = part
end
addExhaust(rocket)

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

print(string.format("RigRocketLauncher: Body %s, Rocket at %s from the Body, Muzzle at %s", tostring(body.Size), tostring(offset), tostring(muzzle.Position)))
