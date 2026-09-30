-- Tag a GuiObject "RayBackground" to spin a sunburst behind it (see client
-- UIEffects/RayBackground). Each field can be overridden per element with an
-- attribute of the same name prefixed "Ray", e.g. RayPeriod = 6, RaySpread = 3.
--
-- Placement (attribute RayPlacement = "Child" | "Behind"; defaults by class):
--   Child  - Frames: rays fill the element as a child, behind its other children.
--   Behind - ImageLabel/ImageButton/TextLabel/TextButton: rays become a sibling one
--            ZIndex below the element, centred on it, Spread x its diagonal wide.
--            Set ClipsDescendants = true on the parent card to cut them at its edge.
--            Not for elements positioned by a UIListLayout/UIGridLayout (the layout
--            would position the rays too); tag a wrapper Frame instead.
return {
    Image = "rbxassetid://98499047233042",
    Period = 10, -- seconds per full rotation
    ImageTransparency = 0.35,
    ImageColor = Color3.fromRGB(255, 255, 255),
    Padding = 1.05, -- multiplier on the container's diagonal so the rays never show an edge
    Spread = 1.2, -- Behind mode: how far the rays extend, as a multiple of the element's diagonal
}
