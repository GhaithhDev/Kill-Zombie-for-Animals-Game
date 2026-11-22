--!strict
--[[
	BadgesService

	Awards Roblox badges: a biome's boss badge to every player standing in its
	last stage when it's cleared (EncounterService.Cleared), and the world boss
	badge to everyone still in a world boss fight it loses
	(WorldBossService.Defeated). A badge already owned isn't awarded again
	(checked once per player and badge, then remembered for the session), and
	a badge id of 0 is skipped.

	Tunables: BadgesConfig.
]]

--//Services
local BadgeService = game:GetService("BadgeService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local BadgesConfig = require(ReplicatedStorage.Shared.Configs.BadgesConfig)

local BadgesService = {}

-- [player][badgeId] = true once owned (or just awarded).
local owned: { [Player]: { [number]: boolean } } = {}

local function award(player: Player, badgeId: number)
	if badgeId <= 0 or player.Parent ~= Players then
		return
	end
	local mine = owned[player]
	if not mine then
		mine = {}
		owned[player] = mine
	end
	if mine[badgeId] then
		return
	end
	mine[badgeId] = true
	task.spawn(function()
		local okHas, has = pcall(BadgeService.UserHasBadgeAsync, BadgeService, player.UserId, badgeId)
		if okHas and has then
			return
		end
		local ok, err = pcall(BadgeService.AwardBadge, BadgeService, player.UserId, badgeId)
		if not ok then
			-- Let a later clear try again.
			mine[badgeId] = nil
			warn(`BadgesService: couldn't award badge {badgeId} to {player.Name}: {err}`)
		end
	end)
end

function BadgesService.Start(Services)
	for _, biome in AreasConfig.Biomes do
		if BadgesConfig.Bosses[biome.Name] == nil then
			warn(`BadgesConfig: no Bosses entry for biome {biome.Name}`)
		end
	end
	Services.EncounterService.Cleared:Connect(function(areaName: string, players: { Player })
		local stage = AreasConfig.Items[areaName]
		if not stage or stage.Stage ~= AreasConfig.STAGE_COUNT then
			return
		end
		local badgeId = BadgesConfig.Bosses[stage.Biome] or 0
		for _, player in players do
			award(player, badgeId)
		end
	end)
	Services.WorldBossService.Defeated:Connect(function(players: { Player })
		for _, player in players do
			award(player, BadgesConfig.WorldBoss)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		owned[player] = nil
	end)
end

return BadgesService
