--[[
	BossTokensDisplayController

	The player's Boss Tokens on the HUD (HUD.Stats.BossTokens.Amount, under
	the Cash counter), from PlayerData.BossTokens. The icon pops whenever the
	count goes up (a fight paid out). Settings: BossShopConfig.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local BossShopConfig = require(ReplicatedStorage.Shared.Configs.BossShopConfig)

--//Packages
local GuiScaleUtils = require(ReplicatedStorage.Shared.Packages.GuiScaleUtils)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

--//Controllers
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)
local UIRef = require(script.Parent.UIRef)

local BossTokensDisplayController = {}

function BossTokensDisplayController.Start()
	UIRef.OnReady({ "HUD", "Stats", "BossTokens" }, function(resolved)
		local row = resolved :: ImageLabel
		local amount = row:WaitForChild("Amount") :: TextLabel
		local last: number? = nil
		PlayerDataClient.Observe(BossShopConfig.DATA_KEY, function(value)
			local count = tonumber(value) or 0
			amount.Text = NumberFormat.Format(count)
			if last and count > last then
				GuiScaleUtils.Pop(row, BossShopConfig.TOKEN_POP, BossShopConfig.TOKEN_POP_TIME)
			end
			last = count
		end)
	end)
end

return BossTokensDisplayController
