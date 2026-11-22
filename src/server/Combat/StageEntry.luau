--!strict
--[[
	StageEntry

	Where a player lands when moved straight into a stage, and which stages a
	run starting there counts as cleared. Shared by the Battle button
	(BattleService), the stage warp (StageWarpService) and the admin panel's
	Teleport, so they all land the same way.

	Reads from Studio: Workspace.Functional.Areas.<stage> (through AreaPresence).
	Tunables: AreasConfig.STAGE_ENTRY.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)

--//Services
local AreaPresence = require(ServerScriptService.Server.Combat.AreaPresence)

local ENTRY = AreasConfig.STAGE_ENTRY

local StageEntry = {}

-- Every stage before `areaName` in AreasConfig.Order: what a run starting at
-- it counts as cleared, so its wall and every one before it are open.
function StageEntry.StagesBefore(areaName: string): { [string]: true }
	local cleared = {}
	for _, stage in AreasConfig.Order do
		if stage == areaName then
			break
		end
		cleared[stage] = true
	end
	return cleared
end

-- Where a character lands in the stage, facing into it. `slot` (1, 2...) of
-- `count` spreads a party side by side across its middle line. Nil for a
-- stage with no box.
function StageEntry.ArrivalOf(areaName: string, slot: number?, count: number?): CFrame?
	local area = AreaPresence.GetArea(areaName)
	if not area then
		return nil
	end
	local size = area.Size
	local across = ((slot or 1) - ((count or 1) + 1) / 2) * ENTRY.SPACING
	local offset = Vector3.new(
		math.clamp(across, -size.X / 2, size.X / 2),
		-size.Y / 2 + ENTRY.HEIGHT,
		size.Z / 2 - math.min(ENTRY.INSET, size.Z / 2)
	)
	local position = area.CFrame:PointToWorldSpace(offset)
	-- A box's LookVector is its -Z: from the entrance into the stage.
	local inward = area.CFrame.LookVector * Vector3.new(1, 0, 1)
	return CFrame.lookAt(position, position + inward)
end

return StageEntry
