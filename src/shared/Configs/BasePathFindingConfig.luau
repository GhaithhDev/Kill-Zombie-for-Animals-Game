local BasePathFindingConfig = {}

BasePathFindingConfig.LOS_OFFSET_FROM_EDGE = .5

-- Studs/sec. Measured over real elapsed time rather than per-tick distance so
-- the threshold means the same thing at any service's locomotion cadence.
BasePathFindingConfig.STUCK_SPEED = 1

-- Consecutive blocked-LOS ticks required before a straight-line steer gives up
-- and hands over to SimplePath. HasLineOfSight casts three rays across the
-- NPC's full width to a single endpoint, so a single ray clipping a corner
-- mid-chase would otherwise flip branches - and every flip costs either a path
-- compute or StopPath's full stop.
BasePathFindingConfig.BLOCKED_TICKS_BEFORE_PATH = 2

return BasePathFindingConfig