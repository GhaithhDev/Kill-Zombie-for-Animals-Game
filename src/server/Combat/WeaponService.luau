--[[
	WeaponService

	Every player always holds one weapon. It isn't a Tool: it's a model welded
	into the right hand on every spawn, created here so everyone sees it. The
	server decides which weapon it is, and WeaponValidator asks it whether a hit
	could have come from that weapon.

	While the player holds any Tool (an animal) the weapon is hidden
	and can't hit anything.

	The ladder: WeaponsConfig.Order, each weapon for its Price. Any weapon not
	yet owned sells to a player who can afford it (Weapons.Buy, from its pad);
	the shop frame only offers the next one in Order, the player's goal.
	Owned ones are saved in OwnedWeapons (the first is everyone's), the one in
	hand in EquippedWeapon; a purchase equips the new weapon, and Weapons.Equip
	switches to any owned one. Clients get the owned list on Weapons.Owned (a
	table never reaches PlayerData) and the one in hand as the EquippedWeapon
	attribute.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local AdminConfig = require(ReplicatedStorage.Shared.Configs.AdminConfig)
local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local WeaponShopConfig = require(ReplicatedStorage.Shared.Configs.WeaponShopConfig)
local WeaponsConfig = require(ReplicatedStorage.Shared.Configs.WeaponsConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Signal = require(ReplicatedStorage.Shared.Packages.Signal)

--//Modules
local BigNumber = require(ReplicatedStorage.Shared.Modules.BigNumber)
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Services
local AffordabilityService = require(ServerScriptService.Server.Currency.AffordabilityService)
local CurrencyService = require(ServerScriptService.Server.Currency.CurrencyService)
local DataManager = require(ServerScriptService.Server.Data.Manager)
local PainPointOffersService = require(ServerScriptService.Server.Monetization.PainPointOffersService)

local WeaponModels = ReplicatedStorage.Shared.Assets.Weapons

local WEAPON_ID_ATTRIBUTE = "WeaponId"
local HIDDEN_ATTRIBUTE = "Hidden"
local BASE_TRANSPARENCY_ATTRIBUTE = "BaseTransparency"
local OWNED_KEY = "OwnedWeapons"
local EQUIPPED_KEY = "EquippedWeapon"
local AFFORD_KEY = "Weapon"
local TEXT = WeaponShopConfig.TEXT

local WeaponService = {}

-- (player, weaponId): a weapon was bought (Weapons.Buy).
WeaponService.Bought = Signal.new()

local equipped: { [Player]: string } = {}
local equippedAt: { [Player]: number } = {}
-- Players whose saved weapons are loaded (until then they hold the starter
-- and can't buy or switch).
local loaded: { [Player]: true } = {}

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

------------------------------------------------------------------------
-- The ladder
------------------------------------------------------------------------

local function owns(player: Player, weaponId: string): boolean
	return weaponId == WeaponsConfig.STARTER or DataManager.Owns(player, OWNED_KEY, weaponId) == true
end

function WeaponService.Owns(player: Player, weaponId: string): boolean
	return owns(player, weaponId)
end

local function sendOwned(player: Player, boughtId: string?)
	local list = {}
	for _, weaponId in WeaponsConfig.Order do
		if owns(player, weaponId) then
			table.insert(list, weaponId)
		end
	end
	Net:RemoteEvent(RemoteConfig.Weapons.Owned.Name):FireClient(player, list, boughtId)
end

-- Holds the weapon and remembers it for next time.
local function equipAndSave(player: Player, weaponId: string)
	DataManager.Set(player, EQUIPPED_KEY, weaponId)
	if equipped[player] ~= weaponId then
		task.spawn(equip, player, weaponId)
	end
end

-- What the "you can afford it" cue (the new-item popup, the "!") may offer:
-- every weapon above the best one the player owns, with its price.
-- AffordabilityService picks the best one they can afford.
local function getCandidates(player: Player): { AffordabilityService.Candidate }
	local candidates = {}
	if not loaded[player] then
		return candidates
	end
	-- Only what beats the best weapon they own (Order is ranked by power): a
	-- weaker one left unbought isn't worth a popup or a "!".
	local best = 0
	for index, weaponId in WeaponsConfig.Order do
		if owns(player, weaponId) then
			best = index
		end
	end
	for index = best + 1, #WeaponsConfig.Order do
		local weaponId = WeaponsConfig.Order[index]
		table.insert(candidates, { Id = weaponId, Cost = WeaponsConfig.Items[weaponId].Price })
	end
	return candidates
end

local function onBuy(player: Player, weaponId: any): (boolean, string?)
	if typeof(weaponId) ~= "string" or not WeaponsConfig.Items[weaponId] or not loaded[player] then
		return false, "Invalid"
	end
	if owns(player, weaponId) then
		return false, "Owned"
	end

	local price = WeaponsConfig.Items[weaponId].Price
	if not CurrencyService.TrySpend(player, BigNumber.New(price)) then
		Notify.Send(player, "error", TEXT.NOT_ENOUGH)
		PainPointOffersService.OfferCash(player, price)
		return false, "Cash"
	end

	DataManager.SetOwned(player, OWNED_KEY, weaponId, true)
	equipAndSave(player, weaponId)
	AffordabilityService.Refresh(player, AFFORD_KEY)
	sendOwned(player, weaponId)
	WeaponService.Bought:Fire(player, weaponId)
	return true
end

local function onEquip(player: Player, weaponId: any)
	if typeof(weaponId) ~= "string" or not WeaponsConfig.Items[weaponId] or not loaded[player] then
		return
	end
	if owns(player, weaponId) then
		equipAndSave(player, weaponId)
	end
end

-- Devs only (AdminConfig.IsAdmin): the Q key steps through the weapons the
-- player owns.
local function onCycleWeapon(player: Player)
	if not AdminConfig.IsAdmin(player) or not loaded[player] then
		return
	end
	local owned = {}
	for _, weaponId in WeaponsConfig.Order do
		if owns(player, weaponId) then
			table.insert(owned, weaponId)
		end
	end
	local index = table.find(owned, equipped[player]) or 0
	local weaponId = owned[index % #owned + 1]
	equipAndSave(player, weaponId)
	Notify.Send(player, "success", `Equipped {WeaponsConfig.Items[weaponId].Name}!`)
end

local function setupPlayer(player: Player)
	-- The starter until the saved weapons load.
	equipped[player] = WeaponsConfig.STARTER
	player:SetAttribute("EquippedWeapon", WeaponsConfig.STARTER)

	player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)
	if player.Character then
		task.spawn(onCharacterAdded, player, player.Character)
	end

	DataManager.YieldUntilLoadedOrReleased(player)
	if not player:IsDescendantOf(Players) then
		return
	end
	loaded[player] = true
	local saved = DataManager.Get(player, EQUIPPED_KEY)
	if typeof(saved) == "string" and WeaponsConfig.Items[saved] and owns(player, saved) and saved ~= equipped[player] then
		equip(player, saved)
	end
	sendOwned(player, nil)
	AffordabilityService.Refresh(player, AFFORD_KEY)
end

function WeaponService.Start()
	Net:Connect(RemoteConfig.Combat.CycleWeapon.Name, onCycleWeapon)
	Net:Handle(RemoteConfig.Weapons.Buy.Name, onBuy)
	Net:Connect(RemoteConfig.Weapons.Equip.Name, onEquip)
	AffordabilityService.Register(AFFORD_KEY, getCandidates)

	for _, player in Players:GetPlayers() do
		task.spawn(setupPlayer, player)
	end
	Players.PlayerAdded:Connect(setupPlayer)
	Players.PlayerRemoving:Connect(function(player)
		equipped[player] = nil
		equippedAt[player] = nil
		loaded[player] = nil
	end)
end

return WeaponService
