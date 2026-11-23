--!strict
--[[
	TextSizeSnapper

	TextScaled picks a text size to the pixel for every label, so the screen
	UI's ~1,200 auto-scaled labels drew at hundreds of different sizes, and on
	phones the font atlas they all share overflows and text flickers (see
	TextRenderConfig). Here every ScreenGui label with TextScaled gets a fixed
	TextSize instead: the biggest of TextRenderConfig.SNAP.SIZES that fits it,
	measured the way TextScaled would fit it. It's measured again whenever the
	label's text, font, wrapping or size changes.

	Sizes are measured without UIScale (a UIScale scales a fixed TextSize as
	it scales TextScaled), so a panel growing in or a button popping isn't
	re-measured every frame.

	Roblox draws a fixed TextSize bigger when the player has raised their Text
	Size setting (TextScaled text it never enlarges), so each size is measured
	as it will be drawn (TextService:GetTextSizeOffsetAsync), and everything is
	fitted again when the setting changes. A label it can't measure that way
	stays TextScaled.

	Until a label has been measured it stays TextScaled, so nothing shows
	blank or wrong while a big panel is worked through.

	Opt out: the label's KeepTextScaled attribute.
]]

--//Services
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")

--//Configs
local TextRenderConfig = require(ReplicatedStorage.Shared.Configs.TextRenderConfig)

local SNAP = TextRenderConfig.SNAP
local SIZES = SNAP.SIZES
local MANAGED = SNAP.MANAGED_ATTRIBUTE
local OPT_OUT = SNAP.OPT_OUT_ATTRIBUTE
-- No wrapping: wide enough that nothing wraps.
local NO_WRAP_WIDTH = 100000
-- Pixels of slack when comparing a measurement against the box.
local FIT_SLACK = 0.5

local TextSizeSnapper = {}

type TextObject = TextLabel | TextButton

type Entry = {
	Label: TextObject,
	-- What it was last measured for, so an unchanged label isn't measured again.
	Key: string?,
	-- Bumped on every change, so a slow measurement for older text is dropped.
	Generation: number,
	-- True while this module writes TextScaled/TextSize.
	Writing: boolean,
	Connections: { RBXScriptConnection },
}

local entries: { [TextObject]: Entry } = {}
local queue: { TextObject } = {}
local queued: { [TextObject]: boolean } = {}
-- Bounds by text, font, size and wrap width: many labels share their text.
local boundsCache: { [string]: Vector2 } = {}
-- What the player's Text Size setting adds to a fixed TextSize as it's drawn
-- (TextScaled text is never enlarged), by size and font. Emptied when they
-- change the setting.
local offsetCache: { [string]: number } = {}

local function fontKey(font: Font): string
	return `{font.Family}|{font.Weight.Value}|{font.Style.Value}`
end

local function measure(text: string, font: Font, size: number, width: number, richText: boolean): Vector2?
	local key = `{text}\0{fontKey(font)}\0{size}\0{width}\0{richText}`
	local cached = boundsCache[key]
	if cached then
		return cached
	end
	local params = Instance.new("GetTextBoundsParams")
	params.Text = text
	params.Font = font
	params.Size = size
	params.Width = width
	params.RichText = richText
	local ok, bounds = pcall(TextService.GetTextBoundsAsync, TextService, params)
	if not ok then
		return nil
	end
	boundsCache[key] = bounds
	return bounds
end

-- The size a fixed TextSize is actually drawn at: Roblox adds an offset for
-- the player's Text Size setting (0 at the default), capped by a
-- UITextSizeConstraint's MaxTextSize. nil when it can't be found out.
local function drawnSize(size: number, font: Font, maxSize: number): number?
	local key = `{size}\0{fontKey(font)}`
	local offset = offsetCache[key]
	if offset == nil then
		local ok, result = pcall(TextService.GetTextSizeOffsetAsync, TextService, size, font)
		if not ok or typeof(result) ~= "number" then
			return nil
		end
		offset = result
		offsetCache[key] = result
	end
	return math.min(math.ceil(size + offset), maxSize)
end

-- The label's box without any UIScale above it (or on it), less its padding.
local function unscaledBox(label: TextObject): (number?, number?)
	local product = 1
	local node: Instance? = label
	while node do
		local uiScale = node:FindFirstChildOfClass("UIScale")
		if uiScale then
			product *= uiScale.Scale
		end
		if node:IsA("LayerCollector") then
			break
		end
		node = node.Parent
	end
	if product < 0.05 then
		return nil -- grown in from nothing: measure once it's open
	end
	local width = label.AbsoluteSize.X / product
	local height = label.AbsoluteSize.Y / product
	local padding = label:FindFirstChildOfClass("UIPadding")
	if padding then
		width -= padding.PaddingLeft.Scale * width + padding.PaddingLeft.Offset
			+ padding.PaddingRight.Scale * width + padding.PaddingRight.Offset
		height -= padding.PaddingTop.Scale * height + padding.PaddingTop.Offset
			+ padding.PaddingBottom.Scale * height + padding.PaddingBottom.Offset
	end
	return width, height
end

local function sizeLimits(label: TextObject): (number, number)
	local constraint = label:FindFirstChildOfClass("UITextSizeConstraint")
	if constraint then
		return constraint.MinTextSize, math.min(constraint.MaxTextSize, 100)
	end
	return 1, 100
end

local function apply(entry: Entry, size: number)
	local label = entry.Label
	entry.Writing = true
	label:SetAttribute(MANAGED, true)
	label.TextSize = size
	label.TextScaled = false
	entry.Writing = false
end

-- Back to TextScaled: nothing on the list fits it.
local function unsnap(entry: Entry)
	local label = entry.Label
	if label.TextScaled then
		return
	end
	entry.Writing = true
	label.TextScaled = true
	entry.Writing = false
end

local function snap(entry: Entry)
	local label = entry.Label
	if not label.Parent then
		return
	end
	local text = label.Text
	local width, height = unscaledBox(label)
	if text == "" or not width or not height or width < 1 or height < 1 then
		return -- nothing to draw yet, or not laid out: measured on its next change
	end
	local wrapped = label.TextWrapped
	local richText = label.RichText
	local font = label.FontFace
	local minSize, maxSize = sizeLimits(label)
	local key = `{text}\0{fontKey(font)}\0{math.round(width * 2)}\0{math.round(height * 2)}\0{wrapped}\0{richText}\0{minSize}\0{maxSize}`
	if key == entry.Key then
		return
	end
	entry.Generation += 1
	local generation = entry.Generation

	local candidates = {}
	for _, size in SIZES do
		if size >= minSize and size <= maxSize then
			table.insert(candidates, size)
		end
	end
	if #candidates == 0 then
		table.insert(candidates, math.clamp(SIZES[1], minSize, maxSize))
	end

	local wrapWidth = if wrapped then math.max(1, width) else NO_WRAP_WIDTH
	-- Wrapping breaks a word that's too long for a line in two, which TextScaled
	-- never does, so each word must fit a line on its own too.
	local words = {}
	if wrapped and not richText then
		for word in string.gmatch(text, "%S+") do
			table.insert(words, word)
		end
	end

	local function fits(textSize: number): boolean?
		local size = drawnSize(textSize, font, maxSize)
		if not size then
			return nil
		end
		local bounds = measure(text, font, size, wrapWidth, richText)
		if not bounds then
			return nil
		end
		if bounds.X > width + FIT_SLACK or bounds.Y > height + FIT_SLACK then
			return false
		end
		for _, word in words do
			local wordBounds = measure(word, font, size, NO_WRAP_WIDTH, false)
			if not wordBounds then
				return nil
			end
			if wordBounds.X > width + FIT_SLACK then
				return false
			end
		end
		return true
	end

	-- The biggest candidate that fits. When none does (a small box, and the
	-- player's Text Size setting drawing even the smallest size too big) the
	-- label stays TextScaled, which that setting never enlarges.
	local low, high = 1, #candidates
	local best: number? = nil
	while low <= high do
		local middle = (low + high) // 2
		local result = fits(candidates[middle])
		if result == nil then
			return -- the font couldn't load: stay TextScaled
		end
		if result then
			best = middle
			low = middle + 1
		else
			high = middle - 1
		end
	end

	-- Measuring can yield (a font loading): drop it if the label changed since.
	if entry.Generation ~= generation or entries[label] ~= entry then
		return
	end
	entry.Key = key
	if best then
		apply(entry, candidates[best])
	else
		unsnap(entry)
	end
end

local function markDirty(label: TextObject)
	if not queued[label] then
		queued[label] = true
		table.insert(queue, label)
	end
end

local function unbind(label: TextObject)
	local entry = entries[label]
	if not entry then
		return
	end
	entries[label] = nil
	for _, connection in entry.Connections do
		connection:Disconnect()
	end
end

local function bind(label: TextObject)
	if entries[label] or label:GetAttribute(OPT_OUT) then
		return
	end
	if not (label.TextScaled or label:GetAttribute(MANAGED)) then
		return
	end
	if label.AutomaticSize ~= Enum.AutomaticSize.None then
		return -- its size follows its text: there's no box to fit
	end
	local collector = label:FindFirstAncestorWhichIsA("LayerCollector")
	if not (collector and collector:IsA("ScreenGui")) then
		return -- world GUIs are BillboardTextScaler's
	end

	local entry: Entry = { Label = label, Key = nil, Generation = 0, Writing = false, Connections = {} }
	entries[label] = entry

	local function changed()
		if not entry.Writing then
			markDirty(label)
		end
	end
	for _, property in { "Text", "FontFace", "TextWrapped", "RichText", "AbsoluteSize" } do
		table.insert(entry.Connections, label:GetPropertyChangedSignal(property):Connect(changed))
	end
	table.insert(
		entry.Connections,
		label:GetPropertyChangedSignal("TextScaled"):Connect(function()
			-- Someone turned TextScaled back on: fit it again.
			if not entry.Writing and label.TextScaled then
				entry.Key = nil
				markDirty(label)
			end
		end)
	)
	table.insert(
		entry.Connections,
		label.AncestryChanged:Connect(function()
			if not label:IsDescendantOf(game) then
				unbind(label)
			end
		end)
	)
	markDirty(label)
end

local function onDescendant(instance: Instance)
	if instance:IsA("TextLabel") or instance:IsA("TextButton") then
		bind(instance)
	end
end

local function step()
	local count = math.min(#queue, SNAP.PER_FRAME)
	if count == 0 then
		return
	end
	local batch = queue
	queue = table.move(batch, count + 1, #batch, 1, {})
	for index = 1, count do
		local label = batch[index]
		queued[label] = nil
		local entry = entries[label]
		if entry then
			task.spawn(snap, entry)
		end
	end
end

function TextSizeSnapper.Start()
	if not SNAP.ENABLED then
		return
	end
	-- The player changed their Text Size setting: every label is drawn bigger
	-- or smaller now, so fit them all again.
	GuiService:GetPropertyChangedSignal("PreferredTextSize"):Connect(function()
		table.clear(offsetCache)
		for label, entry in entries do
			entry.Key = nil
			markDirty(label)
		end
	end)

	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	playerGui.DescendantAdded:Connect(onDescendant)
	for _, descendant in playerGui:GetDescendants() do
		onDescendant(descendant)
	end
	RunService.Heartbeat:Connect(step)
end

return TextSizeSnapper
