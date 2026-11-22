--!strict
--[[
	DailyReminderService

	The daily-reward Experience Notification: "Your Huge Panda is ready! $1.2M
	is waiting in your base." Roblox delivers it to the player's notification
	feed on the app and website, only if they opted in (and are 13+), at most
	one a day per game.

	The player is offline when it's due, so it's booked, not sent: as they
	leave, the server works out when their next daily reward can be claimed
	(DailyRewardsService.Upcoming; a reward already claimable is reminded
	CLAIMABLE_REMIND_AFTER later) and how much offline Cash will be waiting by
	then (base income, up to OfflineEarningsConfig's cap), and books it in a
	MemoryStore sorted map, sorted by when it's due. Every running server looks
	for due ones every POLL_INTERVAL, claims each (an UpdateAsync, so two
	servers never send the same one) and sends it through the Open Cloud user
	notifications API with the API key from the game's Secrets. Joining again
	cancels the player's booking.

	Nothing is sent until NotificationsConfig has a template id and the
	secret exists (see its header); a failed send is warned and dropped.

	Tunables: NotificationsConfig.
]]

--//Services
local HttpService = game:GetService("HttpService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local NotificationsConfig = require(ReplicatedStorage.Shared.Configs.NotificationsConfig)
local OfflineEarningsConfig = require(ReplicatedStorage.Shared.Configs.OfflineEarningsConfig)

--//Packages
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

--//Services
local CurrencyService = require(ServerScriptService.Server.Currency.CurrencyService)
local DailyRewardsService = require(ServerScriptService.Server.DailyRewards.DailyRewardsService)
local DataManager = require(ServerScriptService.Server.Data.Manager)

local ENDPOINT = "https://apis.roblox.com/cloud/v2/users/%d/notifications"

type Booking = { SendAt: number, Reward: string, Cash: string, ClaimedBy: string? }

local DailyReminderService = {}

local queue: MemoryStoreSortedMap? = nil
local warned: { [string]: boolean } = {}

local function warnOnce(key: string, message: string)
	if not warned[key] then
		warned[key] = true
		warn(`DailyReminderService: {message}`)
	end
end

local function canSend(): boolean
	return NotificationsConfig.ENABLED and NotificationsConfig.DAILY_TEMPLATE_ID ~= "" and queue ~= nil
end

-- What the booking says for `player`, worked out from their profile now
-- (called as their data is released, so it must not yield).
local function bookingFor(player: Player): Booking?
	local readyAt, reward = DailyRewardsService.Upcoming(player)
	if not readyAt or not reward then
		return nil
	end
	local now = os.time()
	local sendAt = if readyAt <= now then now + NotificationsConfig.CLAIMABLE_REMIND_AFTER else readyAt
	local away = math.min(sendAt - now, OfflineEarningsConfig.MAX_OFFLINE_SECONDS)
	local cash = CurrencyService.GetBaseIncomePerSecond(player) * away * OfflineEarningsConfig.OFFLINE_RATE
	return { SendAt = sendAt, Reward = reward, Cash = `${NumberFormat.Format(math.floor(cash))}` }
end

local function book(userId: number, booking: Booking)
	local map = queue :: MemoryStoreSortedMap
	local ok, err = pcall(function()
		map:SetAsync(tostring(userId), booking, NotificationsConfig.MAX_AGE, booking.SendAt)
	end)
	if not ok then
		warn(`DailyReminderService: couldn't book {userId}: {err}`)
	end
end

local function cancel(userId: number)
	local map = queue
	if map then
		pcall(function()
			map:RemoveAsync(tostring(userId))
		end)
	end
end

local function send(userId: number, booking: Booking): boolean
	local okSecret, secret = pcall(HttpService.GetSecret, HttpService, NotificationsConfig.SECRET_NAME)
	if not okSecret then
		warnOnce("secret", `no game Secret "{NotificationsConfig.SECRET_NAME}", so no reminders are sent`)
		return false
	end
	local body = HttpService:JSONEncode({
		source = { universe = `universes/{game.GameId}` },
		payload = {
			message_id = NotificationsConfig.DAILY_TEMPLATE_ID,
			type = "MOMENT",
			parameters = {
				reward = { string_value = booking.Reward },
				cash = { string_value = booking.Cash },
			},
			join_experience = { launch_data = NotificationsConfig.LAUNCH_DATA },
			analytics_data = { category = NotificationsConfig.ANALYTICS_CATEGORY },
		},
	})
	local ok, response = pcall(HttpService.RequestAsync, HttpService, {
		Url = string.format(ENDPOINT, userId),
		Method = "POST",
		Headers = { ["Content-Type"] = "application/json", ["x-api-key"] = secret },
		Body = body,
	})
	if not ok then
		warnOnce("request", `the notification request failed: {response}`)
		return false
	end
	if not response.Success then
		-- 400s are normal (not opted in, under 13, throttled); only note the rest.
		if response.StatusCode >= 500 or response.StatusCode == 401 or response.StatusCode == 403 then
			warnOnce(`status{response.StatusCode}`, `Open Cloud answered {response.StatusCode}: {response.Body}`)
		end
		return false
	end
	return true
end

-- Claims a due booking for this server; the booking if it's ours to send.
local function claim(map: MemoryStoreSortedMap, key: string, now: number): Booking?
	local claimed: Booking? = nil
	local ok = pcall(function()
		map:UpdateAsync(key, function(old: Booking?, sortKey)
			if not old or old.ClaimedBy or old.SendAt > now then
				return nil
			end
			local mine = table.clone(old)
			mine.ClaimedBy = game.JobId
			claimed = mine
			return mine, sortKey
		end, NotificationsConfig.POLL_INTERVAL * 4)
	end)
	return if ok then claimed else nil
end

local function sendDue()
	local map = queue
	if not canSend() or not map then
		return
	end
	local now = os.time()
	local ok, due = pcall(function()
		return map:GetRangeAsync(Enum.SortDirection.Ascending, NotificationsConfig.BATCH_SIZE, nil, { sortKey = now + 1 })
	end)
	if not ok then
		warnOnce("range", `couldn't read the reminder queue: {due}`)
		return
	end
	for _, entry in due do
		local userId = tonumber(entry.key)
		local booking = userId and claim(map, entry.key, now)
		if userId and booking then
			-- A player in this server right now doesn't need reminding.
			if not Players:GetPlayerByUserId(userId) and now - booking.SendAt < NotificationsConfig.MAX_AGE then
				send(userId, booking)
			end
			cancel(userId)
		end
	end
end

function DailyReminderService.Start()
	if not NotificationsConfig.ENABLED then
		return
	end
	local ok, map = pcall(MemoryStoreService.GetSortedMap, MemoryStoreService, NotificationsConfig.QUEUE_NAME)
	if not ok then
		warn(`DailyReminderService: no MemoryStore, so no reminders: {map}`)
		return
	end
	queue = map
	if NotificationsConfig.DAILY_TEMPLATE_ID == "" and not RunService:IsStudio() then
		warn("DailyReminderService: NotificationsConfig.DAILY_TEMPLATE_ID is empty, so no reminders are sent")
	end

	Players.PlayerAdded:Connect(function(player)
		cancel(player.UserId)
	end)
	DataManager.OnBeforeRelease(function(player: Player)
		if not canSend() then
			return
		end
		local booking = bookingFor(player)
		if booking then
			task.spawn(book, player.UserId, booking)
		end
	end)

	task.spawn(function()
		while true do
			task.wait(NotificationsConfig.POLL_INTERVAL)
			sendDue()
		end
	end)
end

return DailyReminderService
