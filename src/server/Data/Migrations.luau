--[[
	Migrations

	Brings a saved profile up to date the moment it loads (Data/init, right
	after Reconcile), before any service can read it. Each step is safe to run
	on every load: on a profile that's already current it changes nothing.

	  - UnlockedAreas from before stages (2026-11-16) held biome names
	    ("WetLands"). Reaching a biome meant clearing every one before it, so
	    the furthest one becomes every stage of it and of the biomes before it
	    (AreasConfig.StageKey), and the biome keys go.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)

local Migrations = {}

local function biomeUnlocksToStages(data: { [string]: any })
	local unlocked = data.UnlockedAreas
	if typeof(unlocked) ~= "table" then
		return
	end
	local furthest = 0
	for index, biome in AreasConfig.Biomes do
		if unlocked[biome.Name] ~= nil and not AreasConfig.Items[biome.Name] then
			if unlocked[biome.Name] then
				furthest = math.max(furthest, index)
			end
			unlocked[biome.Name] = nil
		end
	end
	for index = 1, furthest do
		for stage = 1, AreasConfig.STAGE_COUNT do
			unlocked[AreasConfig.StageKey(AreasConfig.Biomes[index].Name, stage)] = true
		end
	end
end

function Migrations.Apply(data: { [string]: any })
	biomeUnlocksToStages(data)
end

return Migrations
