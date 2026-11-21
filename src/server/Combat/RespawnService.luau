--[[
	RespawnService

	Every respawn goes through here: Roblox's own is held off
	(Players.RespawnTime is set out of reach) and each death loads the
	character itself.

	A death outside any area (the hub) respawns after the
	place's own RespawnTime, as before. A death in an area (standing in it, or
	thrown out of it a moment ago: the CombatArea attribute) opens a choice
	for ReviveConfig.OFFER_TIME seconds (Revive.Offer; DeathOfferController
	shows it):
	  Revive    a developer product: back where they fell, at full health
	  Revenge   a developer product: the same, and every enemy left in the
	            party's fight there dies (EncounterService.KillAllIn), which
	            moves the fight on to its next wave, its boss or its clear;
	            only offered while there's something to kill
	  Give Up   (or the time running out) respawns at home as a death always
	            did, which ends a solo run (AreaRunService)
	A product still at 0 in MonetizationConfig isn't offered, except in
	Studio, where it's free so the flow can be tested. With neither on offer
	a death in an area is a plain one.

	The countdown waits while a purchase prompt is open, for at most
	PROMPT_MAX_WAIT; Give Up works meanwhile. The receipt
	(MonetizationService.RegisterConsumable, save-confirmed) does the revive.
	A paid one that can't be used when it arrives (the offer ended, the
	player rejoined, or a Revenge found nothing left to kill) is saved as a
	credit (ReviveCredits / RevengeCredits in the profile; a Revenge that
	still revives leaves a Revive credit), and the next popup offers it free.

	A revived character spawns in the hub and is moved back; until the server
	sees it near where it fell it's held away from home
	(AreaRunService.HoldAway), so the run doesn't reset under it.

	A feature can claim deaths somewhere that isn't an area (the world boss's
	arena) with RegisterDeathSite: its finder returns a DeathSite for a
	player who died there. Such a death gets the same popup with Revive only
	(while the site's CanRevive says a revive is still worth having), and a
	Give Up, a timeout or a plain death (nothing to offer) respawns them and
	hands them to the site's OnGaveUp (the world boss sends them home and
	takes them out of the fight). GiveUp(player) ends an open offer from
	outside (the fight ended under them).
]]

--//Services
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

--//Configs
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local ReviveConfig = require(ReplicatedStorage.Shared.Configs.ReviveConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Services
local AreaPresence = require(script.Parent.AreaPresence)
local AreaRunService = require(script.Parent.AreaRunService)
local DataManager = require(ServerScriptService.Server.Data.Manager)
local EncounterService = require(script.Parent.EncounterService)
local MonetizationService = require(script.Parent.Parent.Monetization.MonetizationService)

-- Roblox's own respawn never comes: it's always this service's call.
local NEVER = 1e9
local AREA_ATTRIBUTE = "CombatArea"
local CHOICES = { "Revive", "Revenge" }

type Choice = "Revive" | "Revenge"

-- Somewhere a feature handles deaths itself (RegisterDeathSite).
export type DeathSite = {
	-- Whether reviving back where they fell still makes sense (the fight
	-- there is still on).
	CanRevive: () -> boolean,
	-- They gave up, timed out or had nothing to buy, and have respawned.
	OnGaveUp: (Player) -> (),
}

type Offer = {
	-- The area they fell in, or nil for a death site's death.
	Area: string?,
	Site: DeathSite?,
	-- Where they fell: the spot, facing as they were (flat).
	Spot: CFrame,
	Character: Model,
	EndsAt: number,
	-- The product whose prompt is open, and when it opened (server time).
	Prompting: number?,
	PromptedAt: number?,
}

local RespawnService = {}

-- Seconds a plain death waits, the place's own RespawnTime.
local plainDelay = 5
local offers: { [Player]: Offer } = {}
-- Each returns a DeathSite for a player who died somewhere it handles.
local siteFinders: { (Player) -> DeathSite? } = {}

local function serverNow(): number
	return Workspace:GetServerTimeNow()
end

local function productOf(choice: Choice): number
	return (MonetizationConfig.DevProducts :: any)[choice] or 0
end

local function creditKey(choice: Choice): string
	return `{choice}Credits`
end

local function creditsOf(player: Player, choice: Choice): number
	return DataManager.Get(player, creditKey(choice)) or 0
end

local function grantCredit(player: Player, choice: Choice)
	DataManager.Add(player, creditKey(choice), 1)
	local toast = ReviveConfig.CREDIT_TOAST
	Notify.Send(player, toast.Kind, TextTemplate.Fill(toast.Text, { name = ReviveConfig.NAMES[choice] }))
end

-- Whether `choice` can be had at all: bought, from a credit, or free in Studio.
local function obtainable(player: Player, choice: Choice): boolean
	return productOf(choice) > 0 or creditsOf(player, choice) > 0 or RunService:IsStudio()
end

-- What each button offers: "Paid", "Free" (a credit) or nil (not offered).
local function buttonsFor(player: Player, offer: Offer): { [string]: string }
	local buttons = {}
	for _, choice: Choice in CHOICES :: { Choice } do
		if not obtainable(player, choice) then
			continue
		end
		-- A death site offers a revive alone, while the site still wants one.
		local site = offer.Site
		if site and (choice == "Revenge" or not site.CanRevive()) then
			continue
		end
		if choice == "Revenge" and not EncounterService.HasEnemiesIn(player, offer.Area :: string) then
			continue
		end
		buttons[choice] = if creditsOf(player, choice) > 0 then "Free" else "Paid"
	end
	return buttons
end

local function sendOffer(player: Player, offer: Offer?)
	local remote = Net:RemoteEvent(RemoteConfig.Revive.Offer.Name)
	if offer then
		remote:FireClient(player, offer.EndsAt, buttonsFor(player, offer))
	else
		remote:FireClient(player, 0, {})
	end
end

-- Loads a fresh character if `player` is still on the dead one.
local function respawn(player: Player, dead: Model?)
	if player.Parent == Players and player.Character == dead then
		player:LoadCharacter()
	end
end

local function closeOffer(player: Player)
	if offers[player] then
		offers[player] = nil
		sendOffer(player, nil)
	end
end

local function giveUp(player: Player)
	local offer = offers[player]
	if not offer then
		return
	end
	closeOffer(player)
	respawn(player, offer.Character)
	if offer.Site then
		offer.Site.OnGaveUp(player)
	end
end

-- A plain death: back after the place's RespawnTime, then to its site, if any.
local function plainDeath(player: Player, character: Model, site: DeathSite?)
	task.delay(plainDelay, function()
		if player.Parent ~= Players or player.Character ~= character then
			return
		end
		respawn(player, character)
		if site then
			site.OnGaveUp(player)
		end
	end)
end

-- Keeps the revived player from counting as home until the server sees
-- them back near where they fell (their client owns the character, so the
-- move can reach the server a moment late).
local function holdUntilBack(player: Player, spot: Vector3)
	local giveUpAt = os.clock() + ReviveConfig.HOLD_TIMEOUT
	while player.Parent == Players and os.clock() < giveUpAt do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and (root.Position - spot).Magnitude <= ReviveConfig.HOLD_NEAR then
			break
		end
		task.wait(ReviveConfig.CHECK_INTERVAL)
	end
	AreaRunService.HoldAway(player, false)
end

-- Spawns `player` and puts them back where they fell. The hub can be far
-- from there and the area not streamed in; it's asked for first.
local function reviveAt(player: Player, offer: Offer)
	AreaRunService.HoldAway(player, true)
	pcall(function()
		player:RequestStreamAroundAsync(offer.Spot.Position)
	end)
	if player.Parent ~= Players then
		AreaRunService.HoldAway(player, false)
		return
	end
	player:LoadCharacter()
	local character = player.Character
	if character then
		character:PivotTo(offer.Spot + Vector3.new(0, ReviveConfig.SPAWN_LIFT, 0))
	end
	task.spawn(holdUntilBack, player, offer.Spot.Position)
end

-- Kills what's left in the fight once the revived player stands in its area
-- again, so the clear counts them in.
local function takeRevenge(player: Player, areaName: string)
	local waitUntil = os.clock() + ReviveConfig.REVENGE_WAIT
	while player.Parent == Players and not AreaPresence.IsStandingIn(player, areaName) and os.clock() < waitUntil do
		task.wait(ReviveConfig.CHECK_INTERVAL)
	end
	if player.Parent == Players then
		EncounterService.KillAllIn(player, areaName)
	end
end

-- A Revive or Revenge to carry out, bought or from a credit.
local function fulfil(player: Player, choice: Choice)
	local offer = offers[player]
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not offer or (humanoid and humanoid.Health > 0) then
		grantCredit(player, choice)
		return
	end
	-- Its fight ended while the prompt was open: nothing to go back to.
	if offer.Site and not offer.Site.CanRevive() then
		grantCredit(player, choice)
		giveUp(player)
		return
	end
	closeOffer(player)
	-- Bought while a teammate finished the fight: it still revives, and the
	-- difference is kept as a Revive for next time.
	local revenge = choice == "Revenge" and offer.Area ~= nil and EncounterService.HasEnemiesIn(player, offer.Area)
	if choice == "Revenge" and not revenge then
		grantCredit(player, "Revive")
	end
	reviveAt(player, offer)
	local toast = if revenge then ReviveConfig.REVENGE_TOAST else ReviveConfig.REVIVED_TOAST
	Notify.Send(player, toast.Kind, toast.Text)
	if revenge then
		task.spawn(takeRevenge, player, offer.Area :: string)
	end
end

-- Runs the offer's clock until it's answered or runs out.
local function watchOffer(player: Player, offer: Offer)
	while offers[player] == offer do
		local now = serverNow()
		local promptTooLong = offer.PromptedAt ~= nil and now - offer.PromptedAt >= ReviveConfig.PROMPT_MAX_WAIT
		if promptTooLong or (not offer.Prompting and now >= offer.EndsAt) then
			giveUp(player)
			return
		end
		task.wait(ReviveConfig.CHECK_INTERVAL)
	end
end

local function findSite(player: Player): DeathSite?
	for _, find in siteFinders do
		local site = find(player)
		if site then
			return site
		end
	end
	return nil
end

local function onDied(player: Player, character: Model)
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local site = findSite(player)
	-- Health is 0 now, but presence still says where they were a moment ago
	-- (standing, or thrown out within its grace).
	local attribute = player:GetAttribute(AREA_ATTRIBUTE)
	local areaName = AreaPresence.GetStandingArea(player) or (if typeof(attribute) == "string" then attribute else nil)
	if not site and (not areaName or not AreaPresence.GetArea(areaName)) then
		areaName = nil
	end
	if not root or (not site and not areaName) then
		plainDeath(player, character, site)
		return
	end
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	local position = root.Position
	local offer: Offer = {
		Area = if site then nil else areaName,
		Site = site,
		Spot = if look.Magnitude > 0.01 then CFrame.lookAt(position, position + look) else CFrame.new(position),
		Character = character,
		EndsAt = serverNow() + ReviveConfig.OFFER_TIME,
	}
	-- Nothing to offer (no products yet, or the site's fight is over): a
	-- plain death.
	if next(buttonsFor(player, offer)) == nil then
		plainDeath(player, character, site)
		return
	end
	offers[player] = offer
	sendOffer(player, offer)
	task.spawn(watchOffer, player, offer)
end

local function onCharacterAdded(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if humanoid then
		humanoid.Died:Once(function()
			onDied(player, character)
		end)
	end
end

local function onChoose(player: Player, choice: any)
	local offer = offers[player]
	if not offer then
		return
	end
	if choice == "GiveUp" then
		giveUp(player)
		return
	end
	if offer.Prompting or (choice ~= "Revive" and choice ~= "Revenge") then
		return
	end
	if not buttonsFor(player, offer)[choice] then
		return
	end
	-- One kept from before goes first, free.
	if creditsOf(player, choice) > 0 then
		DataManager.Add(player, creditKey(choice), -1)
		fulfil(player, choice)
		return
	end
	local productId = productOf(choice)
	if productId <= 0 then
		-- Studio only (buttonsFor), until the product exists: free.
		fulfil(player, choice)
		return
	end
	if MonetizationService.PromptPurchaseById(player, productId) then
		offer.Prompting = productId
		offer.PromptedAt = serverNow()
	end
end

local function onPromptFinished(userId: number, productId: number, purchased: boolean)
	local player = Players:GetPlayerByUserId(userId)
	local offer = player and offers[player]
	if not player or not offer or offer.Prompting ~= productId then
		return
	end
	offer.Prompting = nil
	offer.PromptedAt = nil
	-- Bought: the receipt does the rest; the clock waits for it.
	local extra = if purchased then ReviveConfig.RECEIPT_WAIT else ReviveConfig.RESUME_TIME
	offer.EndsAt = math.max(offer.EndsAt, serverNow() + extra)
	sendOffer(player, offer)
end

-- Lets a feature handle deaths somewhere that isn't an area: `find` returns
-- a DeathSite for a player who just died there, else nil.
function RespawnService.RegisterDeathSite(find: (Player) -> DeathSite?)
	table.insert(siteFinders, find)
end

-- Ends `player`'s open offer as if they gave up (their fight ended).
-- False if they had none.
function RespawnService.GiveUp(player: Player): boolean
	if not offers[player] then
		return false
	end
	giveUp(player)
	return true
end

function RespawnService.Init()
	plainDelay = Players.RespawnTime
	Players.RespawnTime = NEVER
end

function RespawnService.Start()
	for _, choice: Choice in CHOICES :: { Choice } do
		-- MonetizationService warns about one still at 0.
		local productId = productOf(choice)
		if productId > 0 then
			-- Save-confirmed: a receipt that can't be used becomes a saved credit.
			MonetizationService.RegisterConsumable(productId, function(player: Player)
				fulfil(player, choice)
			end, true)
		end
	end

	Net:Connect(RemoteConfig.Revive.Choose.Name, onChoose)
	MarketplaceService.PromptProductPurchaseFinished:Connect(onPromptFinished)

	local function watchPlayer(player: Player)
		player.CharacterAdded:Connect(function(character)
			onCharacterAdded(player, character)
		end)
		if player.Character then
			task.spawn(onCharacterAdded, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		offers[player] = nil
		AreaRunService.HoldAway(player, false)
	end)
end

return RespawnService
