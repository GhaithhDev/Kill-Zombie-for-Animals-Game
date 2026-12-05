--[[
	Judge

	The server's half of Hazards (EncounterService runs it):

	- Reports. A player's own client says one of an attack's hazards hit
	  them (Combat.HazardHit). It's taken if that hazard exists, the timing
	  fits (EARLY before it starts to LATE after it ends, plus the clients'
	  drawing delay), it can hit them again (its Group and Rehit) and it
	  hasn't hit its Victims cap of other players already (first come). A
	  player can only report hits on themselves, so there's nothing to gain
	  by lying; the client already showed the hit and threw the character.
	- Clear hits. So a client that never reports can't dodge everything,
	  the server checks each player itself every tick, against the shapes
	  shrunk by CLEAR_MARGIN, INTERPOLATION_DELAY back (where clients draw
	  them). A clear hit waits the player's ping plus REPORT_WAIT for their
	  report (AIRBORNE_WAIT for a jump-to-dodge hazard, and is dropped if
	  the server sees them in the air meanwhile); with none, and the player
	  still inside it where the server sees them by then, the server applies
	  it and tells the client to throw itself (Combat.Knockback).

	A hazard that follows the enemy (Spin) is placed from the enemy's path
	on the server, kept here per attack, INTERPOLATION_DELAY back.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)
local EncounterConfig = require(ReplicatedStorage.Shared.Configs.EncounterConfig)

local Hazards = require(script.Parent)
local WorldFilter = require(script.Parent.Parent.WorldFilter)

local SETTINGS = CombatConfig.HAZARDS
local DELAY = EncounterConfig.INTERPOLATION_DELAY
-- Seconds of an enemy's path kept, past the drawing delay.
local TRAIL_SPARE = 0.5
-- Studs below a player's root the airborne check looks for ground.
local GROUND_PROBE = 60
-- An R6 character's root rests this far above its HipHeight (its legs).
local R6_LEGS = 2
-- How deep the box the airborne check sweeps down is, in studs.
local PROBE_THICKNESS = 0.5
-- Seconds of slack on a Rehit, for the client and server clocks.
local REHIT_SLACK = 0.15

local Judge = {}

-- What applying a hit takes: the enemy, the attack, the player, the hazard,
-- and whether the server judged it (so the client still needs throwing).
export type Apply = (enemy: any, attack: any, player: Player, hazard: Hazards.Hazard, byServer: boolean) -> ()

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude
groundParams.RespectCanCollide = true

-- Whether the player's character is off the ground: its root more than
-- AIRBORNE_HEIGHT above where it rests on what's under it. A box the
-- root's width is swept down, so a ledge's edge still counts as ground.
function Judge.Airborne(root: BasePart): boolean
	local humanoid = root.Parent and root.Parent:FindFirstChildOfClass("Humanoid")
	local hip = if humanoid then humanoid.HipHeight else 2
	if humanoid and humanoid.RigType == Enum.HumanoidRigType.R6 then
		hip += R6_LEGS
	end
	groundParams.FilterDescendantsInstances = WorldFilter.Characters({})
	local box = Vector3.new(root.Size.X, PROBE_THICKNESS, root.Size.Z)
	local result = Workspace:Blockcast(CFrame.new(root.Position) * root.CFrame.Rotation, box, Vector3.new(0, -GROUND_PROBE, 0), groundParams)
	if not result then
		return true
	end
	return root.Position.Y - result.Position.Y > hip + root.Size.Y / 2 + SETTINGS.AIRBORNE_HEIGHT
end

-- Where the enemy was at time `t`, from the attack's trail.
local function follower(enemy, attack): (number) -> Vector3
	return function(t: number): Vector3
		local trail = attack.JudgeTrail
		if not trail or #trail == 0 or t >= trail[#trail].T then
			return enemy.Position
		end
		for i = #trail, 2, -1 do
			local a, b = trail[i - 1], trail[i]
			if a.T <= t then
				local alpha = if b.T > a.T then (t - a.T) / (b.T - a.T) else 1
				return a.Position:Lerp(b.Position, alpha)
			end
		end
		return trail[1].Position
	end
end

-- The attack's hazards, as the server places them.
function Judge.HazardsOf(enemy, attack): { [number]: Hazards.Hazard }
	return attack.Kind.Hazards(attack, follower(enemy, attack))
end

-- Server time after which nothing more can come of the attack's hazards.
function Judge.OpenUntil(enemy, attack): number
	local last = Hazards.LastTo(Judge.HazardsOf(enemy, attack))
	return math.max(attack.EndsAt, last + DELAY + math.max(SETTINGS.LATE, SETTINGS.AIRBORNE_WAIT + 1))
end

local function keyFor(player: Player, hazard: Hazards.Hazard, index: number): string
	return `{player.UserId}:{Hazards.KeyOf(hazard, index)}`
end

-- The players a hazard (by its Group) has hit, for its Victims cap: read
-- from JudgeHits, whose keys are "<UserId>:<hazard key>". Kept flat on
-- purpose, so a fight copied when a party disbands (a one-level clone of
-- the attack's tables) never shares it with the original.
local function victimsOf(attack, hazard, index: number): { [number]: true }
	local suffix = ":" .. Hazards.KeyOf(hazard, index)
	local victims = {}
	for key in attack.JudgeHits or {} do
		if string.sub(key, -#suffix) == suffix then
			local userId = tonumber(string.sub(key, 1, -#suffix - 1))
			if userId then
				victims[userId] = true
			end
		end
	end
	return victims
end

local function record(attack, player: Player, hazard, index: number, now: number)
	attack.JudgeHits = attack.JudgeHits or {}
	attack.JudgeHits[keyFor(player, hazard, index)] = now
	if attack.JudgePending then
		attack.JudgePending[keyFor(player, hazard, index)] = nil
	end
end

local function canHit(attack, player: Player, hazard, index: number, now: number): boolean
	if hazard.Only ~= nil and hazard.Only ~= player.UserId then
		return false
	end
	if hazard.Immune and (player:GetAttribute(hazard.Immune) or 0) > now then
		return false
	end
	if hazard.Victims then
		local victims = victimsOf(attack, hazard, index)
		if not victims[player.UserId] then
			local count = 0
			for _ in victims do
				count += 1
			end
			if count >= hazard.Victims then
				return false
			end
		end
	end
	local last = attack.JudgeHits and attack.JudgeHits[keyFor(player, hazard, index)]
	return Hazards.CanHit(hazard, last and last - REHIT_SLACK, now)
end

-- The players the attack's hazards have hit so far (UserIds), for a kind
-- whose Step tells the party who was caught (Lash).
function Judge.VictimsOf(attack, hazard, index: number): { [number]: true }
	return victimsOf(attack, hazard, index)
end

-- A player's own report that hazard `index` of the attack hit them. Taken
-- if it fits; `apply` deals it.
function Judge.Report(enemy, attack, player: Player, index: any, now: number, apply: Apply)
	if typeof(index) ~= "number" then
		return
	end
	local hazard = Judge.HazardsOf(enemy, attack)[index]
	if not hazard then
		return
	end
	if now < hazard.From - SETTINGS.EARLY or now > hazard.To + DELAY + SETTINGS.LATE then
		return
	end
	if not canHit(attack, player, hazard, index, now) then
		return
	end
	record(attack, player, hazard, index, now)
	apply(enemy, attack, player, hazard, false)
end

-- One server tick for an open attack: its trail, and the clear hits.
-- `targets` are { Player, Root } for every member standing in the area.
function Judge.Tick(enemy, attack, targets, now: number, apply: Apply)
	local trail = attack.JudgeTrail or {}
	attack.JudgeTrail = trail
	table.insert(trail, { T = now, Position = enemy.Position })
	while #trail > 2 and trail[2].T < now - DELAY - TRAIL_SPARE do
		table.remove(trail, 1)
	end

	local t1 = now - DELAY
	local t0 = attack.JudgedAt or t1
	attack.JudgedAt = t1
	local pending = attack.JudgePending or {}
	attack.JudgePending = pending
	local hazards = Judge.HazardsOf(enemy, attack)

	for _, target in targets do
		local player = target.Player
		-- Cast only when a jump-to-dodge hazard needs it, once per player.
		local airborneKnown, airborneNow = false, false
		local function airborne(): boolean
			if not airborneKnown then
				airborneKnown, airborneNow = true, Judge.Airborne(target.Root)
			end
			return airborneNow
		end
		for index, hazard in hazards do
			local key = keyFor(player, hazard, index)
			local waiting = pending[key]
			if waiting then
				-- A Group shares one key: only the hazard that found it checks it.
				if waiting.Index ~= index then
					continue
				end
				if hazard.Dodge == "Airborne" and airborne() then
					pending[key] = nil
					continue
				end
				if now >= waiting.Deadline then
					pending[key] = nil
					-- Re-checked where the server sees them by now, against where the
					-- hazard is now (how far a ring has spread so far): one already out
					-- of it (thrown clear by an earlier hit, say) isn't hit.
					local at = math.min(t1, hazard.To)
					local from = if hazard.Shape == "Ring" then hazard.From else at
					local stillIn = Hazards.Test(hazard, target.Root.Position, from, at, -SETTINGS.CLEAR_MARGIN, false)
					if stillIn and canHit(attack, player, hazard, index, now) then
						record(attack, player, hazard, index, now)
						apply(enemy, attack, player, hazard, true)
					end
				end
				continue
			end
			if not canHit(attack, player, hazard, index, now) then
				continue
			end
			if Hazards.Test(hazard, target.Root.Position, t0, t1, -SETTINGS.CLEAR_MARGIN, false) then
				if hazard.Dodge == "Airborne" and airborne() then
					continue
				end
				local wait = if hazard.Dodge == "Airborne" then SETTINGS.AIRBORNE_WAIT else SETTINGS.REPORT_WAIT
				-- Plus the furthest a client may draw behind (LATE_SNAPSHOTS), so
				-- one drawing late still has the whole wait to step out.
				local deadline = now + player:GetNetworkPing() + wait + EncounterConfig.LATE_SNAPSHOTS.MAX_EXTRA
				pending[key] = { Deadline = deadline, Index = index }
			end
		end
	end
end

return Judge
