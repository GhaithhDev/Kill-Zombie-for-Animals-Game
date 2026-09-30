-- Tag a GuiObject "Shiny" to sweep a diagonal shine band across it (see client
-- UIEffects/Shiny). Each field can be overridden per element with an attribute
-- of the same name prefixed "Shiny", e.g. ShinyInterval = 5.
return {
    Interval = 3, -- seconds between sweeps
    SweepTime = 0.6, -- seconds for one left-to-right pass
    Angle = 35, -- gradient rotation in degrees
    BandWidth = 0.12, -- fraction of the element the band covers
    BandTransparency = 0.55, -- transparency at the band's brightest point
    Color = Color3.fromRGB(255, 255, 255),
}
