--[[
	Mouth

	Where an enemy spits or breathes from (Lob, Cone): a "Mouth" Attachment
	anywhere in its model, else its Head, else its root.
]]

local Mouth = {}

function Mouth.Position(enemy): Vector3
	local model = enemy.Model
	local mouth = model and model:FindFirstChild("Mouth", true)
	if mouth and mouth:IsA("Attachment") then
		return mouth.WorldPosition
	end
	local head = model and model:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		return head.Position
	end
	return enemy.Root.Position
end

return Mouth
