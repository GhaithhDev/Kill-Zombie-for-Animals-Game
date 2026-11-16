--[[
	BoneStrip

	A strip of cloth bent by code (the Pharaoh Mummy's bandage, Lash): a
	skinned MeshPart whose bones (B00, B01... from one end to the other, each
	a direct child of a root bone) are placed every frame along a path, so
	the same strip can roll up, unroll, ripple and wrap round a player.
	Built by RobloxDev/Art/KillZombies/kz_bone_strip.py.

	The path is a function of arc length from the strip's tip (its last
	bone): `path(s)` returns where that point is and which way its flat face
	looks. Each bone is placed there, turned so the strip runs along the path
	toward the tip with its face that way. Spacing the bones by their rest
	distance keeps the cloth from stretching.

	A bone's world CFrame can be set straight away; the mesh follows on the
	next frame. It cost about 0.2ms a frame for a 17-bone test strip; the
	bandage has 31.
]]

local BoneStrip = {}
BoneStrip.__index = BoneStrip

-- Studs either side of a point the path is sampled at to find its direction.
local TANGENT_STEP = 0.4

export type Path = (s: number) -> (Vector3, Vector3)

export type BoneStrip = typeof(setmetatable(
	{} :: {
		Part: BasePart,
		Bones: { Bone },
		Offsets: { CFrame },
		Spacing: number,
		Length: number,
	},
	BoneStrip
))

-- A frame at `position` with -Z along `tangent` and Y as near `normal` as
-- it can be while square to the tangent.
local function frame(position: Vector3, tangent: Vector3, normal: Vector3): CFrame
	local right = tangent:Cross(normal)
	if right.Magnitude < 1e-4 then
		right = tangent:Cross(Vector3.xAxis)
		if right.Magnitude < 1e-4 then
			right = tangent:Cross(Vector3.zAxis)
		end
	end
	right = right.Unit
	return CFrame.fromMatrix(position, right, right:Cross(tangent).Unit, -tangent)
end

-- Whether `part` has the bones a strip needs (for a kind's Validate).
function BoneStrip.Check(part: BasePart?, where: string)
	if not part or not part:FindFirstChild("B00", true) or not part:FindFirstChild("B01", true) then
		error(`{where}: its strip needs bones B00, B01... (kz_bone_strip.py)`)
	end
end

-- Takes a fresh copy of a strip template, already in the world, as it was
-- authored (straight, at rest).
function BoneStrip.new(part: BasePart): BoneStrip
	local bones: { Bone } = {}
	local index = 0
	while true do
		local bone = part:FindFirstChild(string.format("B%02d", index), true)
		if not bone or not bone:IsA("Bone") then
			break
		end
		table.insert(bones, bone)
		index += 1
	end
	assert(#bones >= 2, "BoneStrip: needs at least two bones")
	local first, last = bones[1].WorldPosition, bones[#bones].WorldPosition
	local tangent = (last - first).Unit
	local normal = part.CFrame.UpVector
	local offsets = {}
	for i, bone in bones do
		offsets[i] = frame(bone.WorldPosition, tangent, normal):Inverse() * bone.WorldCFrame
	end
	local length = (last - first).Magnitude
	return setmetatable({
		Part = part,
		Bones = bones,
		Offsets = offsets,
		Spacing = length / (#bones - 1),
		Length = length,
	}, BoneStrip)
end

-- Places every bone along `path` (see the header).
function BoneStrip.Place(self: BoneStrip, path: Path)
	local count = #self.Bones
	for i, bone in self.Bones do
		local s = (count - i) * self.Spacing
		local position, normal = path(s)
		local ahead = path(math.max(s - TANGENT_STEP, 0))
		local behind = path(s + TANGENT_STEP)
		local tangent = ahead - behind
		if tangent.Magnitude < 1e-4 then
			tangent = -self.Part.CFrame.LookVector
		end
		bone.WorldCFrame = frame(position, tangent.Unit, normal) * self.Offsets[i]
	end
end

-- The tip bone's world CFrame (-Z along the strip toward the tip).
function BoneStrip.TipFrame(self: BoneStrip): CFrame
	local bone = self.Bones[#self.Bones]
	return bone.WorldCFrame * self.Offsets[#self.Bones]:Inverse()
end

function BoneStrip.Destroy(self: BoneStrip)
	self.Part:Destroy()
	table.clear(self.Bones)
end

return BoneStrip
