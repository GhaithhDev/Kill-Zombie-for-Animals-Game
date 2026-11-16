--[[
	RecommendedWeaponController

	As a fight starts in the area the local player stands in, a banner pops in
	under the fight's HUD naming the weapon that stage is balanced for
	(AreasConfig.Items[stage].RecommendedWeapon): "Pistol recommended", and
	under it whether they're ready (the weapon in hand is at least that far up
	WeaponsConfig.Order), own it but hold something weaker, or still have to
	buy it. It holds a moment and fades. Once per fight: a wave changing or
	the fight being re-sent doesn't bring it back.

	Reads from Studio: Main.RecommendedWeapon (a hidden CanvasGroup with a
	UIScale and Title and Subtitle TextLabels, cloned from Main.ClearedBanner).
	Tunables: WeaponShopConfig.RECOMMEND.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

--//Configs
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local WeaponShopConfig = require(ReplicatedStorage.Shared.Configs.WeaponShopConfig)
local WeaponsConfig = require(ReplicatedStorage.Shared.Configs.WeaponsConfig)

--//Packages
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Controllers
local EncounterController = require(script.Parent.EncounterController)
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local UIRef = require(script.Parent.Parent.UI.UIRef)
local WeaponLadderClient = require(script.Parent.WeaponLadderClient)

local RECOMMEND = WeaponShopConfig.RECOMMEND
local AREA_ATTRIBUTE = "CombatArea"

local localPlayer = Players.LocalPlayer

local RecommendedWeaponController = {}

local function rank(weaponId: string): number
	return table.find(WeaponsConfig.Order, weaponId) or 0
end

-- The line under the name, and whether it's good news.
local function readiness(recommended: string): (string, boolean)
	if rank(WeaponLadderClient.GetEquipped()) >= rank(recommended) then
		return RECOMMEND.READY_TEXT, true
	elseif WeaponLadderClient.Owns(recommended) then
		return RECOMMEND.OWNED_TEXT, false
	end
	return RECOMMEND.BUY_TEXT, false
end

function RecommendedWeaponController.Start()
	local context = EncounterController.GetContext()
	local shownFor: { [number]: true } = {}
	local generation = 0

	UIRef.OnReady({ "Main", "RecommendedWeapon" }, function(resolved)
		local banner = resolved :: CanvasGroup
		local title = banner:WaitForChild("Title") :: TextLabel
		local subtitle = banner:WaitForChild("Subtitle") :: TextLabel
		local scale = banner:FindFirstChildOfClass("UIScale")
		banner.Visible = false

		local tweens: { Tween } = {}
		local function play(tween: Tween)
			table.insert(tweens, tween)
			tween:Play()
		end

		local function show(recommended: string)
			generation += 1
			local mine = generation
			for _, tween in tweens do
				tween:Cancel()
			end
			table.clear(tweens)

			local text, ready = readiness(recommended)
			title.Text = TextTemplate.Fill(RECOMMEND.TITLE, { weapon = WeaponsConfig.Items[recommended].Name })
			subtitle.Text = text
			subtitle.TextColor3 = if ready then RECOMMEND.READY_COLOR else RECOMMEND.WARN_COLOR
			if not ready then
				SoundController.PlayLocalSound(RECOMMEND.WARN_SOUND)
			end

			banner.GroupTransparency = 0
			banner.Visible = true
			if scale then
				scale.Scale = RECOMMEND.POP_FROM
				play(TweenService:Create(scale, TweenInfo.new(RECOMMEND.POP_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
					Scale = 1,
				}))
			end
			task.wait(RECOMMEND.POP_TIME + RECOMMEND.HOLD_TIME)
			if generation ~= mine then
				return -- a newer fight's banner took over
			end
			local fade = TweenService:Create(banner, TweenInfo.new(RECOMMEND.FADE_TIME), { GroupTransparency = 1 })
			play(fade)
			fade.Completed:Wait()
			if generation == mine then
				banner.Visible = false
			end
		end

		-- A fight just starting in the stage the player stands in, once.
		local function consider(encounter)
			if not encounter or shownFor[encounter.Id] or encounter.Phase ~= "Starting" then
				return
			end
			if encounter.Area ~= localPlayer:GetAttribute(AREA_ATTRIBUTE) then
				return
			end
			local stage = AreasConfig.Items[encounter.Area]
			if not stage then
				return
			end
			shownFor[encounter.Id] = true
			task.spawn(show, stage.RecommendedWeapon)
		end

		context.EncounterChanged:Connect(consider)
		-- The fight can reach this client before the player's CombatArea does.
		localPlayer:GetAttributeChangedSignal(AREA_ATTRIBUTE):Connect(function()
			local area = localPlayer:GetAttribute(AREA_ATTRIBUTE)
			consider(area and context:GetEncounterIn(area))
		end)
		context.EncounterEnded:Connect(function(encounter)
			shownFor[encounter.Id] = nil
		end)
	end)
end

return RecommendedWeaponController
