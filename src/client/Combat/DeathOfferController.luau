--[[
	DeathOfferController

	After dying in an area, the death popup (RespawnService on the server):
	"You Died!", the seconds left counting down in the header (beeping
	through the last few), and three buttons:
	  Revive    back where you fell (a developer product, its Robux price on it)
	  Revenge   back where you fell with every zombie in that fight dead
	  Give Up   respawn at home now
	The server says which paid buttons are on offer (Revenge only with
	something left to kill) and which are free (a saved credit). A paid
	button opens the purchase prompt; the countdown waits meanwhile. The
	server says when it's over (endsAt 0) and the popup closes; another popup
	that covered it meanwhile doesn't keep it shut.

	Reads from Studio: Main.Frames.DeathOffer (a clone of PartyInvite):
	Header.Main.SecondsLeft, ReviveFrame.Revive, RevengeFrame.Revenge,
	GiveUpFrame.GiveUp, each button's Main.TextLabel. Tunables: ReviveConfig.
]]

--//Services
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local ReviveConfig = require(ReplicatedStorage.Shared.Configs.ReviveConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Controllers
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local DeathOfferController = {}

-- [productId] = its price in Robux, once looked up.
local prices: { [number]: number } = {}

local function priceOf(productId: number): number?
	if productId <= 0 then
		return nil
	end
	if prices[productId] == nil then
		local ok, info = pcall(function()
			return MarketplaceService:GetProductInfo(productId, Enum.InfoType.Product)
		end)
		if ok and info and typeof(info.PriceInRobux) == "number" then
			prices[productId] = info.PriceInRobux
		end
	end
	return prices[productId]
end

-- The button's words: its name, and its price (or "Free") when it has one.
local function labelFor(key: string, offered: string?): string
	local name = ReviveConfig.NAMES[key]
	if offered == "Free" then
		return TextTemplate.Fill(ReviveConfig.BUTTON_TEXT, { name = name, price = ReviveConfig.FREE_TEXT })
	end
	local productId = (MonetizationConfig.DevProducts :: any)[key]
	local price = if typeof(productId) == "number" then priceOf(productId) else nil
	if not price then
		return name
	end
	return TextTemplate.Fill(ReviveConfig.BUTTON_TEXT, {
		name = name,
		price = TextTemplate.Fill(ReviveConfig.PRICE_TEXT, { price = price }),
	})
end

function DeathOfferController.Start(Controllers)
	local PopupController = Controllers.PopupController
	local frames = UIRef.Await({ "Main", "Frames" })
	local frame = frames:WaitForChild("DeathOffer") :: Frame
	local seconds = frame:WaitForChild("Header"):WaitForChild("Main"):WaitForChild("SecondsLeft") :: TextLabel
	local buttons = {
		Revive = frame:WaitForChild("ReviveFrame"):WaitForChild("Revive") :: GuiButton,
		Revenge = frame:WaitForChild("RevengeFrame"):WaitForChild("Revenge") :: GuiButton,
		GiveUp = frame:WaitForChild("GiveUpFrame"):WaitForChild("GiveUp") :: GuiButton,
	}
	-- The frames that hold the paid buttons, hidden when not on offer.
	local holders = {
		Revive = frame:WaitForChild("ReviveFrame") :: GuiObject,
		Revenge = frame:WaitForChild("RevengeFrame") :: GuiObject,
	}
	PopupController.Register(frame, nil, nil, true, nil)

	-- Bumped by every offer, so an old countdown stops.
	local generation = 0
	local open = false

	for key, button in buttons do
		button.Activated:Connect(function()
			if not open then
				return
			end
			SoundController.PlayLocalSound(ReviveConfig.BUTTON_SOUND)
			Net:RemoteEvent(RemoteConfig.Revive.Choose.Name):FireServer(key)
		end)
	end

	local function countDown(endsAt: number, mine: number)
		local lastShown = -1
		while generation == mine do
			local left = math.max(math.ceil(endsAt - Workspace:GetServerTimeNow()), 0)
			if left ~= lastShown then
				lastShown = left
				seconds.Text = TextTemplate.Fill(ReviveConfig.SECONDS_TEXT, { seconds = left })
				if left > 0 and left <= ReviveConfig.TICK_FROM then
					SoundController.PlayLocalSound(ReviveConfig.TICK_SOUND)
				end
			end
			-- Covered by another popup (an invite, a gift): the choice comes back.
			if open and not frame.Visible then
				PopupController.Open(frame)
			end
			task.wait(ReviveConfig.COUNTDOWN_INTERVAL)
		end
	end

	Net:Connect(RemoteConfig.Revive.Offer.Name, function(endsAt: number, offered: { [string]: string })
		generation += 1
		local mine = generation
		if typeof(endsAt) ~= "number" or endsAt <= 0 then
			open = false
			PopupController.Close(frame)
			return
		end
		if typeof(offered) ~= "table" then
			offered = {}
		end
		for key, holder in holders do
			holder.Visible = offered[key] ~= nil
		end
		if not open then
			SoundController.PlayLocalSound(ReviveConfig.OPEN_SOUND)
		end
		open = true
		-- Another popup may have taken its place meanwhile (an invite).
		if not frame.Visible then
			PopupController.Open(frame)
		end
		task.spawn(countDown, endsAt, mine)
		-- Prices can take a moment to look up; the names show meanwhile.
		task.spawn(function()
			for key, button in buttons do
				local main = button:FindFirstChild("Main")
				local label = main and main:FindFirstChild("TextLabel")
				if label and label:IsA("TextLabel") then
					label.Text = labelFor(key, offered[key])
				end
			end
		end)
	end)
end

return DeathOfferController
