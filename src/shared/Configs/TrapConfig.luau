--[[
	TrapConfig

	Being trapped in a cage (TrapService, Shared.Combat.Trap, TrapController):
	a hazard with a Trap (the Cagebreaker's cage shower) drops a cage over a
	player. Inside they can't move, attack or be thrown or stunned, only
	hurt, until someone (them included) picks its lock (LockpickConfig.Kinds).

	The cage comes from Shared.Assets.BossAttacks.<AssetFolder>.<Asset> (the
	hazard's Trap names them): a Model pivoted at its floor, holding a Body,
	a Door, a Lock and a LockBroken (hidden), and a PromptPoint with the
	ProximityPrompt. Its Door, Lock and LockBroken are what LockedCageController
	animates as it opens, the same as a rescue cage's.
]]

local TrapConfig = {}

-- The Player attribute that's true while they're trapped (clients lock
-- themselves through it).
TrapConfig.ATTRIBUTE = "Trapped"
-- The Player attribute holding the server time until which a freed player
-- can't be trapped again (a falling cage's hazard has it as its Immune).
TrapConfig.IMMUNE_ATTRIBUTE = "TrapImmuneUntil"
-- Seconds a freed player can't be trapped again.
TrapConfig.IMMUNE_TIME = 3
-- Seconds an opened cage stays (its door swinging open, then fading:
-- OPEN.FADE_DELAY + FADE_TIME) before the server removes it.
TrapConfig.CLEANUP_TIME = 1.8
-- Studs below the player's feet the server looks for ground to set the cage
-- (and the player) on.
TrapConfig.GROUND_PROBE = 30

-- The local player's side (TrapController).
TrapConfig.CLIENT = {
	-- Sounds under SoundService.SFX: the cage slamming shut on you, and
	-- being let out.
	TRAPPED_SOUND = "Cage/Rattle",
	FREED_SOUND = "Cage/Burst",
	TRAPPED_SHAKE = 0.6,
	-- The phone/gamepad buzz on being trapped (HapticUtils).
	TRAPPED_HAPTIC = Enum.HapticEffectType.GameplayCollision,
}

-- How an opening cage plays out on every client (LockedCageController), for
-- rescue cages and trap cages alike.
TrapConfig.OPEN = {
	-- The door swings out on its hinge DOOR_ANGLE degrees over DOOR_TIME
	-- (Back Out, so it bangs open).
	DOOR_ANGLE = 115,
	DOOR_TIME = 0.4,
	-- Seconds after the lock snaps that a rescued animal leaves its cage
	-- (the door's open), and that the cage starts fading, over FADE_TIME.
	FLY_DELAY = 0.35,
	FADE_DELAY = 1.1,
	FADE_TIME = 0.5,
	-- A burst of BURST_COUNT sparks of BURST_COLOR at the lock.
	BURST_COUNT = 30,
	BURST_COLOR = Color3.fromRGB(255, 220, 90),
	-- Sound under SoundService.SFX, within SOUND_RANGE studs.
	SOUND = "Cage/Break",
	SOUND_RANGE = 80,
}

return TrapConfig
