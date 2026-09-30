local AdminConfig = {}

-- While false every player can fire the AdminAction remote. Set to true and
-- put real UserIds in Whitelist before the place goes public.
AdminConfig.WHITELIST_ACTIVE = false
AdminConfig.Whitelist = {
	4176117504 -- Put your id here
}

-- The panel has no topbar icon (its ToggleButton ObjectValue is deliberately
-- unset), so this key is the only way to open it.
AdminConfig.OPEN_KEYBIND = Enum.KeyCode.P

function AdminConfig.IsWhitelisted(player)
	return table.find(AdminConfig.Whitelist, player.UserId) ~= nil
end

local SUFFIXES = {
	K = 1e3,
	M = 1e6,
	B = 1e9,
	T = 1e12,
}

-- Accepts "1B" / "500M" / "10k" / "2.5M" / plain digits, so admins can type
-- amounts the way BigNumber.Format already displays them instead of counting
-- zeroes. Returns nil for anything unparseable. Shared rather than
-- client-side so the server re-parses the raw text itself and never has to
-- trust a number the client did the maths on.
function AdminConfig.ParseAmount(text: string): number?
	if typeof(text) ~= "string" then
		return nil
	end

	local trimmed = text:gsub("[%s,]", ""):upper()
	if trimmed == "" then
		return nil
	end

	local numberPart, suffix = trimmed:match("^(-?%d*%.?%d+)([KMBT]?)$")
	if not numberPart then
		return nil
	end

	local value = tonumber(numberPart)
	if not value then
		return nil
	end

	return value * (SUFFIXES[suffix] or 1)
end

return AdminConfig
