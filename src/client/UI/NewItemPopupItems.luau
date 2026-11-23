--[[
	NewItemPopupItems

	What the new-item popup (NewItemPopupController) shows and does for each
	AffordabilityService key. The id is that feature's candidate the server
	picked: a weapon id, a trail/aura id, or the next base level as a string.

	  Describe(key, id)  the popup's name, price, stat line and picture (an
	                     Image, or a Model template for the Preview viewport,
	                     turned by Rotation)
	  Open(key, id)      what the popup's button does: opens the weapon shop
	                     scrolled to the weapon, upgrades the base (the sign
	                     sits on the plot, far from the fights), or opens the
	                     Aura & Trail panel. May yield.

	Ported from Throw Food for Animals' NewItemPopupItems, with this game's
	kinds.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local AurasConfig = require(ReplicatedStorage.Shared.Configs.AurasConfig)
local BaseUpgradesConfig = require(ReplicatedStorage.Shared.Configs.BaseUpgradesConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local TrailsConfig = require(ReplicatedStorage.Shared.Configs.TrailsConfig)
local WeaponShopConfig = require(ReplicatedStorage.Shared.Configs.WeaponShopConfig)
local WeaponsConfig = require(ReplicatedStorage.Shared.Configs.WeaponsConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Combat
local WeaponStats = require(ReplicatedStorage.Shared.Combat.WeaponStats)

--//Controllers
local PopupController = require(script.Parent.PopupController)
local UIRef = require(script.Parent.UIRef)
local WeaponShopController = require(script.Parent.Parent.Combat.WeaponShopController)

export type Item = {
	Name: string,
	Price: number,
	Stat: string,
	Image: string?,
	Model: Model?,
	-- How the Model is turned before it's framed (a weapon lies along +Y).
	Rotation: CFrame?,
}

type Kind = {
	Describe: (id: string) -> Item?,
	Open: (id: string) -> (),
}

local NewItemPopupItems = {}

local Assets = ReplicatedStorage.Shared.Assets

local function FirstImage(root: Instance?): string?
	local image = root and root:FindFirstChildWhichIsA("ImageLabel", true)
	return image and image.Image
end

-- A trail/aura's icon, read off its card in the Aura & Trail panel
-- (Main.Frames["Aura/Trail"].<Trails|Auras>.<id>) so the two never drift.
local function CardImage(listName: string, id: string): string?
	local panel = UIRef.Main():FindFirstChild("Frames")
	panel = panel and panel:FindFirstChild("Aura/Trail")
	local list = panel and panel:FindFirstChild(listName, true)
	return FirstImage(list and list:FindFirstChild(id))
end

local function Plural(count: number, word: string): string
	return if count == 1 then `{count} {word}` else `{count} {word}s`
end

local Weapon: Kind = {
	Describe = function(id)
		local weapon = WeaponsConfig.Items[id]
		if not weapon then
			return nil
		end
		local model = Assets.Weapons:FindFirstChild(weapon.Model)
		return {
			Name = weapon.Name,
			Price = weapon.Price,
			Stat = TextTemplate.Fill(WeaponShopConfig.CARD.POWER_TEXT, {
				dps = NumberFormat.Format(math.floor(WeaponStats.DamagePerSecond(weapon))),
			}),
			-- The weapon's shop artwork; its model spins only when it has none.
			Image = WeaponShopController.ArtworkOf(id),
			Model = if model and model:IsA("Model") then model else nil,
			Rotation = WeaponShopConfig.CARD.MODEL_ROTATION,
		}
	end,
	Open = WeaponShopController.ShowWeapon,
}

local BaseUpgrade: Kind = {
	Describe = function(id)
		local level = tonumber(id)
		local config = level and BaseUpgradesConfig.Levels[level]
		local previous = level and BaseUpgradesConfig.Levels[level - 1]
		if not (config and previous and config.UpgradeCost) then
			return nil
		end
		return {
			Name = `Level {level} Base`,
			Price = config.UpgradeCost,
			Stat = `+{Plural(config.AnimalCapacity - previous.AnimalCapacity, "Animal Slot")}`,
		}
	end,
	Open = function()
		Net:RemoteEvent(RemoteConfig.Base.RequestUpgrade.Name):FireServer()
	end,
}

-- Trails and auras are the same shape, and only cosmetic here.
local function Cosmetic(config: { Items: { [string]: any } }, listName: string): Kind
	return {
		Describe = function(id)
			local item = config.Items[id]
			if not item then
				return nil
			end
			return {
				Name = item.Name,
				Price = item.CashCost,
				Stat = "Cosmetic",
				Image = CardImage(listName, id),
			}
		end,
		Open = function()
			local panel = UIRef.Main():FindFirstChild("Frames")
			panel = panel and panel:FindFirstChild("Aura/Trail")
			if panel and panel:IsA("Frame") then
				PopupController.Open(panel)
			end
		end,
	}
end

local kinds: { [string]: Kind } = {
	Weapon = Weapon,
	BaseUpgrade = BaseUpgrade,
	Trail = Cosmetic(TrailsConfig, "Trails"),
	Aura = Cosmetic(AurasConfig, "Auras"),
}

function NewItemPopupItems.Describe(key: string, id: string): Item?
	local kind = kinds[key]
	return kind and kind.Describe(id)
end

function NewItemPopupItems.Open(key: string, id: string)
	local kind = kinds[key]
	if kind then
		kind.Open(id)
	end
end

return NewItemPopupItems
