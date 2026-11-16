--[[
	AreaRunClient

	What this client knows about its party's current run (AreaRunService on
	the server): the box of every area, sent once on join, and which areas the
	party has cleared since it last left the safe zone, sent again whenever
	that changes. Nothing here draws anything; AreaWallsController and
	GoHomePadsController each Observe it and bring the world in line.

	A run resetting arrives as an empty cleared list: the walls come back and
	the Go Home pads go.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Signal = require(ReplicatedStorage.Shared.Packages.Signal)

export type Box = { Area: string, CFrame: CFrame, Size: Vector3 }

local AreaRunClient = {}

-- Fires (justCleared: string?) when the boxes or the cleared areas change;
-- justCleared is the area cleared just now, if that's what changed.
AreaRunClient.Changed = Signal.new()

local boxes: { Box } = {}
local cleared: { [string]: true } = {}

-- Every area's box, in AreasConfig.Order. Read only.
function AreaRunClient.GetBoxes(): { Box }
	return boxes
end

-- [areaName] = true for every area cleared on this run. Read only.
function AreaRunClient.GetCleared(): { [string]: true }
	return cleared
end

-- Calls back now, and again on every change (see Changed), so a controller
-- that starts after the first data arrived still gets it.
function AreaRunClient.Observe(callback: (justCleared: string?) -> ())
	AreaRunClient.Changed:Connect(callback)
	task.spawn(callback, nil)
end

function AreaRunClient.Start()
	Net:Connect(RemoteConfig.Areas.Boxes.Name, function(list: { Box })
		boxes = list
		AreaRunClient.Changed:Fire(nil)
	end)

	Net:Connect(RemoteConfig.Areas.Run.Name, function(areaNames: { string }, justCleared: string?)
		table.clear(cleared)
		for _, areaName in areaNames do
			cleared[areaName] = true
		end
		AreaRunClient.Changed:Fire(justCleared)
	end)
end

return AreaRunClient
