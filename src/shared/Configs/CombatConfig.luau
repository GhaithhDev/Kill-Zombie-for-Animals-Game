local CombatConfig = {}

CombatConfig.DEFAULT_WEAPON = "Sword"

-- How often the client sends its batched hit records.
CombatConfig.HIT_FLUSH_INTERVAL = 0.1

-- The server's fire-rate budget, in seconds. It refills in real time up to
-- FIRE_BUDGET_MAX and each accepted swing spends its step's Cooldown times
-- COOLDOWN_TOLERANCE, so network jitter never rejects a legit swing while a
-- client swinging faster than allowed runs dry. It belongs to the player, not
-- the weapon, so swapping weapons can't refill it. A swing that costs more
-- than FIRE_BUDGET_MAX raises the cap to its own cost, so slow weapons still
-- work.
CombatConfig.FIRE_BUDGET_MAX = 1.5
CombatConfig.COOLDOWN_TOLERANCE = 0.9

-- A chain goes back to its first step when the next swing starts more than
-- this long after the previous swing's cooldown ended.
CombatConfig.CHAIN_RESET_TIME = 0.6

-- Every swing and impact sound is played at a random speed within this much of
-- normal, so repeated sounds don't feel mechanical.
CombatConfig.SOUND_PITCH_VARIATION = 0.05

-- A newly equipped weapon can't hit anything for this long.
CombatConfig.EQUIP_DELAY = 0.2

-- An enemy can't be damaged until this long after it spawns. The client uses
-- the same window for the rise-out-of-the-ground spawn.
CombatConfig.HITTABLE_AFTER = 0.35

-- How quickly the character turns to face what it's swinging at. Higher is
-- snappier; around 25 turns it most of the way within a couple of frames.
CombatConfig.FACE_TURN_RATE = 25

-- How long a swing's juice keeps running after its hit lands (trail, facing).
CombatConfig.SWING_FOLLOW_THROUGH = 0.12

-- How long a killed enemy stays in the world for its death effects.
CombatConfig.CORPSE_TIME = 0.35

-- Taking damage, from anything (HurtController). Every character that loses
-- health flashes FLASH_COLOR, fading over FLASH_TIME. For the local player the
-- screen's corners (Main.HurtCorners) also flash, from CORNERS_TRANSPARENCY to
-- clear over CORNERS_FADE_TIME, the camera shakes and SOUND plays (a sound
-- under SoundService.SFX).
CombatConfig.HURT = {
	FLASH_COLOR = Color3.fromRGB(255, 40, 40),
	FLASH_TIME = 0.3,
	CORNERS_TRANSPARENCY = 0.2,
	CORNERS_FADE_TIME = 0.5,
	SHAKE = 0.3,
	SOUND = "SlashHit2",
}

-- Where a weapon sits in the hand, on top of the hand's RightGripAttachment.
-- Identity holds it the way a Tool is held: weapon models are built with the
-- blade along the Handle's +Y, which the grip attachment points forward.
CombatConfig.DEFAULT_GRIP = CFrame.identity

return CombatConfig
