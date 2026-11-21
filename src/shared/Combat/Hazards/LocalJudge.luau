--[[
	LocalJudge

	The client's half of Hazards: every frame it tests the local player's
	own character against the hazards of every attack being drawn, on the
	render clock the attacks are drawn at (EncounterContext), so a hit lands
	exactly when the player sees the danger reach them.

	On a hit it shows the hurt feedback at once (HurtController, through
	CombatConfig.HURT.PREDICTED_ATTRIBUTE), throws the character
	(LocalKnockback, the attack's Knockback, once per attack; pulled toward
	the hazard's KnockFrom when the Knockback has Pull) and tells the
	server (Combat.HazardHit), which deals the damage. The hit is kept in
	the attack's State.JudgeHits, so its kind can show it (Lash wraps the
	player it caught).

	A jump-to-dodge hazard ("Airborne") counts a player who left the ground
	up to AIR_BEFORE seconds before it reached them as clear, and waits
	AIR_AFTER seconds before calling a hit, so a jump right on time counts.
	Only hits are ever sent, and only about yourself.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

local Net = require(ReplicatedStorage.Shared.Packages.Net)

local Hazards = require(script.Parent)
local LocalKnockback = require(script.Parent.LocalKnockback)

local SETTINGS = CombatConfig.HAZARDS

local LocalJudge = {}

-- When the local character was last off the ground (os.clock()).
local airAt = -math.huge
-- The render clock at the last check, per context.
local lastClock: { [any]: number } = {}

-- The Player attributes the server sets: the party and the area a player
-- is fighting in (PartyService, AreaPresence).
local PARTY_ATTRIBUTE = "PartyId"
local AREA_ATTRIBUTE = "CombatArea"

-- How far along a capped hazard a player at `position` is: the lowest is
-- caught first (the hazard's ClaimOrder, else the distance from its middle).
local function claimOrder(hazard, position: Vector3, clock: number): number
	if hazard.ClaimOrder then
		return hazard.ClaimOrder(position)
	end
	return ((position - Hazards.CenterAt(hazard, clock)) * Vector3.new(1, 0, 1)).Magnitude
end

-- Whether `player` fights in the same fight as the local player: for an
-- area fight, the same party in the same area; for an event fight (the
-- world boss, whose fight isn't an area stage), standing in its box.
local function sameFight(enemy, player: Player, root: BasePart): boolean
	local encounter = enemy.Context and enemy.Context.Encounters[enemy.EncounterId]
	if encounter and AreasConfig.Items[encounter.Area] == nil and encounter.AreaCFrame then
		local offset = encounter.AreaCFrame:PointToObjectSpace(root.Position)
		return math.abs(offset.X) <= encounter.AreaSize.X / 2 and math.abs(offset.Z) <= encounter.AreaSize.Z / 2
	end
	local localPlayer = Players.LocalPlayer
	return player:GetAttribute(PARTY_ATTRIBUTE) == localPlayer:GetAttribute(PARTY_ATTRIBUTE)
		and player:GetAttribute(AREA_ATTRIBUTE) == localPlayer:GetAttribute(AREA_ATTRIBUTE)
end

-- Whether a hazard with a Victims cap is already taken by others: the
-- server named someone else, or as many players in the same fight
-- (sameFight) are inside it now and ahead of the local player. Each client judges
-- only itself, so without this a second player in a bandage's line would
-- be pulled on their own screen though the server catches only the first.
local function claimedByOthers(enemy, attack, hazard, root: BasePart, clock: number): boolean
	local localPlayer = Players.LocalPlayer
	local named = attack.State.CaughtUserId
	if named and named ~= localPlayer.UserId then
		return true
	end
	local mine = claimOrder(hazard, root.Position, clock)
	local ahead = 0
	for _, player in Players:GetPlayers() do
		if player == localPlayer then
			continue
		end
		local character = player.Character
		local other = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if other and other:IsA("BasePart") and humanoid and humanoid.Health > 0
			and sameFight(enemy, player, other)
			and Hazards.Test(hazard, other.Position, clock, clock, 0, false)
			and claimOrder(hazard, other.Position, clock) < mine
		then
			ahead += 1
		end
	end
	return ahead >= hazard.Victims
end

local function report(enemy, attack, index: number)
	Net:RemoteEvent(RemoteConfig.Combat.HazardHit.Name):FireServer(enemy.EncounterId, enemy.Id, attack.StartAt, index)
end

local function hit(enemy, attack, hazard, index: number, root: BasePart, clock: number)
	local state = attack.State
	state.JudgeHits[Hazards.KeyOf(hazard, index)] = clock
	report(enemy, attack, index)
	-- A push for no damage (the Fossil Warden's roar) throws without the hurt flash.
	if (hazard.Damage or 0) > 0 then
		Players.LocalPlayer:SetAttribute(CombatConfig.HURT.PREDICTED_ATTRIBUTE, os.clock())
	end
	local knockback = attack.Config.Knockback
	state.JudgeKnocked = state.JudgeKnocked or {}
	local knockKey = Hazards.KnockKeyOf(hazard)
	if knockback and Hazards.Throws(hazard) and not state.JudgeKnocked[knockKey] then
		state.JudgeKnocked[knockKey] = true
		local from = Hazards.KnockFrom(hazard, root.Position, clock)
		if knockback.Pull then
			LocalKnockback.Pull(from, knockback.Force, knockback.StopShort, knockback.Stun)
		else
			LocalKnockback.Apply(from, knockback.Force, knockback.Up, knockback.Stun)
		end
	end
end

-- Where an enemy is as this client draws it.
local function follower(enemy): (number) -> Vector3
	return function()
		return enemy.RenderPosition or (enemy.Root and enemy.Root.Position) or Vector3.zero
	end
end

-- The local player (its `root`) against one attack's hazards, between render
-- times `previous` and `clock`. `now` is os.clock(); `airborne` whether they
-- left the ground within AIR_BEFORE.
local function judgeAttack(enemy, attack, root: BasePart, previous: number, clock: number, now: number, airborne: boolean)
	local state = attack.State
	state.JudgeHits = state.JudgeHits or {}
	state.JudgePending = state.JudgePending or {}
	for index, hazard in attack.Kind.Hazards(attack, follower(enemy)) do
		local key = Hazards.KeyOf(hazard, index)
		local pending = state.JudgePending[key]
		if pending then
			-- Waiting to see if they jump it after all.
			if airAt >= pending.Start then
				state.JudgePending[key] = nil
			elseif now >= pending.Deadline then
				state.JudgePending[key] = nil
				hit(enemy, attack, hazard, index, root, clock)
			end
			continue
		end
		if not Hazards.CanHit(hazard, state.JudgeHits[key], clock) then
			continue
		end
		if hazard.Only ~= nil and hazard.Only ~= Players.LocalPlayer.UserId then
			continue
		end
		if hazard.Immune and (Players.LocalPlayer:GetAttribute(hazard.Immune) or 0) > Workspace:GetServerTimeNow() then
			continue
		end
		if Hazards.Test(hazard, root.Position, previous, clock, 0, airborne) then
			if hazard.Victims and claimedByOthers(enemy, attack, hazard, root, clock) then
				continue
			end
			if hazard.Dodge == "Airborne" then
				state.JudgePending[key] = { Start = now, Deadline = now + SETTINGS.AIR_AFTER }
			else
				hit(enemy, attack, hazard, index, root, clock)
			end
		end
	end
end

-- Tests the local player against every attack of `context`'s enemies that
-- can still hit (the one being drawn, and any running on or lingering:
-- Hazards.AttacksOf), up to render time `clock`.
function LocalJudge.Step(context, clock: number)
	local previous = lastClock[context] or clock
	lastClock[context] = clock
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or not root or humanoid.Health <= 0 then
		return
	end
	local now = os.clock()
	if humanoid.FloorMaterial == Enum.Material.Air then
		airAt = now
	end
	local airborne = now - airAt <= SETTINGS.AIR_BEFORE

	local function judgeAll(enemy)
		for _, attack in Hazards.AttacksOf(enemy) do
			if attack.Kind.Hazards then
				judgeAttack(enemy, attack, root, previous, clock, now, airborne)
			end
		end
	end
	for _, enemy in context.Enemies do
		if enemy.Alive then
			judgeAll(enemy)
		end
	end
	-- What dead enemies left going off (their DeathAttacks).
	for _, remains in context.Remains or {} do
		judgeAll(remains)
	end
end

-- Forgets a context that's gone.
function LocalJudge.Forget(context)
	lastClock[context] = nil
end

return LocalJudge
