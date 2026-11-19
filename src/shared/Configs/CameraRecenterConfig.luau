-- Swinging the camera round behind the character after a teleport
-- (CameraRecenter, CameraRecenterController).
local CameraRecenterConfig = {}

-- How high the camera sits, relative to how far back it is (0.7 = looking
-- down about 35 degrees), keeping the player's own zoom distance.
CameraRecenterConfig.HEIGHT_PER_DISTANCE = 0.7

-- Seconds after the server's word before turning the camera, so the moved
-- character has replicated and the camera turns round it where it now stands.
CameraRecenterConfig.DELAY = 0.1

return CameraRecenterConfig
