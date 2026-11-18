--!strict
--[[
	Tutorial kind: Buy

	Finished by buying the step's Weapon (WeaponService.Bought). Already done
	once it's owned. When the step starts, the player's Cash is topped up to its
	price, once ever (context.Once), so a new player isn't left waiting on a
	first animal's few Cash a second.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local TutorialConfig = require(ReplicatedStorage.Shared.Configs.TutorialConfig)
local WeaponsConfig = require(ReplicatedStorage.Shared.Configs.WeaponsConfig)

--//Packages
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Modules
local BigNumber = require(ReplicatedStorage.Shared.Modules.BigNumber)
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Services
local DataManager = require(ServerScriptService.Server.Data.Manager)

local Kind = require(script.Parent.Kind)

local Buy = {}

function Buy.Validate(step: TutorialConfig.Step)
	assert(WeaponsConfig.Items[step.Weapon :: string], `TutorialConfig: step {step.Id} names unknown weapon {tostring(step.Weapon)}`)
end

function Buy.Connect(step: TutorialConfig.Step, context: Kind.Context)
	context.Services.WeaponService.Bought:Connect(function(player: Player, weaponId: string)
		if weaponId == step.Weapon then
			context.Complete(player, step.Id)
		end
	end)
end

function Buy.IsDone(player: Player, step: TutorialConfig.Step, context: Kind.Context): boolean
	return context.Services.WeaponService.Owns(player, step.Weapon :: string)
end

function Buy.Activate(player: Player, step: TutorialConfig.Step, context: Kind.Context)
	local price = WeaponsConfig.Items[step.Weapon :: string].Price
	local cash = BigNumber.FromAny(DataManager.Get(player, "Cash"))
	if BigNumber.IsGreaterOrEqual(cash, BigNumber.New(price)) or not context.Once(player, `Granted:{step.Id}`) then
		return
	end
	-- Cash is below a weapon price here, so it fits a plain number.
	local amount = math.ceil(price - cash.mantissa * 10 ^ cash.exponent)
	context.Services.CurrencyService.Add(player, amount)
	if step.GrantText then
		Notify.Send(player, step.GrantKind or "success", TextTemplate.Fill(step.GrantText, { cash = NumberFormat.Format(amount) }))
	end
end

return Buy
