-- Full-screen colour flash (see client UIEffects/FlashScreen). Sounds are
-- SoundService.SFX child names; missing ones are skipped.
return {
    Modes = {
        White = {
            Color = Color3.fromRGB(255, 255, 255),
            HoldDuration = 1,
            FadeDuration = 3,
            Sounds = { "FlashWhite", "FlashWhite2" },
        },
        Green = {
            Color = Color3.fromRGB(0, 255, 0),
            HoldDuration = 0.05,
            FadeDuration = 0.35,
            Sounds = { "FlashGreen" },
        },
        Red = {
            Color = Color3.fromRGB(255, 0, 0),
            HoldDuration = 0.05,
            FadeDuration = 0.35,
            Sounds = { "FlashRed" },
        },
    },
}
