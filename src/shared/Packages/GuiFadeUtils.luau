--[[
	GuiFadeUtils

	Collects every Transparency-bearing property on a GuiObject and its
	descendants (BackgroundTransparency, TextTransparency, ImageTransparency,
	UIStroke.Transparency) so callers can snap them all to fully transparent
	and later tween them back to their original values - used for GUI fade-in
	animations. Properties whose original value is already 1 are skipped, so
	fading in never un-hides something that was meant to stay invisible.
]]

local TweenService = game:GetService("TweenService")

local GuiFadeUtils = {}

export type FadableProperty = { instance: Instance, property: string, original: number }

local BACKGROUND_TRANSPARENCY_CLASSES =
	{ "Frame", "ImageLabel", "ImageButton", "TextLabel", "TextButton", "TextBox", "ScrollingFrame", "CanvasGroup" }
local TEXT_TRANSPARENCY_CLASSES = { "TextLabel", "TextButton", "TextBox" }
local IMAGE_TRANSPARENCY_CLASSES = { "ImageLabel", "ImageButton" }

local function IsAnyOf(instance: Instance, classNames: { string }): boolean
	for _, className in classNames do
		if instance:IsA(className) then
			return true
		end
	end
	return false
end

local function AddFadableProperty(list: { FadableProperty }, instance: Instance, property: string)
	local original = (instance :: any)[property]
	if original ~= 1 then
		table.insert(list, { instance = instance, property = property, original = original })
	end
end

function GuiFadeUtils.CollectFadableProperties(root: Instance): { FadableProperty }
	local list = {}

	local function Visit(instance: Instance)
		if IsAnyOf(instance, BACKGROUND_TRANSPARENCY_CLASSES) then
			AddFadableProperty(list, instance, "BackgroundTransparency")
		end
		if IsAnyOf(instance, TEXT_TRANSPARENCY_CLASSES) then
			AddFadableProperty(list, instance, "TextTransparency")
		end
		if IsAnyOf(instance, IMAGE_TRANSPARENCY_CLASSES) then
			AddFadableProperty(list, instance, "ImageTransparency")
		end
		if instance:IsA("UIStroke") then
			AddFadableProperty(list, instance, "Transparency")
		end
	end

	Visit(root)
	for _, descendant in root:GetDescendants() do
		Visit(descendant)
	end

	return list
end

function GuiFadeUtils.TweenFadableProperties(
	list: { FadableProperty },
	target: (FadableProperty) -> number,
	duration: number
): { Tween }
	local tweens = {}
	for _, entry in list do
		local tween = TweenService:Create(entry.instance, TweenInfo.new(duration), { [entry.property] = target(entry) })
		tween:Play()
		table.insert(tweens, tween)
	end
	return tweens
end

function GuiFadeUtils.SnapFadableProperties(list: { FadableProperty }, value: number)
	for _, entry in list do
		(entry.instance :: any)[entry.property] = value
	end
end

return GuiFadeUtils
