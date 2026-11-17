--[[
	SpecialAttacks

	The kinds of special attack (SpecialAttacksConfig: each weapon's special
	names one). A kind is a module here, client only, with:

	  Strikes        the strike names it lands; the special must define each
	                 (checked at load)
	  Plan(ctx)      optional: decides where it goes (aim, landing points)
	                 and returns `show`, everything teammates need to draw it:
	                 { Point?, Direction?, Points?, Seed? } (the server trims
	                 anything else). Runs before the special is sent.
	  Run(ctx, show) plays it out on the user's client and lands its strikes
	                 (ctx:Strike). Yields; returns when it's over.
	  Show(view, show) optional: draws it, on the user's client (view is the
	                 ctx) and on teammates' (Combat.SpecialUsed). Visual only.
	                 Yields.

	view (SpecialAttackController builds it):
	  Special, WeaponId, Weapon (the WeaponInstance, maybe nil for a
	  teammate), Character, Root, IsLocal, Start (os.clock it began), Trove
	  (cleaned when it ends), Get(field) (SpecialAttacksConfig.Get),
	  StrikeConfig(name) (AttackConfig.Of), Muzzle() (the gun's muzzle, else
	  the root), Wait(seconds) and Animate(seconds, step(alpha)) -> false
	  once it's been cut short (the character died or the weapon changed):
	  stop then.
	ctx, the user's own (a view, plus):
	  Humanoid, Strike(name, options) -> boolean (WeaponController.FireStrike),
	  Aim() -> (target?, point?), AimDirection() -> flat unit Vector3,
	  AimPoint(maxDistance) -> a ground point no further than that,
	  ClearDistance(direction, distance) -> how far before a wall,
	  Targets() (ContextRouter.GetTargets), SetBusy(on) (no ordinary attacks,
	  the kind turns the character), Lock(on) (MovementLock), Face(direction),
	  SetOverride(strike, seconds) / ClearOverride() (every ordinary attack
	  is that strike meanwhile). Client/Combat/SpecialSession builds both and
	  lets go of everything when the special ends.

	Kinds share Common/Fx for drawing.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local SpecialAttacksConfig = require(ReplicatedStorage.Shared.Configs.SpecialAttacksConfig)

local SpecialAttacks = {}

SpecialAttacks.Kinds = {}
for _, module in script:GetChildren() do
	if module:IsA("ModuleScript") then
		SpecialAttacks.Kinds[module.Name] = require(module)
	end
end

for weaponId, special in SpecialAttacksConfig.Items do
	local kind = SpecialAttacks.Kinds[special.Kind]
	if not kind then
		error(`SpecialAttacksConfig.{weaponId}: no special attack kind {special.Kind}`)
	end
	for _, strikeName in kind.Strikes do
		if not special.Strikes[strikeName] then
			error(`SpecialAttacksConfig.{weaponId}: kind {special.Kind} needs a strike named {strikeName}`)
		end
	end
end

return SpecialAttacks
