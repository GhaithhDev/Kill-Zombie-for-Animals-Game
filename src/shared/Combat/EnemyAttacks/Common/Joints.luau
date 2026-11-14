--[[
	Joints

	Finds a rig's Motor6D by name, for the attacks that pose joints in code
	(Common/Arms, Common/Jaw). Some rigs name a joint after the part it
	moves, inside that part (the Swampjaw's MeshPart "Shoulder_R" holds the
	Motor6D "Shoulder_R"), so a plain FindFirstChild(name, true) finds the
	part first; this looks for the Motor6D itself.
]]

local Joints = {}

-- The model's first Motor6D named `name`, or nil.
function Joints.Find(model: Model, name: string): Motor6D?
	for _, descendant in model:GetDescendants() do
		if descendant.Name == name and descendant:IsA("Motor6D") then
			return descendant
		end
	end
	return nil
end

return Joints
