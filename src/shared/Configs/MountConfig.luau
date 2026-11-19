-- Riding one of your animals (MountService, MountController, MountSeatController).
local MountConfig = {}

-- Attachment marking where the rider sits, under any part of the animal
-- template. The rider follows it as that part animates (MountSeatController),
-- so one under HumanoidRootPart, which never animates, holds the rider still.
-- A template without one seats the rider on top of its bounding box.
MountConfig.MOUNT_ATTACHMENT_NAME = "MountPoint"

-- Where the rider's HumanoidRootPart sits relative to the MountPoint (studs).
-- Shared by every animal; per-animal tuning belongs on the attachment itself.
MountConfig.RIDER_SEAT_OFFSET = CFrame.new(0, 1.5, 0)

-- Name of the animal model welded under the rider's character.
MountConfig.MOUNT_MODEL_NAME = "Mount"

-- Player attribute holding the AnimalId being ridden, nil when not riding.
MountConfig.MOUNTED_ATTRIBUTE = "MountedAnimalId"

-- Player attributes that mean the player is fighting (AreaPresence's fight
-- area, the world boss arena): riding stops, and can't start, while either is set.
MountConfig.BLOCKING_ATTRIBUTES = { "CombatArea", "InWorldBoss" }

-- Seconds between two mount or dismount requests from one player.
MountConfig.MOUNT_COOLDOWN = 0.5
-- Seconds between rides on a base animal (getting on despawns it from the
-- base and getting off rebuilds it), so that can't be spammed.
MountConfig.BASE_RIDE_COOLDOWN = 2

-- The EquipAnimals card's Ride button colour, for a flat (not raised) button.
MountConfig.RIDE_BUTTON_COLOR = Color3.fromRGB(70, 170, 90)

-- The key that rides the animal in hand (or gets off), and the texts.
MountConfig.RIDE_KEY = Enum.KeyCode.R
MountConfig.RIDE_TEXT = "Ride"
MountConfig.DISMOUNT_TEXT = "Dismount"
MountConfig.CANT_RIDE_TEXT = "You can't ride right now!"

-- The "Ride" prompt on each of your animals in your base: its name, and how
-- far from the animal's edge it reaches (studs).
MountConfig.PROMPT_NAME = "RidePrompt"
MountConfig.PROMPT_MAX_DISTANCE = 10

-- Seconds between the server's checks of whether a rider is moving, and the
-- horizontal speed (studs/s) above which the mount plays its walk animation
-- (AnimationsConfig "<AnimalName>Walk").
MountConfig.ANIMATE_INTERVAL = 0.2
MountConfig.WALK_SPEED_THRESHOLD = 1

-- AnimationsConfig keys for the rider's sitting pose, by rig type.
MountConfig.SIT_ANIMATION_R6 = "RiderSitR6"
MountConfig.SIT_ANIMATION_R15 = "RiderSitR15"

return MountConfig
