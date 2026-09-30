-- Tag a GuiObject "Floaty" to make it bob around its base position (see
-- client UIEffects/Floaty). Each field can be overridden per element with an
-- attribute of the same name prefixed "Floaty", e.g. FloatyAmplitudeY = 10.
return {
    AmplitudeX = 3, -- px
    AmplitudeY = 6, -- px
    Period = 2.2, -- seconds per full bob
    RotationAmplitude = 0, -- degrees; 0 disables the tilt
}
