--[[
	LocalJudge

	The client's half of Hazards: every frame it tests the local player's
	own character against the hazards of every attack being drawn, on the
	render clock the attacks are drawn at (EncounterContext), so a hit lands
	exactly when the player sees the danger reach them.

	On a hit it shows the hurt feedback at once (HurtController, through
	CombatConfig.HURT.PREDICTED_ATTRIBUTE), throws the character
	(LocalKnockback, the attack's Knockback, once per attack) and tells the
	server (Combat.HazardHit), which deals the damage.

	A jump-to-dodge hazard ("Airborne") counts a player who left the ground
	up to AIR_BEFORE seconds before it reached them as clear, and waits
	AIR_AFTER seconds before calling a hit, so a jump right on time counts.
	Only hits are ever sent, and only about yourself.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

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

local function report(enemy, attack, index: number)
	Net:RemoteEvent(RemoteConfig.Combat.HazardHit.Name):FireServer(enemy.EncounterId, enemy.Id, attack.StartAt, index)
end

local function hit(enemy, attack, hazard, index: number, root: BasePart, clock: number)
	local state = attack.State
	state.JudgeHits[Hazards.KeyOf(hazard, index)] = clock
	report(enemy, attack, index)
	Players.LocalPlayer:SetAttribute(CombatConfig.HURT.PREDICTED_ATTRIBUTE, os.clock())
	local knockback = attack.Config.Knockback
	if knockback and not state.JudgeKnocked then
		state.JudgeKnocked = true
		LocalKnockback.Apply(Hazards.KnockFrom(hazard, root.Position, clock), knockback.Force, knockback.Up, knockback.Stun)
	end
end

-- Where an enemy is as this client draws it.
local function follower(enemy): (number) -> Vector3
	return function()
		return enemy.RenderPosition or (enemy.Root and enemy.Root.Position) or Vector3.zero
	end
end

-- Tests the local player against every attack of `context`'s enemies, up to
-- render time `clock`.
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

	for _, enemy in context.Enemies do
		local attack = enemy.Alive and enemy.Attack
		if not attack or not attack.Kind.Hazards then
			continue
		end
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
			if Hazards.Test(hazard, root.Position, previous, clock, 0, airborne) then
				if hazard.Dodge == "Airborne" then
					state.JudgePending[key] = { Start = now, Deadline = now + SETTINGS.AIR_AFTER }
				else
					hit(enemy, attack, hazard, index, root, clock)
				end
			end
		end
	end
end

-- Forgets a context that's gone.
function LocalJudge.Forget(context)
	lastClock[context] = nil
end

return LocalJudge
