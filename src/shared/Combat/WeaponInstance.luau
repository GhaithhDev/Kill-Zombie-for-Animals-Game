--[[
	WeaponInstance

	One equipped weapon on one character: its config, its model, the events its
	attack cycle publishes, and the juice listening to them. Destroying it (on
	unequip, swap or death) cleans up every juice effect and connection with it.

	Events, in the order one attack fires them (attack and intent both carry
	ChainStep, which is 1 on weapons that don't chain):
	  Swing(attack)          the swing starts (a gun: the shot)
	  Fired(intent)          the hit moment, before it is resolved (a gun:
	                         the projectiles leave the muzzle)
	  HitPredicted(hit)      per target, as soon as the client knows
	  HitConfirmed(hit)      per target, once the hit is trusted
	  Kill(hit)              per target killed
	  Landed(hits, intent)   once, when the attack first hits anything
	  SwingEnd(attack)       the follow-through is over
	A gun's hits come in as its projectiles land, so they can arrive after
	SwingEnd. Outside the attack order:
	  Spin(spinning)         a gun with SpinUpTime starts or stops spinning
	                         (local weapon only)
	  Tether(key, paidOut, docked)
	                         every frame a tethered gun's projectile (its
	                         ReturnSpeed) is out: `key` tells its projectiles
	                         apart, paidOut is studs from its tip back to the
	                         gun, docked is true once it's back (or dropped)

	Other players' weapons (IsLocal = false) only get Swing, Fired and
	SwingEnd; a melee swing's Fired is timed from its animation starting.

	Juice listens to events and can't change the outcome. Behaviors change the
	outcome through hooks instead, and must also run on the server:
	  CanFire(weapon) -> boolean?          return false to block a swing
	  ModifyIntent(weapon, intent)         edit the intent before it resolves
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)
local WeaponsConfig = require(ReplicatedStorage.Shared.Configs.WeaponsConfig)

--//Packages
local Signal = require(ReplicatedStorage.Shared.Packages.Signal)
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

--//Modules
local JuiceDirector = require(script.Parent.Juice.JuiceDirector)
local WeaponStats = require(script.Parent.WeaponStats)

local JuiceComponents = script.Parent.Juice.Components

local EVENT_NAMES = { "Swing", "Fired", "HitPredicted", "HitConfirmed", "Kill", "Landed", "SwingEnd", "Spin", "Tether" }

-- Juice every weapon gets, driven by weapon fields rather than its Juice list.
local BUILT_IN_JUICE = {
	{ Component = "WeaponSounds" },
}
-- Built-in juice attached after the weapon's own, so it plays over it:
-- CritJuice's flash must land after HitFlash's (the last flash wins).
local BUILT_IN_JUICE_LAST = {
	{ Component = "CritJuice" },
}

local WeaponInstance = {}
WeaponInstance.__index = WeaponInstance

local function attachJuice(self)
	local ctx = {
		Weapon = self,
		Events = self.Events,
		Model = self.Model,
		Character = self.Character,
		IsLocal = self.IsLocal,
		Trove = self.Trove,
		Director = JuiceDirector,
	}

	local function attach(entry)
		local module = JuiceComponents:FindFirstChild(entry.Component)
		if not module then
			warn(`WeaponInstance: no juice component named {entry.Component} ({self.Id})`)
			return
		end
		-- One broken component shouldn't take the weapon's other juice with it.
		local ok, err = pcall(function()
			require(module)(ctx, entry)
		end)
		if not ok then
			warn(`WeaponInstance: {entry.Component} failed to attach on {self.Id}: {err}`)
		end
	end

	for _, entry in BUILT_IN_JUICE do
		attach(entry)
	end
	for _, entry in self.Config.Juice do
		attach(entry)
	end
	for _, entry in BUILT_IN_JUICE_LAST do
		attach(entry)
	end
end

function WeaponInstance.new(weaponId: string, model: Model, character: Model, isLocal: boolean)
	local config = WeaponsConfig.Items[weaponId]
	assert(config, `WeaponInstance: unknown weapon {weaponId}`)

	local self = setmetatable({
		Id = weaponId,
		Config = config,
		Model = model,
		Character = character,
		IsLocal = isLocal,
		Trove = Trove.new(),
		Events = {},
		Hooks = {
			CanFire = {},
			ModifyIntent = {},
		},
		-- The step of the last swing and when its cooldown ended; nil until the
		-- first swing.
		ChainStep = nil,
		ChainReadyAt = 0,
		-- WeaponStats.PickVariant's no-repeat memory for this weapon's
		-- animations and sounds.
		PickMemory = {},
	}, WeaponInstance)

	for _, name in EVENT_NAMES do
		self.Events[name] = self.Trove:Add(Signal.new())
	end

	attachJuice(self)
	return self
end

-- The chain step a swing starting at `now` would be: the step after the last
-- one, or back to 1 once the chain has been idle past its reset time.
function WeaponInstance:PeekChainStep(now: number): number
	local length = WeaponStats.ChainLength(self.Config)
	if length <= 1 or not self.ChainStep then
		return 1
	end
	local resetTime = self.Config.ChainResetTime or CombatConfig.CHAIN_RESET_TIME
	if now > self.ChainReadyAt + resetTime then
		return 1
	end
	return self.ChainStep % length + 1
end

-- Commits a swing starting at `now` to the chain and returns its step.
function WeaponInstance:AdvanceChain(now: number): number
	local step = self:PeekChainStep(now)
	self.ChainStep = step
	self.ChainReadyAt = now + WeaponStats.Get(self.Config, "Cooldown", step)
	return step
end

function WeaponInstance:AddHook(hookName: string, hook: (...any) -> ...any)
	table.insert(self.Hooks[hookName], hook)
end

function WeaponInstance:CanFire(): boolean
	for _, hook in self.Hooks.CanFire do
		if hook(self) == false then
			return false
		end
	end
	return true
end

function WeaponInstance:ModifyIntent(intent)
	for _, hook in self.Hooks.ModifyIntent do
		hook(self, intent)
	end
end

function WeaponInstance:Destroy()
	self.Trove:Destroy()
end

return WeaponInstance
