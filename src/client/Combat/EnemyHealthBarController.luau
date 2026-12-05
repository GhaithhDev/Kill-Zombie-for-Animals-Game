--[[
	EnemyHealthBarController

	A health bar floats over every area enemy this player can see (the party's
	fights, from EncounterContext). It pops in once the enemy has risen out of
	the ground and can be hit, and pops away when it dies. It shows health as
	this client sees it, the server's health minus this player's hits still
	waiting for an answer, so it drops the moment a hit lands.

	On a hit the fill drops at once and the bar pops; a pale trail behind the
	fill holds for a beat, then slides down to it, showing what the hit took.
	The fill keeps the template's red, unless FILL_COLORS shades it by the
	health left. Bosses use
	the HUD's boss bar instead. Tunables: EncounterConfig.JUICE.HEALTH_BAR.

	Reads from ReplicatedStorage.Shared.Assets.BillBoards.EnemyHealthGui
	(a BillboardGui sized in studs): Holder { UIScale, Bar { Trail, Fill,
	HealthText } }. Each bar is a clone in PlayerGui adorned to the enemy's
	root, so the enemy's hit squash (Model:ScaleTo) never resizes it.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

--//Configs
local EncounterConfig = require(ReplicatedStorage.Shared.Configs.EncounterConfig)

--//Packages
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Controllers
local EncounterController = require(script.Parent.EncounterController)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local BAR = EncounterConfig.JUICE.HEALTH_BAR
-- Share changes smaller than this are rounding, not hits.
local EPSILON = 1e-4
-- What the controller needs inside the template, checked once at Start.
local TEMPLATE_PATHS = { { "Holder", "UIScale" }, { "Holder", "Bar", "Fill" }, { "Holder", "Bar", "Trail" }, { "Holder", "Bar", "HealthText" } }

type Bar = {
	Gui: BillboardGui,
	Scale: UIScale,
	Fill: Frame,
	Trail: Frame,
	Text: TextLabel,
	-- Shares of max health the fill and trail show; Share is -1 until the
	-- first update.
	Share: number,
	TrailShare: number,
	TrailHoldUntil: number,
	-- os.clock() of the last hit pop, so rapid fire doesn't restart it every frame.
	PoppedAt: number,
	-- What's on screen now, to skip unchanged writes.
	DrawnShare: number?,
	DrawnTrail: number?,
	ShownHealth: number?,
}

local EnemyHealthBarController = {}

local bars: { [any]: Bar } = {} -- by EncounterContext enemy
local heights: { [Model]: number } = {} -- by enemy template: studs from its root to its top

local function find(root: Instance, path: { string }): Instance?
	local node: Instance? = root
	for _, name in path do
		node = node and node:FindFirstChild(name)
	end
	return node
end

-- The model's top above its root, measured once per template (a live model
-- may be mid-squash).
local function heightAboveRoot(template: Model): number
	local cached = heights[template]
	if cached then
		return cached
	end
	local box, size = template:GetBoundingBox()
	local root = template.PrimaryPart
	local height = box.Position.Y + size.Y / 2 - (if root then root.Position.Y else box.Position.Y)
	heights[template] = height
	return height
end

local function colorAt(share: number, stops: { { Share: number, Color: Color3 } }): Color3
	if share <= stops[1].Share then
		return stops[1].Color
	end
	for i = 2, #stops do
		local a, b = stops[i - 1], stops[i]
		if share <= b.Share then
			return a.Color:Lerp(b.Color, (share - a.Share) / (b.Share - a.Share))
		end
	end
	return stops[#stops].Color
end

local function scaleTo(bar: Bar, scale: number, time: number, direction: Enum.EasingDirection): Tween
	local tween = TweenService:Create(bar.Scale, TweenInfo.new(time, Enum.EasingStyle.Back, direction), { Scale = scale })
	tween:Play()
	return tween
end

local function healthShare(enemy): number
	if enemy.MaxHealth <= 0 then
		return 0
	end
	return math.clamp(enemy:GetHealth() / enemy.MaxHealth, 0, 1)
end

-- Alive, drawn, risen out of the ground, and not a boss (which has the HUD bar).
local function wantsBar(enemy): boolean
	return enemy.Alive
		and enemy.Root ~= nil
		and (BAR.SHOW_ON_BOSSES or not enemy.IsBoss)
		and Workspace:GetServerTimeNow() >= enemy.HittableAt
end

local function create(enemy, template: BillboardGui, playerGui: Instance): Bar
	local gui = template:Clone()
	gui.Name = `EnemyHealth{enemy.Id}`
	-- The template is unscaled; the built model is EnemiesConfig Scale times it.
	local height = heightAboveRoot(enemy.Template) * (enemy.Config.Scale or 1)
	gui.StudsOffsetWorldSpace = Vector3.new(0, height + BAR.HEIGHT_GAP, 0)
	gui.Adornee = enemy.Root
	-- Start checked these paths exist on the template.
	local bar: Bar = {
		Gui = gui,
		Scale = find(gui, TEMPLATE_PATHS[1]) :: UIScale,
		Fill = find(gui, TEMPLATE_PATHS[2]) :: Frame,
		Trail = find(gui, TEMPLATE_PATHS[3]) :: Frame,
		Text = find(gui, TEMPLATE_PATHS[4]) :: TextLabel,
		Share = -1,
		TrailShare = 0,
		TrailHoldUntil = 0,
		PoppedAt = 0,
		DrawnShare = nil,
		DrawnTrail = nil,
		ShownHealth = nil,
	}
	bar.Scale.Scale = 0
	gui.Parent = playerGui
	scaleTo(bar, 1, BAR.APPEAR_TIME, Enum.EasingDirection.Out)
	return bar
end

local function update(bar: Bar, enemy, dt: number)
	local share = healthShare(enemy)
	local now = os.clock()
	if bar.Share < 0 then
		bar.Share, bar.TrailShare = share, share
	elseif share < bar.Share - EPSILON then
		-- The pop grows with what the hit took, so a chip barely moves it.
		local strength = math.clamp((bar.Share - share) / BAR.POP_FULL_SHARE, BAR.POP_MIN, 1)
		bar.Share = share
		bar.TrailHoldUntil = now + BAR.TRAIL_DELAY
		if now - bar.PoppedAt >= BAR.POP_MIN_GAP then
			bar.PoppedAt = now
			bar.Scale.Scale = 1 + (BAR.POP_SCALE - 1) * strength
			scaleTo(bar, 1, BAR.POP_TIME, Enum.EasingDirection.Out)
		end
	elseif share > bar.Share + EPSILON then
		-- Healed, or a predicted hit undone: no trail for that.
		bar.Share = share
	end

	if bar.TrailShare > bar.Share and now >= bar.TrailHoldUntil then
		bar.TrailShare -= BAR.TRAIL_SPEED * dt
	end
	bar.TrailShare = math.max(bar.TrailShare, bar.Share)

	-- Only touched when they change, so a still bar costs nothing to lay out.
	if bar.Share ~= bar.DrawnShare then
		bar.DrawnShare = bar.Share
		bar.Fill.Size = UDim2.fromScale(bar.Share, 1)
		if BAR.FILL_COLORS then
			bar.Fill.BackgroundColor3 = colorAt(bar.Share, BAR.FILL_COLORS)
		end
	end
	if bar.TrailShare ~= bar.DrawnTrail then
		bar.DrawnTrail = bar.TrailShare
		bar.Trail.Size = UDim2.fromScale(bar.TrailShare, 1)
	end

	local health = math.max(0, math.ceil(enemy:GetHealth()))
	if health ~= bar.ShownHealth then
		bar.ShownHealth = health
		bar.Text.Text = TextTemplate.Fill(BAR.TEXT, {
			health = NumberFormat.Format(health),
			max = NumberFormat.Format(math.ceil(enemy.MaxHealth)),
		})
	end
end

-- A dying enemy's bar drains to empty and pops away; one that just vanished
-- (its fight ended) goes at once.
local function remove(enemy, bar: Bar, dt: number)
	bars[enemy] = nil
	if enemy.Alive or not enemy.Root then
		bar.Gui:Destroy()
		return
	end
	update(bar, enemy, dt)
	scaleTo(bar, 0, BAR.DISAPPEAR_TIME, Enum.EasingDirection.In).Completed:Once(function()
		bar.Gui:Destroy()
	end)
end

function EnemyHealthBarController.Start()
	local template = ReplicatedStorage.Shared.Assets:WaitForChild("BillBoards"):WaitForChild(BAR.TEMPLATE) :: BillboardGui
	-- A renamed piece would otherwise fail on every frame, for every enemy.
	for _, path in TEMPLATE_PATHS do
		if not find(template, path) then
			warn(`EnemyHealthBarController: {BAR.TEMPLATE} has no {table.concat(path, ".")}, so enemies get no health bars`)
			return
		end
	end
	local playerGui = UIRef.PlayerGui()
	local context = EncounterController.GetContext()

	RunService.RenderStepped:Connect(function(dt)
		for enemy, bar in bars do
			if context.Enemies[enemy.Id] ~= enemy or not wantsBar(enemy) then
				remove(enemy, bar, dt)
			end
		end
		for _, enemy in context.Enemies do
			if not wantsBar(enemy) then
				continue
			end
			local bar = bars[enemy]
			if not bar then
				bar = create(enemy, template, playerGui)
				bars[enemy] = bar
			elseif bar.Gui.Adornee ~= enemy.Root then
				-- Rebuilt (a predicted kill the server undid).
				bar.Gui.Adornee = enemy.Root
			end
			update(bar, enemy, dt)
		end
	end)
end

return EnemyHealthBarController
