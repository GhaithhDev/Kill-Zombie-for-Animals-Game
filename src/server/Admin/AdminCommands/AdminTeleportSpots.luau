--[[
	AdminTeleportSpots

	Where the Me tab's Teleport picker can send the admin, as a CFrame for
	CharacterMover:

	  Home     the hub's Go Home spot (Workspace.Functional.GoHomeSpot)
	  Base     the admin's own base (PlotAssignment.GetBaseArrival)
	  <stage>  any AreasConfig stage: its entrance, facing in, the same spot
	           the stage warp lands on (StageWarpService.ArrivalOf). Only a
	           teleport: it doesn't change the run, so a stage the run hasn't
	           opened starts no fight.

	The client's picker lists the same ids (AdminController's Destinations).
	(Ported from Throw Food for Animals, whose spots are its throw areas.)
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

--//Configs
local AdminConfig = require(ReplicatedStorage.Shared.Configs.AdminConfig)
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)

--//Services
local PlotAssignment = require(ServerScriptService.Server.Plot.PlotAssignment)
local StageWarpService = require(ServerScriptService.Server.Admin.StageWarpService)

local AdminTeleportSpots = {}

AdminTeleportSpots.HOME = "Home"
AdminTeleportSpots.BASE = "Base"

local function HomeCFrame(): CFrame?
	local functional = Workspace:FindFirstChild("Functional")
	local spot = functional and functional:FindFirstChild(AreasConfig.GO_HOME.HOME_SPOT_NAME)
	return if spot and spot:IsA("BasePart") then spot.CFrame * CFrame.new(0, AdminConfig.TELEPORT_ARRIVE_HEIGHT, 0) else nil
end

function AdminTeleportSpots.IsValid(id: unknown): boolean
	return id == AdminTeleportSpots.HOME
		or id == AdminTeleportSpots.BASE
		or (typeof(id) == "string" and AreasConfig.Items[id] ~= nil)
end

-- The landing CFrame for `id` (for `admin`, whose base it may be), or nil if
-- the map is missing it.
function AdminTeleportSpots.Resolve(admin: Player, id: string): CFrame?
	if id == AdminTeleportSpots.HOME then
		return HomeCFrame()
	elseif id == AdminTeleportSpots.BASE then
		return PlotAssignment.GetBaseArrival(admin, AdminConfig.TELEPORT_ARRIVE_HEIGHT)
	end
	return StageWarpService.ArrivalOf(id)
end

return AdminTeleportSpots
