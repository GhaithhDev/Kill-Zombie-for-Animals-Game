--[[
	Fields

	Checks a kind's Validate shares: a broken attack would quietly never
	fire, so a missing or bad number stops the game from loading instead.
	Messages name the attack's Kind.
]]

local Fields = {}

-- Errors unless `config[field]` is a number above 0.
function Fields.Positive(config, field: string, where: string)
	if typeof(config[field]) ~= "number" or config[field] <= 0 then
		error(`{where}: a {config.Kind} attack needs a {field}, above 0`)
	end
end

return Fields
