--[[
	LockpickService

	Locks that players open by lockpicking (the minigame in
	Shared.Combat.Lockpick, played in LockpickController). A feature
	registers a lock on a ProximityPrompt (Register: a rescue cage, a trapped
	player's cage); triggering the prompt starts a session for that player,
	if nobody else is picking it. The prompt hides while someone picks.

	The server decides every press: the picker's client says when it stopped
	the arrow (server time), this lays out the same round from the session's
	seed and judges that moment, clamped to what could really have happened
	(no earlier than the round's start or the player's own round trip ago,
	no later than now), and the next round runs from when it heard the
	press, so dating presses back gains nothing. Progress stays on the lock, so a picker who gives up leaves it part
	way for the next one. At 100% the lock's OnUnlocked runs and the lock is
	gone.

	A session ends when the picker cancels, strays MAX_DISTANCE from the
	lock, dies, leaves, or goes IDLE_TIMEOUT without a press, or when the
	lock is removed. Settings: LockpickConfig.
]]

--//Services
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

--//Configs
local LockpickConfig = require(ReplicatedStorage.Shared.Configs.LockpickConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Modules
local Lockpick = require(ReplicatedStorage.Shared.Combat.Lockpick)

local SERVER = LockpickConfig.SERVER
local REMOTES = RemoteConfig.Lockpick

export type LockOptions = {
	-- A LockpickConfig.Kinds key.
	Kind: string,
	-- What the picker must stay near.
	Anchor: BasePart,
	-- Who may pick it (default anyone alive).
	CanPick: ((Player) -> boolean)?,
	-- The lock opened; `player` finished it.
	OnUnlocked: (Player) -> (),
}

export type Lock = {
	Prompt: ProximityPrompt,
	Options: LockOptions,
	Settings: any,
	Progress: number,
	Picker: Player?,
	Gone: boolean,
	Connection: RBXScriptConnection,
}

type Session = {
	Id: string,
	Player: Player,
	Lock: Lock,
	Seed: number,
	Round: Lockpick.Round,
	LastPressAt: number,
	LastActivity: number,
}

local LockpickService = {}

local sessions: { [Player]: Session } = {}

local function serverNow(): number
	return Workspace:GetServerTimeNow()
end

local function livingRoot(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function endSession(player: Player, reason: string)
	local session = sessions[player]
	if not session then
		return
	end
	sessions[player] = nil
	local lock = session.Lock
	if lock.Picker == player then
		lock.Picker = nil
		if not lock.Gone and lock.Prompt.Parent then
			lock.Prompt.Enabled = true
		end
	end
	if player.Parent then
		Net:RemoteEvent(REMOTES.Ended.Name):FireClient(player, session.Id, reason)
	end
end

local function nearLock(player: Player, lock: Lock): boolean
	local root = livingRoot(player)
	return root ~= nil
		and lock.Options.Anchor.Parent ~= nil
		and (root.Position - lock.Options.Anchor.Position).Magnitude <= SERVER.MAX_DISTANCE
end

local function startSession(player: Player, lock: Lock)
	if lock.Gone or lock.Picker or sessions[player] or not nearLock(player, lock) then
		return
	end
	if lock.Options.CanPick and not lock.Options.CanPick(player) then
		return
	end
	local seed = math.random(1, 2 ^ 30)
	local startedAt = serverNow() + SERVER.START_LEAD
	local session: Session = {
		Id = HttpService:GenerateGUID(false),
		Player = player,
		Lock = lock,
		Seed = seed,
		Round = Lockpick.First(lock.Settings, seed, startedAt, lock.Progress),
		LastPressAt = 0,
		LastActivity = os.clock(),
	}
	sessions[player] = session
	lock.Picker = player
	lock.Prompt.Enabled = false
	Net:RemoteEvent(REMOTES.Started.Name):FireClient(player, session.Id, lock.Options.Kind, seed, startedAt, lock.Progress)
end

local function onPress(player: Player, sessionId: any, pressedAt: any)
	local session = sessions[player]
	if not session or session.Id ~= sessionId or typeof(pressedAt) ~= "number" or pressedAt ~= pressedAt then
		return
	end
	local clock = os.clock()
	if clock - session.LastPressAt < SERVER.MIN_PRESS_GAP then
		return
	end
	local now = serverNow()
	local round = session.Round
	-- During the pause after a press there's no arrow to stop.
	if now < round.Start then
		return
	end
	session.LastPressAt = clock
	session.LastActivity = clock
	-- How far back a press may be dated: this player's own round trip, so a
	-- client can't pick the perfect moment out of a long window.
	local window = math.min(SERVER.MAX_LATENCY, player:GetNetworkPing() * 2 + SERVER.PING_SLACK)
	local at = math.clamp(pressedAt, math.max(round.Start, now - window), now)

	local lock = session.Lock
	local outcome = Lockpick.Judge(lock.Settings, round, at)
	lock.Progress = Lockpick.Apply(lock.Settings, lock.Progress, outcome)
	session.Round = Lockpick.Next(lock.Settings, session.Seed, round, at, lock.Progress, now)
	local nextRound = session.Round
	Net:RemoteEvent(REMOTES.Judged.Name)
		:FireClient(player, session.Id, outcome, lock.Progress, at, nextRound.Index, nextRound.Start, nextRound.StartAngle)

	if lock.Progress >= 1 then
		lock.Gone = true
		lock.Connection:Disconnect()
		endSession(player, "Unlocked")
		task.spawn(lock.Options.OnUnlocked, player)
	end
end

local function onCancel(player: Player, sessionId: any)
	local session = sessions[player]
	if session and session.Id == sessionId then
		endSession(player, "Cancelled")
	end
end

local function checkSessions()
	local clock = os.clock()
	for player, session in sessions do
		local lock = session.Lock
		if lock.Gone or not lock.Prompt.Parent then
			endSession(player, "Gone")
		elseif not nearLock(player, lock) or clock - session.LastActivity > SERVER.IDLE_TIMEOUT then
			endSession(player, "Cancelled")
		end
	end
end

-- A lock on `prompt`: triggering it starts the minigame. Destroy the lock
-- (LockpickService.Remove) when what it's on goes away.
function LockpickService.Register(prompt: ProximityPrompt, options: LockOptions): Lock
	assert(LockpickConfig.Kinds[options.Kind], `LockpickService: no LockpickConfig.Kinds.{options.Kind}`)
	local lock: Lock
	lock = {
		Prompt = prompt,
		Options = options,
		Settings = LockpickConfig.Get(options.Kind),
		Progress = 0,
		Picker = nil,
		Gone = false,
		Connection = prompt.Triggered:Connect(function(player)
			startSession(player, lock)
		end),
	}
	prompt.Enabled = true
	return lock
end

-- The lock is gone (its cage was removed); whoever was picking it stops.
function LockpickService.Remove(lock: Lock)
	if lock.Gone then
		return
	end
	lock.Gone = true
	lock.Connection:Disconnect()
	local picker = lock.Picker
	if picker then
		endSession(picker, "Gone")
	end
end

function LockpickService.Start()
	Net:Connect(REMOTES.Press.Name, onPress)
	Net:Connect(REMOTES.Cancel.Name, onCancel)
	Players.PlayerRemoving:Connect(function(player)
		endSession(player, "Cancelled")
	end)
	local since = 0
	RunService.Heartbeat:Connect(function(dt)
		since += dt
		if since >= SERVER.CHECK_INTERVAL then
			since = 0
			checkSessions()
		end
	end)
end

return LockpickService
