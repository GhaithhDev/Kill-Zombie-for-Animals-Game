local InventoryConfig = {}

InventoryConfig.CATEGORY_ATTRIBUTE = "Category"
InventoryConfig.RARITY_ATTRIBUTE = "Rarity"
InventoryConfig.ACTIVE_CATEGORY_ATTRIBUTE = "ActiveCategory"

InventoryConfig.Categories = {
	Pets = "Pets",
}

InventoryConfig.DEFAULT_CATEGORY = InventoryConfig.Categories.Pets

-- Size of the category tabs (the Pets button) beside the backpack panel, as a
-- share of the panel's height: 1 fills it, 0.5 is half. Throw Food for
-- Animals uses 0.5. Values above 1 are capped (InventoryController).
InventoryConfig.TAB_SCALE = 0.5

return InventoryConfig
