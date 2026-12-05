local PlotConfig = {}

PlotConfig.OWNER_ATTRIBUTE = "Owner"
-- Client-only attribute HidePetsController puts on each part it hides, holding
-- the part's own Transparency so showing the pet again restores it exactly.
PlotConfig.HIDDEN_PET_TRANSPARENCY_ATTRIBUTE = "HidePetsOriginalTransparency"
PlotConfig.UNOWNED_OWNER_ID = 0
PlotConfig.DEFAULT_UPGRADE_LEVEL = "1"

-- Studs from the base's edge within which its icon and white outline
-- (PlotHighlight) both hide, as the player walks up to it.
PlotConfig.ICON_EDGE_PADDING = 50

-- Studs above the base's bounding box the player still counts as in it
-- (PlotController.InBaseChanged: the offline-earnings HUD label).
PlotConfig.IN_BASE_HEIGHT_PADDING = 10
PlotConfig.ICON_ACTION_DEBOUNCE = 0.5
PlotConfig.ICON_TWEEN_INFO = TweenInfo.new(0.4)
PlotConfig.ICON_SIZE = UDim2.fromScale(20, 20)
PlotConfig.ICON_HIDDEN_SIZE = UDim2.fromOffset(0, 0)
PlotConfig.ICON_WORLD_OFFSET = Vector3.new(0, -5, 0)

-- Where a character spawns (BaseSpawnService): in the owner's base, between
-- its middle and its pen door, facing the door. A tutorial step's SpawnAt
-- (TutorialConfig.SPAWN) takes over while it's the current step.
PlotConfig.SPAWN = {
	-- Share of the way from the base's middle to its pen door (0 the middle,
	-- 1 the door).
	TOWARD_DOOR = 0.4,
	-- Studs above the base's root part the character's pivot lands at.
	LIFT = 3.5,
	-- Seconds the root stays anchored after the move, so the character can't
	-- fall through floor the client hasn't drawn yet.
	ANCHOR_TIME = 0.5,
	-- Seconds to wait for the player's plot before falling back to the hub.
	PLOT_WAIT = 10,
}

-- Placing an animal with a gamepad (PlaceAnimalController): R2 drops the held
-- animal on the ground this many studs in front of the character.
PlotConfig.GAMEPAD_PLACE_KEY = Enum.KeyCode.ButtonR2
PlotConfig.GAMEPAD_PLACE_DISTANCE = 5
-- How far up and down from the character's middle the ground is looked for.
PlotConfig.GAMEPAD_PLACE_PROBE = 12

return PlotConfig
