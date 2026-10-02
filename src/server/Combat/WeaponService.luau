--[[
	WeaponService

	Every player always holds one weapon. It isn't a Tool: it's a model welded
	into the right hand on every spawn, created here so everyone sees it. The
	server decides which weapon it is (DEFAULT_WEAPON until the weapon UI
	exists), and WeaponValidator asks it whether a hit could have come
	from that weapon.

	While the player holds any Tool (an animal) the weapon is hidden
	and can't hit anything.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

--//Configs
local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local WeaponsConfig = require(ReplicatedStorage.Shared.Configs.WeaponsConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Modules
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

local WeaponModels = ReplicatedStorage.Shared.Assets.Weapons

local WEAPON_ID_ATTRIBUTE = "WeaponId"
local HIDDEN_ATTRIBUTE = "Hidden"
local BASE_TRANSPARENCY_ATTRIBUTE = "BaseTransparency"

local WeaponService = {}

local equipped: { [Player]: string } = {}
local equippedAt: { [Player]: number } = {}

local function findWeaponModel(character: Model): Model?
	for _, child in character:GetChildren() do
		if child:IsA("Model") and child:GetAttribute(WEAPON_ID_ATTRIBUTE) then
			return child
		end
	end
	return nil
end

local function isToolHeld(character: Model): boolean
	return character:FindFirstChildOfClass("Tool") ~= nil
end

local function setHidden(model: Model, hidden: boolean)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Transparency = if hidden then 1 else part:GetAttribute(BASE_TRANSPARENCY_ATTRIBUTE) or 0
		end
	end
	model:SetAttribute(HIDDEN_ATTRIBUTE, hidden)
end

local function attach(player: Player)
	local character = player.Character
	local humanoid = character and character:WaitForChild("Humanoid", 5) :: Humanoid?
	if not character or not humanoid then
		return
	end

	local oldModel = findWeaponModel(character)
	if oldModel then
		oldModel:Destroy()
	end

	local weaponId = equipped[player]
	local config = WeaponsConfig.Items[weaponId]
	local template = config and WeaponModels:FindFirstChild(config.Model)
	if not template then
		warn(`WeaponService: no model under Assets.Weapons for {weaponId}`)
		return
	end

	local handName = if humanoid.RigType == Enum.HumanoidRigType.R15 then "RightHand" else "Right Arm"
	local hand = character:WaitForChild(handName, 5) :: BasePart?
	local grip = hand and hand:WaitForChild("RightGripAttachment", 5) :: Attachment?
	if not hand or not grip or character.Parent == nil then
		return
	end

	local model = template:Clone()
	-- Arrives on clients whole, so the weapon's juice finds its attachments
	-- and parts (a swap could otherwise show up before its parts did).
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = false
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.Massless = true
			part:SetAttribute(BASE_TRANSPARENCY_ATTRIBUTE, part.Transparency)
		end
	end

	-- Moved into place before welding: the model's own WeldConstraints lock in
	-- whatever offsets the parts have when they activate, so the whole model
	-- has to already be where the hand weld will hold it.
	local gripOffset = grip.CFrame * (config.Grip or CombatConfig.DEFAULT_GRIP)
	model:PivotTo(hand.CFrame * gripOffset * model.PrimaryPart.PivotOffset)

	local weld = Instance.new("Weld")
	weld.Part0 = hand
	weld.Part1 = model.PrimaryPart
	weld.C0 = gripOffset
	weld.Parent = model.PrimaryPart

	model.Name = "EquippedWeapon"
	model:SetAttribute(WEAPON_ID_ATTRIBUTE, weaponId)
	setHidden(model, isToolHeld(character))
	model.Parent = character

	equippedAt[player] = os.clock()
end

local function onCharacterAdded(player: Player, character: Model)
	local function refreshHidden(child: Instance)
		if not child:IsA("Tool") then
			return
		end
		-- ChildRemoved fires before the Tool is fully gone from the character.
		task.defer(function()
			local model = findWeaponModel(character)
			if model then
				setHidden(model, isToolHeld(character))
			end
		end)
	end
	character.ChildAdded:Connect(refreshHidden)
	character.ChildRemoved:Connect(refreshHidden)

	attach(player)
end

local function equip(player: Player, weaponId: string)
	equipped[player] = weaponId
	player:SetAttribute("EquippedWeapon", weaponId)
	attach(player)
end

-- The weapon the player is holding and when it was equipped (os.clock).
function WeaponService.GetEquipped(player: Player): (string?, number)
	return equipped[player], equippedAt[player] or 0
end

-- Alive, weapon in hand and not hidden behind a Tool.
function WeaponService.CanAttack(player: Player): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return false
	end
	local model = findWeaponModel(character)
	return model ~= nil and model:GetAttribute(HIDDEN_ATTRIBUTE) ~= true
end

local function onCycleWeapon(player: Player)
	if not RunService:IsStudio() then
		return
	end
	local index = table.find(WeaponsConfig.Order, equipped[player]) or 0
	local weaponId = WeaponsConfig.Order[index % #WeaponsConfig.Order + 1]
	task.spawn(equip, player, weaponId)
	Notify.Send(player, "success", `Equipped {WeaponsConfig.Items[weaponId].Name}!`)
end

local function setupPlayer(player: Player)
	equipped[player] = CombatConfig.DEFAULT_WEAPON
	player:SetAttribute("EquippedWeapon", CombatConfig.DEFAULT_WEAPON)

	player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)
	if player.Character then
		task.spawn(onCharacterAdded, player, player.Character)
	end
end

function WeaponService.Start()
	Net:Connect(RemoteConfig.Combat.CycleWeapon.Name, onCycleWeapon)

	for _, player in Players:GetPlayers() do
		task.spawn(setupPlayer, player)
	end
	Players.PlayerAdded:Connect(setupPlayer)
	Players.PlayerRemoving:Connect(function(player)
		equipped[player] = nil
		equippedAt[player] = nil
	end)
end

return WeaponService
