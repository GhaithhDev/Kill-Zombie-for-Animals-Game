--[[
	AreaPresence

	Tracks which combat area each player is in. Areas are the box parts under
	Workspace.Functional.Areas that have an AreasConfig entry; the server tests
	every living player's position against them a few times a second.

	Two answers per area:
	  standing in   the player is physically inside the box right now
	  inside        standing in it, or stepped out less than PRESENCE_GRACE
	                seconds ago (dying counts as stepping out)

	"Inside" is what keeps a fight alive, scales its enemies' health and earns
	its reward, so walking along the border doesn't flicker any of them.

	The player's CombatArea attribute holds the area they're standing in, or
	else the one they most recently stepped out of while it still counts, for
	the HUD.

	An area the player hasn't unlocked (AreaUnlockService) never counts as
	stood in, even if they get past its wall.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

--//Configs
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local EncounterConfig = require(ReplicatedStorage.Shared.Configs.EncounterConfig)

--//Packages
local Signal = require(ReplicatedStorage.Shared.Packages.Signal)

--//Services
local AreaUnlockService = require(script.Parent.AreaUnlockService)

local AREA_ATTRIBUTE = "CombatArea"

export type Area = {
	Name: string,
	CFrame: CFrame,
	Size: Vector3,
	Config: AreasConfig.Area,
}

type State = {
	Standing: string?,
	-- [areaName] = os.clock() when they stepped out, while it still counts.
	SteppedOutAt: { [string]: number },
}

local AreaPresence = {}

-- (player, areaName): the player walked into the area (from outside it, even
-- if they were still counted inside from a moment ago).
AreaPresence.Entered = Signal.new()
-- (player, areaName): the player no longer counts as inside the area.
AreaPresence.Left = Signal.new()

local areas: { [string]: Area } = {}
local states: { [Player]: State } = {}

local function isInBox(area: Area, position: Vector3): boolean
	local localPosition = area.CFrame:PointToObjectSpace(position)
	return math.abs(localPosition.X) <= area.Size.X / 2
		and math.abs(localPosition.Y) <= area.Size.Y / 2
		and math.abs(localPosition.Z) <= area.Size.Z / 2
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

local function findStanding(player: Player): string?
	local root = livingRoot(player)
	if not root then
		return nil
	end
	for name, area in areas do
		if isInBox(area, root.Position) and AreaUnlockService.IsUnlocked(player, name) then
			return name
		end
	end
	return nil
end

local function updateAttribute(player: Player, state: State)
	local shown = state.Standing
	if not shown then
		local latest = -math.huge
		for name, at in state.SteppedOutAt do
			if at > latest then
				shown, latest = name, at
			end
		end
	end
	player:SetAttribute(AREA_ATTRIBUTE, shown)
end

local function poll(player: Player, state: State)
	local clock = os.clock()
	local changed = false

	local standing = findStanding(player)
	if standing ~= state.Standing then
		if state.Standing then
			state.SteppedOutAt[state.Standing] = clock
		end
		state.Standing = standing
		changed = true
		if standing then
			state.SteppedOutAt[standing] = nil
			AreaPresence.Entered:Fire(player, standing)
		end
	end

	for name, at in state.SteppedOutAt do
		if clock - at >= EncounterConfig.PRESENCE_GRACE then
			state.SteppedOutAt[name] = nil
			changed = true
			AreaPresence.Left:Fire(player, name)
		end
	end

	if changed then
		updateAttribute(player, state)
	end
end

function AreaPresence.GetArea(name: string): Area?
	return areas[name]
end

function AreaPresence.GetAreas(): { [string]: Area }
	return areas
end

-- Standing in it, or stepped out less than PRESENCE_GRACE seconds ago.
function AreaPresence.IsInside(player: Player, areaName: string): boolean
	local state = states[player]
	return state ~= nil and (state.Standing == areaName or state.SteppedOutAt[areaName] ~= nil)
end

function AreaPresence.IsStandingIn(player: Player, areaName: string): boolean
	local state = states[player]
	return state ~= nil and state.Standing == areaName
end

-- Seconds until a player who stepped out of the area stops counting as
-- inside it. nil while they stand in it, or once they no longer count.
function AreaPresence.GetGraceLeft(player: Player, areaName: string): number?
	local state = states[player]
	local steppedOutAt = state and state.SteppedOutAt[areaName]
	if not steppedOutAt then
		return nil
	end
	return EncounterConfig.PRESENCE_GRACE - (os.clock() - steppedOutAt)
end

function AreaPresence.GetStandingArea(player: Player): string?
	local state = states[player]
	return state and state.Standing
end

local function loadAreas()
	local folder = Workspace:WaitForChild("Functional"):WaitForChild("Areas")
	for _, part in folder:GetChildren() do
		if not part:IsA("BasePart") then
			continue
		end
		local config = AreasConfig.Items[part.Name]
		if not config then
			warn(`AreaPresence: area "{part.Name}" has no AreasConfig entry and is ignored`)
			continue
		end
		if #config.Waves == 0 then
			warn(`AreaPresence: area "{part.Name}" has no waves and is ignored`)
			continue
		end
		areas[part.Name] = { Name = part.Name, CFrame = part.CFrame, Size = part.Size, Config = config }
	end
	for name in AreasConfig.Items do
		if not areas[name] and not folder:FindFirstChild(name) then
			warn(`AreaPresence: AreasConfig has "{name}" but Workspace.Functional.Areas has no part for it`)
		end
	end
end

-- Loaded in Init so every service's Start can already read the areas.
function AreaPresence.Init()
	loadAreas()
end

function AreaPresence.Start()
	local function track(player: Player)
		states[player] = { Standing = nil, SteppedOutAt = {} }
	end
	Players.PlayerAdded:Connect(track)
	for _, player in Players:GetPlayers() do
		track(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		local state = states[player]
		states[player] = nil
		if not state then
			return
		end
		if state.Standing then
			AreaPresence.Left:Fire(player, state.Standing)
		end
		for name in state.SteppedOutAt do
			AreaPresence.Left:Fire(player, name)
		end
	end)

	local sincePoll = 0
	RunService.Heartbeat:Connect(function(dt)
		sincePoll += dt
		if sincePoll < EncounterConfig.PRESENCE_INTERVAL then
			return
		end
		sincePoll = 0
		for player, state in states do
			poll(player, state)
		end
	end)
end

return AreaPresence
