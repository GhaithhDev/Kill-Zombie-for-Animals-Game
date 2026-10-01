--[[
	EncounterController

	Owns the one EncounterContext this client has for the whole session and
	makes it the default combat context, so weapons hit the party's area fights
	whenever no other fight (the world boss) has taken over.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Combat
local ContextRouter = require(ReplicatedStorage.Shared.Combat.ContextRouter)
local EncounterContext = require(ReplicatedStorage.Shared.Combat.EncounterContext)

local EncounterController = {}

local context = nil

-- Created on first use, so a controller starting before this one can still
-- reach it.
function EncounterController.GetContext()
	if not context then
		context = EncounterContext.new()
	end
	return context
end

function EncounterController.Start()
	ContextRouter.SetDefault(EncounterController.GetContext())
end

return EncounterController
