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
        -- Quick white pop, short enough to see what it reveals (the fuse).
        Burst = {
            Color = Color3.fromRGB(255, 255, 255),
            HoldDuration = 0.05,
            FadeDuration = 0.5,
            Sounds = {},
        },
        -- Golden Hour starting: a warm pop that fades a little slower than Green.
        Gold = {
            Color = Color3.fromRGB(255, 200, 60),
            HoldDuration = 0.05,
            FadeDuration = 0.6,
            Sounds = { "CashRegister" },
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
