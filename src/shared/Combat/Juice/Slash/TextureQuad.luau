--[[
	TextureQuad

	A flat square showing one image (VFX Studio's slash textures), lying in its
	frame's XZ plane round the frame's centre. It's a copy of the
	Effects.Slash.ImageQuad template: an invisible thin part with the image on
	a SurfaceGui on both faces (a SurfaceGui draws only on its own face, and a
	right-to-left slash flips its plane over). LightInfluence 0 and a
	Brightness above 1 make it glow and bloom like a beam.

	The image's top lies toward the frame's -Z, as seen on its Top face. Angles
	follow BeamArc: 0 is -Z, growing toward +X. `Turn` points the direction the
	image shows at `textureAngle` (degrees clockwise from the image's top, as
	seen on its Top face) toward `angle`.
]]

--//Modules
local SlashAssets = require(script.Parent.SlashAssets)
local WorldFilter = require(script.Parent.Parent.Parent.WorldFilter)

export type TextureQuad = {
	Holder: BasePart,
	Place: (self: TextureQuad, frame: CFrame, size: number, transparency: number) -> (),
}

local TextureQuad = {}
TextureQuad.__index = TextureQuad

-- A new quad showing `image`, tinted `color`, glowing at `brightness`. Nil if
-- the template is missing. Destroy it with its Holder.
function TextureQuad.new(image: string, color: Color3, brightness: number): TextureQuad?
	local part = SlashAssets.Clone("ImageQuad") :: BasePart?
	if not part then
		return nil
	end
	local labels = {}
	for _, gui in part:GetChildren() do
		if gui:IsA("SurfaceGui") then
			gui.Brightness = brightness
			local label = gui:FindFirstChildWhichIsA("ImageLabel")
			if label then
				label.Image = image
				label.ImageColor3 = color
				label.ImageTransparency = 1
				table.insert(labels, label)
			end
		end
	end
	part.Parent = WorldFilter.PropsFolder()
	return setmetatable({ Holder = part, Labels = labels }, TextureQuad) :: any
end

-- `frame` turned so the image's `textureAngle` points at `angle`.
function TextureQuad.Turn(frame: CFrame, angle: number, textureAngle: number): CFrame
	-- Turning about +Y moves -Z toward -X, so it lowers the angle.
	return frame * CFrame.Angles(0, -math.rad(angle - textureAngle), 0)
end

-- Places it round `frame`'s centre, `size` studs square, at `transparency`.
function TextureQuad:Place(frame: CFrame, size: number, transparency: number)
	local part = self.Holder
	part.Size = Vector3.new(size, part.Size.Y, size)
	part.CFrame = frame
	for _, label in self.Labels do
		label.ImageTransparency = transparency
	end
end

return TextureQuad
