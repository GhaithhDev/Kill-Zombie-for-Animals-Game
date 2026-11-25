--[[
	WeaponPadsController

	The weapon pads (WeaponShopConfig.PADS): every weapon floats and spins over
	its pad, a part under Workspace.Functional.WeaponPads named by the weapon's
	id, with a sign and a prompt that follow what's owned (WeaponLadderClient).
	Any weapon not owned yet is for sale here, in any order (the shop frame
	only offers the next one):

	  Equipped   sign "EQUIPPED", no prompt
	  Owned      prompt Equip
	  ForSale    prompt Purchase, the price on the sign (buys and reveals it;
	             the server refuses it if the player can't afford it)

	All of it is built on this client. Pads that stream out take their weapon
	with them and get it back when they stream in.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

--//Configs
local WeaponShopConfig = require(ReplicatedStorage.Shared.Configs.WeaponShopConfig)
local WeaponsConfig = require(ReplicatedStorage.Shared.Configs.WeaponsConfig)

--//Packages
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Combat
local JuiceDirector = require(ReplicatedStorage.Shared.Combat.Juice.JuiceDirector)

--//Controllers
local WeaponLadderClient = require(script.Parent.WeaponLadderClient)

local PADS = WeaponShopConfig.PADS
-- How a weapon is turned over its pad, by PADS.ORIENTATION. Models are built
-- along the Handle's +Y (the barrel) with their top toward +Z.
local DISPLAY_ROTATIONS = {
	-- Barrel across, top up.
	Horizontal = CFrame.fromMatrix(Vector3.zero, Vector3.zAxis, Vector3.xAxis, Vector3.yAxis),
	-- Barrel up, as built.
	Vertical = CFrame.identity,
}
local DISPLAY_ROTATION = DISPLAY_ROTATIONS[PADS.ORIENTATION]
assert(DISPLAY_ROTATION, `WeaponShopConfig.PADS.ORIENTATION must be Horizontal or Vertical, not {PADS.ORIENTATION}`)

type Pad = {
	WeaponId: string,
	Part: BasePart,
	Model: Model,
	-- The model's pivot relative to its bounding box's centre.
	Centering: CFrame,
	-- Studs it floats above FLOAT_HEIGHT, so a weapon PadScale made bigger
	-- keeps its bottom where a normal-size one's is instead of sinking into the pad.
	Lift: number,
	Prompt: ProximityPrompt,
	Name: TextLabel,
	Status: TextLabel,
	Phase: number,
}

local WeaponPadsController = {}

local pads: { [BasePart]: Pad } = {}
local folder: Folder? = nil

local fill = TextTemplate.Fill

local function stateOf(weaponId: string): string
	if WeaponLadderClient.GetEquipped() == weaponId then
		return "Equipped"
	elseif WeaponLadderClient.Owns(weaponId) then
		return "Owned"
	end
	return "ForSale"
end

local function refreshPad(pad: Pad)
	local state = stateOf(pad.WeaponId)
	local config = WeaponsConfig.Items[pad.WeaponId]
	pad.Status.Text = fill(PADS.SIGN[state], { price = NumberFormat.Format(config.Price) })
	pad.Status.TextColor3 = PADS.SIGN_COLORS[state]

	local prompt = pad.Prompt
	prompt.Enabled = state ~= "Equipped"
	prompt.ObjectText = config.Name
	prompt.ActionText = if state == "ForSale"
		then `{PADS.PURCHASE_ACTION} ${NumberFormat.Format(config.Price)}`
		else PADS.EQUIP_ACTION
end

local function refreshAll()
	for _, pad in pads do
		refreshPad(pad)
	end
end

local function removePad(part: BasePart)
	local pad = pads[part]
	if pad then
		pads[part] = nil
		pad.Model:Destroy()
		pad.Prompt.Parent:Destroy()
	end
end

local function addPad(part: Instance)
	if not part:IsA("BasePart") or pads[part] then
		return
	end
	local weaponId = part.Name
	local config = WeaponsConfig.Items[weaponId]
	local template = config and ReplicatedStorage.Shared.Assets.Weapons:FindFirstChild(config.Model)
	if not template then
		warn(`WeaponPadsController: pad {weaponId} isn't a weapon with a model`)
		return
	end

	local model = template:Clone() :: Model
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
		end
	end
	-- Its longest side on the pad, in studs (the weapon's PadScale, if any).
	local displaySize = PADS.DISPLAY_SIZE * (config.PadScale or 1)
	local _, extents = model:GetBoundingBox()
	local longest = math.max(extents.X, extents.Y, extents.Z)
	if longest > 0 then
		model:ScaleTo(model:GetScale() * displaySize / longest)
	end
	model:PivotTo(CFrame.new())
	local box, boxSize = model:GetBoundingBox()
	-- Its height on the pad: the model's +Z when laid across (top up), its +Y
	-- when stood up. Half of what PadScale added to it goes under it as lift.
	local height = if PADS.ORIENTATION == "Horizontal" then boxSize.Z else boxSize.Y
	local lift = height / 2 * (1 - 1 / (config.PadScale or 1))
	model.Parent = folder

	-- The prompt and sign hang off an attachment where the weapon floats.
	local anchor = Instance.new("Attachment")
	anchor.Name = "WeaponPadAnchor"
	anchor.Position = Vector3.new(0, part.Size.Y / 2 + PADS.FLOAT_HEIGHT, 0)
	anchor.Parent = part

	local prompt = Instance.new("ProximityPrompt")
	prompt.MaxActivationDistance = PADS.PROMPT_DISTANCE
	prompt.HoldDuration = PADS.PROMPT_HOLD
	prompt.RequiresLineOfSight = false
	prompt.Parent = anchor

	local sign = Instance.new("BillboardGui")
	sign.Size = UDim2.fromScale(8, 2.4)
	sign.StudsOffsetWorldSpace = Vector3.new(0, lift + displaySize * 0.6 + 1.2, 0)
	sign.AlwaysOnTop = false
	sign.LightInfluence = 0
	sign.MaxDistance = 80
	sign.Parent = anchor
	local name = Instance.new("TextLabel")
	name.Size = UDim2.fromScale(1, 0.55)
	name.BackgroundTransparency = 1
	name.FontFace = Font.new("rbxasset://fonts/families/DenkOne.json")
	name.TextScaled = true
	name.TextColor3 = Color3.new(1, 1, 1)
	name.Text = config.Name
	name.Parent = sign
	Instance.new("UIStroke").Parent = name
	local status = name:Clone()
	status.Position = UDim2.fromScale(0, 0.55)
	status.Size = UDim2.fromScale(1, 0.45)
	status.Parent = sign

	local pad: Pad = {
		WeaponId = weaponId,
		Part = part,
		Model = model,
		Centering = box:Inverse(),
		Lift = lift,
		Prompt = prompt,
		Name = name,
		Status = status,
		Phase = math.random() * math.pi * 2,
	}
	pads[part] = pad

	prompt.Triggered:Connect(function()
		local state = stateOf(weaponId)
		if state == "ForSale" then
			-- Revealed in the middle of the hub, clear of the floating weapons.
			WeaponLadderClient.Buy(weaponId, true)
		elseif state == "Owned" then
			WeaponLadderClient.Equip(weaponId)
			JuiceDirector.PlaySound(PADS.EQUIP_SOUND)
		end
	end)
	refreshPad(pad)
end

function WeaponPadsController.Start()
	local newFolder = Instance.new("Folder")
	newFolder.Name = "WeaponPadDisplays"
	newFolder.Parent = Workspace
	folder = newFolder

	local padsFolder = Workspace:WaitForChild("Functional"):WaitForChild("WeaponPads")
	for _, part in padsFolder:GetChildren() do
		addPad(part)
	end
	padsFolder.ChildAdded:Connect(addPad)
	padsFolder.ChildRemoved:Connect(function(part)
		if part:IsA("BasePart") then
			removePad(part)
		end
	end)

	WeaponLadderClient.Changed:Connect(refreshAll)

	local spin = 0
	RunService.RenderStepped:Connect(function(dt)
		spin += math.rad(PADS.SPIN_SPEED) * dt
		local now = os.clock()
		local camera = Workspace.CurrentCamera
		local cameraPosition = camera and camera.CFrame.Position
		for part, pad in pads do
			if not part.Parent then
				continue
			end
			if cameraPosition and (part.Position - cameraPosition).Magnitude > PADS.DRAW_DISTANCE then
				continue -- too far to see it spin
			end
			local bob = math.sin(now * PADS.BOB_SPEED + pad.Phase) * PADS.BOB_HEIGHT
			local centre = part.Position + Vector3.yAxis * (part.Size.Y / 2 + PADS.FLOAT_HEIGHT + pad.Lift + bob)
			pad.Model:PivotTo(CFrame.new(centre) * CFrame.Angles(0, spin + pad.Phase, 0) * DISPLAY_ROTATION * pad.Centering)
		end
	end)

	refreshAll()
end

return WeaponPadsController
