--[[
	IntroConfig

	Everything tunable about the loading screen and the "Presents" screen.

	This lives under ReplicatedFirst, not Shared.Configs, because it has to be
	readable before the rest of the game has replicated. The UI it drives is
	ReplicatedFirst.IntroScreen, authored in Studio.
]]

local IntroConfig = {}

-- Live servers always play the intro. Turn this off to skip it in Studio
-- playtests, where "Press to Start" would stop every test run at the door.
IntroConfig.ShowInStudio = true

------------------------------------------------------------------------
-- The studio logo: set Image to your rbxassetid://... ("" hides it)
------------------------------------------------------------------------
IntroConfig.Logo = {
	Image = "rbxasset://textures/ui/GuiImagePlaceholder.png",
	PreloadTimeout = 3, -- the longest the logo screen waits for the image
	PopFrom = 0.85, -- scale it grows from
	PopTime = 0.6,
}

IntroConfig.Text = {
	GameTitle = "Save Animals\nfrom Zombies",
	Skip = "Skip",
	Presents = "Presents",
	PressToStart = "Press to Start",
	GettingReady = "Getting ready...",
	Ready = "Ready!",
}

IntroConfig.Sounds = {
	-- Names under SoundService.SFX. nil plays nothing.
	SkipHover = "Hover",
	Skip = "Click",
	Logo = nil,
	Start = "",
}

------------------------------------------------------------------------
-- Loading screen
------------------------------------------------------------------------
IntroConfig.Loading = {
	MinimumSeconds = 2, -- so a fast join doesn't flash the screen
	BackgroundImage = "", -- optional rbxassetid behind the title
	BarSpeed = 6, -- how quickly the bar catches up to real progress
	BarSettleTimeout = 0.6, -- the longest it waits to show 100%
	-- How Loading.RescueArtwork.RescueScene (a ViewportFrame of Green Fields)
	-- is framed, in the ViewportFrame's own coordinates. Its camera is made in
	-- code: Roblox doesn't send Camera objects from the server to clients.
	RescueCamera = {
		Eye = Vector3.new(16, 11, -139), -- where the camera stands, in studs
		Look = Vector3.new(14, 4, -117), -- the point it looks at, in studs
		FieldOfView = 48, -- vertical field of view, in degrees
	},
	BarShine = {
		Base = Color3.fromRGB(95, 205, 65),
		Bright = Color3.fromRGB(205, 255, 150),
		Rotation = 20,
		Seconds = 1.8, -- for one sweep
	},
	TitleBreathe = { Amplitude = 0.02, Speed = 1.4 },
	Tips = {
		"Clear an area to open a cage and win an animal.",
		"Place animals in your base to earn Cash.",
		"Buy better weapons to take on tougher areas.",
		"Bigger animals earn far more Cash.",
		"Invite friends: a party fights together.",
		"Tired of the cage drop cutscene? Turn it off in Settings.",
	},
	TipSeconds = 4,
	TipFadeTime = 0.25,
}

IntroConfig.Skip = {
	Delay = 0, -- seconds before the button appears (0: from the first frame)
	PopTime = 0.25,
	-- For players without a pointer. A key press counts as a click on Skip.
	Keys = { Enum.KeyCode.ButtonA, Enum.KeyCode.Space, Enum.KeyCode.Return },
}

------------------------------------------------------------------------
-- "Presents" screen
------------------------------------------------------------------------
IntroConfig.Presents = {
	-- Off: the loading screen fades straight into the game once the essential
	-- stages are done, with no logo and no Press to Start. Every second between
	-- joining and playing costs players, so this stays off until there is a real
	-- studio logo worth the wait.
	Enabled = false,
	FadeTime = 0.4, -- each fade through black (also the fade into the game)
	TextDelay = 0.45, -- after the logo starts popping in
	TextFadeTime = 0.4,
	PromptDelay = 0.5, -- after the "Presents" text, before input counts
	PromptFadeTime = 0.3,
	PromptWaitingTransparency = 0.45,
	PromptPulse = { Amplitude = 0.05, Speed = 3.2 },
}

------------------------------------------------------------------------
-- What the loading screen waits for
------------------------------------------------------------------------
--[[
	Stages run at once and each adds its Weight to the bar when done. Timeout
	(seconds) stops one stage holding everyone at the door: Game counts from the
	start of the loader, the others from when the game finished replicating.

	Essential stages must finish before Press to Start works, skip or no skip:
	they are what makes the HUD and data work.
]]
IntroConfig.Stages = {
	{ Key = "Game", Text = "Connecting...", Weight = 0.1, Timeout = 60, Essential = true },
	{ Key = "Data", Text = "Loading your save...", Weight = 0.15, Timeout = 30, Essential = true },
	{ Key = "Controllers", Text = "Starting up...", Weight = 0.15, Timeout = 45, Essential = true },
	{ Key = "UI", Text = "Preparing menus...", Weight = 0.1, Timeout = 30, Essential = true },
	-- The menus' pictures (every image in RequiredGuis), downloaded before the
	-- game opens so no panel opens with a blank X or icon. A few small files.
	{ Key = "Images", Text = "Loading menus...", Weight = 0.1, Timeout = 15, Essential = true },
	{ Key = "Map", Text = "Loading the map...", Weight = 0.2, Timeout = 30, Essential = false },
	{ Key = "Assets", Text = "Loading assets...", Weight = 0.3, Timeout = 45, Essential = false },
}

IntroConfig.RequiredGuis = { "Main", "HUD" } -- under PlayerGui

IntroConfig.Preload = {
	-- Each is a service then a path of children; everything below it is scanned.
	-- What a player sees straight away. Assets.Animals is left out on purpose: it
	-- is about 1,800 meshes, most for animals a new player won't meet for hours,
	-- and those models load on demand anyway.
	Roots = {
		{ "ReplicatedStorage", "Shared", "Assets", "Weapons" },
		{ "ReplicatedStorage", "Shared", "Assets", "Enemies" },
		{ "ReplicatedStorage", "Shared", "Assets", "Bosses" },
		{ "ReplicatedStorage", "Shared", "Assets", "Cage" },
		-- Effects drawn on the first hits and boss attacks (slashes, flashes,
		-- particles), so the first swing doesn't show them late.
		{ "ReplicatedStorage", "Shared", "Assets", "Effects" },
		{ "ReplicatedStorage", "Shared", "Assets", "BillBoards" },
		{ "ReplicatedStorage", "Shared", "Assets", "BossAttacks" },
		{ "SoundService" },
	},
	AnimationsConfig = { "ReplicatedStorage", "Shared", "Configs", "Animations", "AnimationsConfig" },
	Workers = 6, -- how many batches download at once
	BatchSize = 8,
	ScanBudget = 1 / 120, -- seconds of scanning per frame
}

-- Core UI hidden during the intro. Backpack is left out: Satchel owns it.
IntroConfig.HiddenCoreGui = {
	Enum.CoreGuiType.PlayerList,
	Enum.CoreGuiType.Chat,
	Enum.CoreGuiType.EmotesMenu,
	Enum.CoreGuiType.Health,
}

-- LocalPlayer attributes linking the loader and the client bootstrap.
IntroConfig.Attributes = {
	Finished = "IntroFinished", -- false during the intro, true after it
	BootStage = "BootStage", -- "Data", then "Controllers"
	BootProgress = "BootProgress", -- 0 to 1 through Init and Start
	BootDone = "BootDone", -- every controller has settled
}

return IntroConfig
