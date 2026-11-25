--[[
	LoadTracker

	Runs the loading stages in IntroConfig.Stages and answers how far along they
	are. Stages run at once. Tick() must be called every frame while anything
	still reads the tracker, so timeouts and polled stages move on.

	A stage that hits its Timeout counts as done: slow content shouldn't keep a
	player out of the game forever. Its work carries on in the background.
]]

local ContentProvider = game:GetService("ContentProvider")

local LoadTracker = {}
LoadTracker.__index = LoadTracker

-- One representative instance per distinct content id, so each download
-- happens once and the count behind the bar is the real number of assets.
local CONTENT_PROPERTIES = {
	ImageLabel = { "Image" },
	ImageButton = { "Image" },
	Sound = { "SoundId" },
	MeshPart = { "MeshId", "TextureID" },
	SpecialMesh = { "MeshId", "TextureId" },
	Decal = { "Texture" },
	Texture = { "Texture" },
	ParticleEmitter = { "Texture" },
	Beam = { "Texture" },
	Trail = { "Texture" },
	Animation = { "AnimationId" },
}

local function resolve(path: { string }): Instance?
	local ok, node = pcall(game.GetService, game, path[1])
	if not ok then
		return nil
	end
	for index = 2, #path do
		node = node and node:FindFirstChild(path[index])
	end
	return node
end

function LoadTracker.new(config, player: Player, playerGui: PlayerGui)
	local self = setmetatable({
		Config = config,
		Player = player,
		PlayerGui = playerGui,
		Stages = {},
		ByKey = {},
		StartedAt = os.clock(),
		GameLoadedAt = nil,
		-- Content ids the Images stage already fetched, skipped by Assets.
		Fetched = {},
	}, LoadTracker)

	for _, definition in config.Stages do
		local stage = table.clone(definition)
		stage.Fraction = 0
		stage.Done = false
		table.insert(self.Stages, stage)
		self.ByKey[stage.Key] = stage
	end

	task.spawn(function()
		if not game:IsLoaded() then
			game.Loaded:Wait()
		end
		self.GameLoadedAt = os.clock()
		self:_finish(self.ByKey.Game)
		task.spawn(self._loadMap, self)
		task.spawn(self._loadImages, self)
		task.spawn(self._loadAssets, self)
	end)

	return self
end

function LoadTracker:_finish(stage)
	stage.Fraction = 1
	stage.Done = true
end

function LoadTracker:_loadMap()
	local stage = self.ByKey.Map
	local player = self.Player
	local character = player.Character or player.CharacterAdded:Wait()
	local root = character:WaitForChild("HumanoidRootPart", stage.Timeout)
	stage.Fraction = 0.3
	if root then
		-- Streaming: the ground under the spawn point, before the player sees it.
		local ok, err = pcall(function()
			player:RequestStreamAroundAsync(root.Position, stage.Timeout)
		end)
		if not ok then
			warn(`[Intro] streaming around the spawn failed: {err}`)
		end
	end
	self:_finish(stage)
end

-- Fetches the given instances' content, Workers batches at a time, moving the
-- stage's bar as they land. Finishes the stage when all are in.
function LoadTracker:_fetch(stage, assets: { Instance })
	local config = self.Config.Preload
	local total = #assets
	if total == 0 then
		self:_finish(stage)
		return
	end
	local nextIndex = 1
	local loaded = 0
	for _ = 1, config.Workers do
		task.spawn(function()
			while nextIndex <= total do
				local batch = {}
				for index = nextIndex, math.min(nextIndex + config.BatchSize - 1, total) do
					table.insert(batch, assets[index])
				end
				nextIndex += #batch

				-- One bad asset fails only itself, and only with a warning.
				pcall(ContentProvider.PreloadAsync, ContentProvider, batch)

				loaded += #batch
				if not stage.Done then
					stage.Fraction = loaded / total
				end
				if loaded >= total then
					self:_finish(stage)
				end
			end
		end)
	end
end

-- The menus' pictures first: every image in RequiredGuis, once they're in
-- PlayerGui. Essential, so the game doesn't open on blank buttons.
function LoadTracker:_loadImages()
	local stage = self.ByKey.Images
	if not stage then
		return
	end
	while not self.ByKey.UI.Done do
		task.wait(0.1)
	end
	local images = {}
	for _, name in self.Config.RequiredGuis do
		local gui = self.PlayerGui:FindFirstChild(name)
		if gui then
			for _, instance in gui:GetDescendants() do
				if instance:IsA("ImageLabel") or instance:IsA("ImageButton") then
					local image = instance.Image
					if image ~= "" and not string.find(image, "^rbxthumb") and not self.Fetched[image] then
						self.Fetched[image] = true
						table.insert(images, instance)
					end
				end
			end
		end
	end
	self:_fetch(stage, images)
end

function LoadTracker:_collectAssets(): { Instance | string }
	local config = self.Config.Preload
	local seen = {}
	local assets = {}

	local roots = {}
	for _, path in config.Roots do
		local root = resolve(path)
		if root then
			table.insert(roots, root)
		end
	end
	for _, name in self.Config.RequiredGuis do
		local gui = self.PlayerGui:FindFirstChild(name)
		if gui then
			table.insert(roots, gui)
		end
	end

	local sliceStart = os.clock()
	for _, root in roots do
		for _, instance in root:GetDescendants() do
			local properties = CONTENT_PROPERTIES[instance.ClassName]
			if properties then
				for _, property in properties do
					local content = instance[property]
					if typeof(content) == "string" and content ~= "" and not seen[content] and not self.Fetched[content] then
						seen[content] = true
						table.insert(assets, instance)
					end
				end
			end
			if os.clock() - sliceStart >= config.ScanBudget then
				task.wait()
				sliceStart = os.clock()
			end
		end
	end

	-- Animations named only by id in AnimationsConfig (not the "kfs:" ones,
	-- built in Studio and not published yet, which have no id to load).
	local module = resolve(config.AnimationsConfig)
	if module then
		local ok, animations = pcall(require, module)
		if ok and typeof(animations) == "table" then
			for _, id in animations do
				if typeof(id) == "string" and string.sub(id, 1, 4) ~= "kfs:" and not seen[id] then
					seen[id] = true
					local animation = Instance.new("Animation")
					animation.AnimationId = id
					table.insert(assets, animation)
				end
			end
		end
	end

	return assets
end

function LoadTracker:_loadAssets()
	local stage = self.ByKey.Assets
	-- After the menus' pictures, so those come first on a slow connection.
	while not self.ByKey.UI.Done or (self.ByKey.Images and not self.ByKey.Images.Done) do
		task.wait(0.1)
	end
	self:_fetch(stage, self:_collectAssets())
end

function LoadTracker:_poll()
	local player = self.Player
	local attributes = self.Config.Attributes
	local bootDone = player:GetAttribute(attributes.BootDone) == true

	local data = self.ByKey.Data
	if not data.Done and (bootDone or player:GetAttribute(attributes.BootStage) == "Controllers") then
		self:_finish(data)
	end

	local controllers = self.ByKey.Controllers
	if not controllers.Done then
		if bootDone then
			self:_finish(controllers)
		else
			controllers.Fraction = player:GetAttribute(attributes.BootProgress) or 0
		end
	end

	local ui = self.ByKey.UI
	if not ui.Done then
		local required = self.Config.RequiredGuis
		local present = 0
		for _, name in required do
			if self.PlayerGui:FindFirstChild(name) then
				present += 1
			end
		end
		ui.Fraction = present / #required
		if present == #required then
			self:_finish(ui)
		end
	end
end

function LoadTracker:Tick()
	self:_poll()

	local now = os.clock()
	for _, stage in self.Stages do
		if not stage.Done then
			local since = if stage.Key == "Game" then self.StartedAt else self.GameLoadedAt
			if since and now - since >= stage.Timeout then
				warn(`[Intro] "{stage.Key}" timed out after {stage.Timeout}s; carrying on without it.`)
				self:_finish(stage)
				if stage.Key == "Game" then
					self.GameLoadedAt = now
				end
			end
		end
	end
end

function LoadTracker:Overall(): number
	local sum, totalWeight = 0, 0
	for _, stage in self.Stages do
		sum += stage.Weight * stage.Fraction
		totalWeight += stage.Weight
	end
	return if totalWeight > 0 then sum / totalWeight else 1
end

function LoadTracker:Status(): string
	for _, stage in self.Stages do
		if not stage.Done then
			return stage.Text
		end
	end
	return self.Config.Text.Ready
end

function LoadTracker:EssentialsReady(): boolean
	for _, stage in self.Stages do
		if stage.Essential and not stage.Done then
			return false
		end
	end
	return true
end

function LoadTracker:AllDone(): boolean
	for _, stage in self.Stages do
		if not stage.Done then
			return false
		end
	end
	return true
end

return LoadTracker
