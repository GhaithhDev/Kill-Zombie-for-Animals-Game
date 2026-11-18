--!strict
--[[
	Tutorial kind: Stage

	Finished by clearing the step's Stage while standing in it (EncounterService
	.Cleared, which lists the players inside). Already done when the player has
	ever got past that stage (the furthest area they've opened,
	AreaUnlockService.GetBestArea, comes after it in AreasConfig.Order), or
	when their party's run has it cleared: a teammate cleared it while they
	were dead or elsewhere, or they joined a party that had. Every run change
	(a clear, a merge) rechecks the party, since a stage cleared on the run
	can't be fought again until it resets.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local TutorialConfig = require(ReplicatedStorage.Shared.Configs.TutorialConfig)

local Kind = require(script.Parent.Kind)

local Stage = {}

function Stage.Validate(step: TutorialConfig.Step)
	assert(AreasConfig.Items[step.Stage :: string], `TutorialConfig: step {step.Id} names unknown stage {tostring(step.Stage)}`)
end

function Stage.Connect(step: TutorialConfig.Step, context: Kind.Context)
	local services = context.Services
	services.EncounterService.Cleared:Connect(function(areaName: string, players: { Player })
		if areaName ~= step.Stage then
			return
		end
		for _, player in players do
			context.Complete(player, step.Id)
		end
	end)
	local function recheckParty(partyId: number)
		for _, member in services.PartyService.GetMembers(partyId) do
			context.Recheck(member)
		end
	end
	services.AreaRunService.Cleared:Connect(recheckParty)
	services.AreaRunService.Merged:Connect(recheckParty)
end

function Stage.IsDone(player: Player, step: TutorialConfig.Step, context: Kind.Context): boolean
	local services = context.Services
	local party = services.PartyService.GetParty(player)
	if party and services.AreaRunService.IsCleared(party.Id, step.Stage :: string) then
		return true
	end
	local best = table.find(AreasConfig.Order, services.AreaUnlockService.GetBestArea(player))
	local stage = table.find(AreasConfig.Order, step.Stage :: string)
	return best ~= nil and stage ~= nil and best > stage
end

return Stage
