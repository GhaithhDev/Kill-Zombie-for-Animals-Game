--!strict
--[[
	FeedbackService

	Saves what players write at the feedback mailbox in the hub. Each message
	(Feedback.Submit) is checked (a string, FeedbackConfig.MIN_LENGTH to
	MAX_LENGTH once trimmed, the player's COOLDOWN and MAX_PER_SESSION) and
	saved as its own key in the FeedbackConfig.DATASTORE_NAME DataStore, with
	who sent it, when, and how far they've got, so it can be read later from
	Creator Hub or Open Cloud. Nobody else ever sees a message, so it isn't
	text-filtered. A toast tells the player how it went.
]]

--//Services
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local FeedbackConfig = require(ReplicatedStorage.Shared.Configs.FeedbackConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Modules
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Services
local AreaUnlockService = require(ServerScriptService.Server.Combat.AreaUnlockService)

local FeedbackService = {}

type Sender = { LastAt: number, Count: number, Busy: boolean }

local senders: { [Player]: Sender } = {}
local store: DataStore? = nil

local function getStore(): DataStore?
	if not store then
		local ok, result = pcall(DataStoreService.GetDataStore, DataStoreService, FeedbackConfig.DATASTORE_NAME)
		if ok then
			store = result
		else
			warn(`FeedbackService: no DataStore ({result})`)
		end
	end
	return store
end

local function tell(player: Player, result: { Kind: string, Text: string }, values: { [string]: any }?)
	Notify.Send(player, result.Kind, if values then TextTemplate.Fill(result.Text, values) else result.Text)
end

local function onSubmit(player: Player, text: any): boolean
	if typeof(text) ~= "string" then
		return false
	end
	local sender = senders[player]
	if not sender then
		sender = { LastAt = -math.huge, Count = 0, Busy = false }
		senders[player] = sender
	end
	if sender.Busy then
		return false
	end

	-- Measured in characters, so emoji and accents count once each.
	local trimmed = string.gsub(text, "^%s+", "")
	trimmed = string.gsub(trimmed, "%s+$", "")
	local length = utf8.len(trimmed)
	if not length or length > FeedbackConfig.MAX_LENGTH then
		return false
	end
	if length < FeedbackConfig.MIN_LENGTH then
		tell(player, FeedbackConfig.RESULT.TOO_SHORT)
		return false
	end
	if sender.Count >= FeedbackConfig.MAX_PER_SESSION then
		tell(player, FeedbackConfig.RESULT.LIMIT)
		return false
	end
	local wait = FeedbackConfig.COOLDOWN - (os.clock() - sender.LastAt)
	if wait > 0 then
		tell(player, FeedbackConfig.RESULT.COOLDOWN, { seconds = math.ceil(wait) })
		return false
	end

	local dataStore = getStore()
	if not dataStore then
		tell(player, FeedbackConfig.RESULT.FAILED)
		return false
	end
	sender.Busy = true
	local now = os.time()
	local ok, err = pcall(dataStore.SetAsync, dataStore, `{now}_{player.UserId}`, {
		UserId = player.UserId,
		Name = player.Name,
		Text = trimmed,
		Time = now,
		PlaceVersion = game.PlaceVersion,
		BestArea = AreaUnlockService.GetBestArea(player),
	})
	sender.Busy = false
	if not player:IsDescendantOf(Players) then
		return false
	end
	if not ok then
		warn(`FeedbackService: couldn't save feedback from {player.UserId}: {err}`)
		tell(player, FeedbackConfig.RESULT.FAILED)
		return false
	end
	sender.LastAt = os.clock()
	sender.Count += 1
	tell(player, FeedbackConfig.RESULT.SENT)
	return true
end

function FeedbackService.Start()
	Net:Handle(RemoteConfig.Feedback.Submit.Name, onSubmit)
	Players.PlayerRemoving:Connect(function(player)
		senders[player] = nil
	end)
end

return FeedbackService
