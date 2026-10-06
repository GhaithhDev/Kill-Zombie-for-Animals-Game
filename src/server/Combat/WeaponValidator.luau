--[[
	WeaponValidator

	Decides whether an attack a client reports could really have happened.
	Every fight type (EncounterService, WorldBossService) runs its records
	through here, so a player has one seq counter and one fire budget no matter
	where they're fighting. An attack (a swing, or a gun's shot) counts when:

	  - it's newer than the last one (no replays)
	  - its weapon is the one WeaponService says is in hand, usable, and has
	    been equipped for at least EQUIP_DELAY
	  - its chain step exists on that weapon
	  - the player's fire-rate budget covers that step's cooldown (see
	    CombatConfig), which is what keeps a client from claiming the strongest
	    chain step on every swing for free

	A melee swing is checked when its hit record arrives (Accept). A gun's
	shot is announced as it fires (OpenShot, from ShotService) and checked
	then; its projectiles' hit records come later, maybe several with the same
	Seq, and Accept matches them to the open shot until it expires.

	Accept returns the attack as a Shot: its weapon, step, where the attacker
	stood (Origin), DistanceTo(position) for reach checks, and
	Claim(targetKey), which allows at most Pellets hits on one target and
	Pellets * MaxTargets in all (a swing: each target once, up to MaxTargets),
	both times the fire mode's Passes (a tethered projectile's way back).
	PinBlast(point) holds an Explosive shot to one burst: the first point its
	hits name is the only one later hits may name.
	What the attack hit is each fight type's own business.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)
local WeaponsConfig = require(ReplicatedStorage.Shared.Configs.WeaponsConfig)

--//Modules
local WeaponStats = require(ReplicatedStorage.Shared.Combat.WeaponStats)

--//Services
local WeaponService = require(ServerScriptService.Server.Combat.WeaponService)

local FireModes = {}
for _, module in ReplicatedStorage.Shared.Combat.FireModes:GetChildren() do
	FireModes[module.Name] = require(module)
end

local WeaponValidator = {}

export type Shot = {
	Player: Player,
	WeaponId: string,
	Config: any,
	Step: number,
	-- The attacker's position when it was accepted.
	Origin: Vector3,
	ExpiresAt: number,
	PerTarget: number,
	Total: number,
	Claimed: { [any]: number },
	ClaimedTotal: number,
	Claim: (self: Shot, targetKey: any) -> boolean,
	DistanceTo: (self: Shot, position: Vector3) -> number,
	-- Where its shell burst, once a hit has said (Explosive).
	BlastAt: Vector3?,
	PinBlast: (self: Shot, point: Vector3) -> boolean,
}

local FLAT = Vector3.new(1, 0, 1)
-- Studs two reports of one shot's burst may differ by and still be the same.
local BLAST_MATCH = 0.5

local lastSeq: { [Player]: number } = {}
local budgets: { [Player]: { Value: number, At: number } } = {}
-- A gun's shots whose hits may still come in: [player][seq] = Shot.
local openShots: { [Player]: { [number]: Shot } } = {}

-- Spends a swing's cooldown from the player's fire-rate budget, or refuses.
local function spendBudget(player: Player, cooldown: number): boolean
	local clock = os.clock()
	local budget = budgets[player]
	if not budget then
		budget = { Value = CombatConfig.FIRE_BUDGET_MAX, At = clock }
		budgets[player] = budget
	end

	local cost = cooldown * CombatConfig.COOLDOWN_TOLERANCE
	local cap = math.max(CombatConfig.FIRE_BUDGET_MAX, cost)
	budget.Value = math.min(cap, budget.Value + (clock - budget.At))
	budget.At = clock

	if budget.Value < cost then
		return false
	end
	budget.Value -= cost
	return true
end

-- The chain step a record claims, or nil if the weapon has no such step.
local function readStep(weaponConfig, record: any): number?
	local step = record.ChainStep
	if step == nil then
		return 1
	end
	if typeof(step) ~= "number" or step % 1 ~= 0 or step < 1 or step > WeaponStats.ChainLength(weaponConfig) then
		return nil
	end
	return step
end

local function livingRoot(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return nil
	end
	return character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function claim(self: Shot, targetKey: any): boolean
	local count = self.Claimed[targetKey] or 0
	if count >= self.PerTarget or self.ClaimedTotal >= self.Total then
		return false
	end
	self.Claimed[targetKey] = count + 1
	self.ClaimedTotal += 1
	return true
end

-- Studs on the ground plane from where the attacker attacked to `position`:
-- the nearer of where they stood when the shot was accepted and where they
-- stand now. A gun fired just after a teleport is announced before the
-- server sees the new position, so its hits are measured from that one.
local function distanceTo(self: Shot, position: Vector3): number
	local distance = ((position - self.Origin) * FLAT).Magnitude
	local root = livingRoot(self.Player)
	if root then
		distance = math.min(distance, ((position - root.Position) * FLAT).Magnitude)
	end
	return distance
end

local function pinBlast(self: Shot, point: Vector3): boolean
	if not self.BlastAt then
		self.BlastAt = point
		return true
	end
	return (point - self.BlastAt).Magnitude <= BLAST_MATCH
end

-- Checks a new attack and spends its budget. Returns its shot, or nil.
local function open(player: Player, record: any): Shot?
	if typeof(record) ~= "table" or typeof(record.Seq) ~= "number" or typeof(record.WeaponId) ~= "string" then
		return nil
	end
	if record.Seq <= (lastSeq[player] or 0) then
		return nil
	end
	lastSeq[player] = record.Seq

	local weaponId, equippedAt = WeaponService.GetEquipped(player)
	if record.WeaponId ~= weaponId or not WeaponService.CanAttack(player) then
		return nil
	end
	if os.clock() - equippedAt < CombatConfig.EQUIP_DELAY then
		return nil
	end
	local root = livingRoot(player)
	if not root then
		return nil
	end

	local weaponConfig = WeaponsConfig.Items[weaponId]
	local step = weaponConfig and readStep(weaponConfig, record)
	if not step or not spendBudget(player, WeaponStats.Get(weaponConfig, "Cooldown", step)) then
		return nil
	end

	local pellets = weaponConfig.Pellets or 1
	local fireMode = FireModes[weaponConfig.FireMode]
	local lifetime = if fireMode.FlightTime then fireMode.FlightTime(weaponConfig, step) else 0
	-- A tethered projectile can hit each target again on its way back.
	local passes = if fireMode.Passes then fireMode.Passes(weaponConfig) else 1
	return {
		Player = player,
		WeaponId = weaponId,
		Config = weaponConfig,
		Step = step,
		Origin = root.Position,
		ExpiresAt = os.clock() + lifetime + CombatConfig.SHOT_HIT_GRACE,
		PerTarget = pellets * passes,
		Total = pellets * WeaponStats.Get(weaponConfig, "MaxTargets", step) * passes,
		Claimed = {},
		ClaimedTotal = 0,
		Claim = claim,
		DistanceTo = distanceTo,
		BlastAt = nil,
		PinBlast = pinBlast,
	}
end

local function pruneShots(player: Player)
	local shots = openShots[player]
	if not shots then
		return
	end
	local clock = os.clock()
	for seq, shot in shots do
		if clock > shot.ExpiresAt then
			shots[seq] = nil
		end
	end
end

-- A gun fired (ShotService): checked and kept open for its hits. Returns the
-- shot, or nil if it doesn't count.
function WeaponValidator.OpenShot(player: Player, record: any): Shot?
	pruneShots(player)
	if typeof(record) ~= "table" or typeof(record.WeaponId) ~= "string" then
		return nil
	end
	local weaponConfig = WeaponsConfig.Items[record.WeaponId]
	if not weaponConfig or not FireModes[weaponConfig.FireMode].AnnouncesShots then
		return nil
	end
	local shot = open(player, record)
	if shot then
		openShots[player] = openShots[player] or {}
		openShots[player][record.Seq] = shot
	end
	return shot
end

-- The attack a hit record belongs to, or nil if the record doesn't count.
function WeaponValidator.Accept(player: Player, record: any): Shot?
	if typeof(record) ~= "table" or typeof(record.Seq) ~= "number" or typeof(record.WeaponId) ~= "string" then
		return nil
	end
	local weaponConfig = WeaponsConfig.Items[record.WeaponId]
	if not weaponConfig then
		return nil
	end
	if not FireModes[weaponConfig.FireMode].AnnouncesShots then
		return open(player, record)
	end

	pruneShots(player)
	local shot = openShots[player] and openShots[player][record.Seq]
	if not shot or shot.WeaponId ~= record.WeaponId or not livingRoot(player) then
		return nil
	end
	return shot
end

function WeaponValidator.Start()
	Players.PlayerRemoving:Connect(function(player)
		lastSeq[player] = nil
		budgets[player] = nil
		openShots[player] = nil
	end)
end

return WeaponValidator
