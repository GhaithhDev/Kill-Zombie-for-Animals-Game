--[[
	IntroCutscene

	The world boss's entrance as the local participant sees it: the camera
	runs the boss's Intro.Shots (eye and look points in studs from the
	arena's BossSpawn: X to its right, Y up, Z toward the players), black bars
	slide in and the HUD steps aside, and the title (Main.BossIntroTitle)
	pops in at TitleAt. The boss's fall and slam are its Entrance attack,
	drawn by EncounterContext; this only watches. Shots run on the server's
	clock from the intro's start, so a client that arrives late joins part
	way through. Movement and the weapon are held through CombatCutscene.

	Reads Workspace.WorldBossArena.BossSpawn / PlayerSpawn and
	Main.BossIntroTitle { UIScale, Title, Subtitle } (a CanvasGroup, Studio).
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

--//Configs
local WorldBossConfig = require(ReplicatedStorage.Shared.Configs.WorldBossConfig)

--//Packages
local GuiScaleUtils = require(ReplicatedStorage.Shared.Packages.GuiScaleUtils)

--//Modules
local CombatCutscene = require(ReplicatedStorage.Shared.Combat.CombatCutscene)
local JuiceDirector = require(ReplicatedStorage.Shared.Combat.Juice.JuiceDirector)

--//Controllers
local BlackBars = require(script.Parent.Parent.Parent.UIEffects.BlackBars)
local HideHUDController = require(script.Parent.Parent.Parent.UI.HideHUDController)
local UIRef = require(script.Parent.Parent.Parent.UI.UIRef)

local JUICE = WorldBossConfig.JUICE
local KEY = "WorldBossIntro"
local FLAT = Vector3.new(1, 0, 1)

local IntroCutscene = {}

local generation = 0

local function smooth(alpha: number): number
	return alpha * alpha * (3 - 2 * alpha)
end

-- The arena's frame the shots are written in: at BossSpawn, its Z toward
-- the players.
local function arenaFrame(arena: Model): CFrame?
	local spawnPart = arena:FindFirstChild("BossSpawn") :: BasePart?
	local players = arena:FindFirstChild("PlayerSpawn") :: BasePart?
	if not spawnPart or not players then
		return nil
	end
	local toward = (players.Position - spawnPart.Position) * FLAT
	if toward.Magnitude < 0.01 then
		toward = Vector3.new(0, 0, 1)
	end
	-- CFrame.lookAt faces -Z at the target; turned round, +Z faces the players.
	return CFrame.lookAt(spawnPart.Position, spawnPart.Position - toward)
end

-- The camera for `elapsed` seconds into the intro, or nil before the first shot.
local function shotAt(frame: CFrame, shots: { WorldBossConfig.Shot }, elapsed: number, endsAt: number): CFrame?
	for index = #shots, 1, -1 do
		local shot = shots[index]
		if elapsed >= shot.At then
			local stop = if shots[index + 1] then shots[index + 1].At else endsAt
			local alpha = smooth(math.clamp((elapsed - shot.At) / math.max(stop - shot.At, 0.01), 0, 1))
			local eye = frame:PointToWorldSpace(shot.FromEye:Lerp(shot.ToEye, alpha))
			local look = frame:PointToWorldSpace(shot.FromLook:Lerp(shot.ToLook, alpha))
			return CFrame.lookAt(eye, look)
		end
	end
	return nil
end

local function showTitle(intro, generationAtStart: number)
	local title = UIRef.Await({ "Main", "BossIntroTitle" }) :: CanvasGroup
	if generation ~= generationAtStart then
		return
	end
	local label = title:FindFirstChild("Title") :: TextLabel?
	local subtitle = title:FindFirstChild("Subtitle") :: TextLabel?
	if label then
		label.Text = intro.Title
	end
	if subtitle then
		subtitle.Text = intro.Subtitle
	end
	title.GroupTransparency = 0
	title.Visible = true
	GuiScaleUtils.Pop(title, JUICE.TITLE_POP_FROM, JUICE.TITLE_POP_TIME)
	JuiceDirector.PlaySound(JUICE.TITLE_SOUND)
	task.delay(intro.TitleTime, function()
		if generation ~= generationAtStart then
			return
		end
		local fade = TweenService:Create(title, TweenInfo.new(JUICE.TITLE_FADE_TIME), { GroupTransparency = 1 })
		fade:Play()
		fade.Completed:Wait()
		if generation == generationAtStart then
			title.Visible = false
		end
	end)
end

-- Plays `boss`'s intro, which started at server time `startedAt`.
function IntroCutscene.Play(boss: WorldBossConfig.Boss, startedAt: number)
	local arena = Workspace:FindFirstChild("WorldBossArena") :: Model?
	local frame = arena and arenaFrame(arena)
	if not frame then
		return
	end
	local intro = boss.Intro
	local from = CombatCutscene.Begin(KEY)
	if not from then
		return
	end
	generation += 1
	local mine = generation
	BlackBars.Show()
	HideHUDController.SetHold(KEY, true)

	local titleShown = false
	local connection
	connection = RunService.RenderStepped:Connect(function()
		if generation ~= mine then
			connection:Disconnect()
			return
		end
		local elapsed = Workspace:GetServerTimeNow() - startedAt
		if not titleShown and elapsed >= intro.TitleAt then
			titleShown = true
			task.spawn(showTitle, intro, mine)
		end
		local shot = shotAt(frame, intro.Shots, elapsed, intro.CameraTime)
		if elapsed >= intro.CameraTime + intro.ReturnTime then
			IntroCutscene.Stop()
			return
		end
		if elapsed >= intro.CameraTime then
			-- Easing back to where the player's camera was.
			local alpha = smooth((elapsed - intro.CameraTime) / intro.ReturnTime)
			local last = shotAt(frame, intro.Shots, intro.CameraTime, intro.CameraTime) or from
			CombatCutscene.SetCamera(KEY, last:Lerp(from, alpha))
		elseif shot then
			CombatCutscene.SetCamera(KEY, shot)
		end
	end)
end

-- Ends it now (it ran out, the fight ended or the player left).
function IntroCutscene.Stop()
	if not CombatCutscene.IsRunning(KEY) then
		return
	end
	generation += 1
	CombatCutscene.End(KEY)
	BlackBars.Hide()
	HideHUDController.SetHold(KEY, false)
end

return IntroCutscene
