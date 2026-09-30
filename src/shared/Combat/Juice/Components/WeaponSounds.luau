-- Plays the weapon's SwingSounds on every swing and its ImpactSounds once per
-- swing that hits anything, picking by chain step and variant the way
-- WeaponsConfig describes. Local player only. Attached to every weapon by
-- WeaponInstance, since the sounds are weapon fields rather than a Juice entry.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)
local WeaponStats = require(ReplicatedStorage.Shared.Combat.WeaponStats)

return function(ctx, _params)
	if not ctx.IsLocal then
		return
	end
	local config = ctx.Weapon.Config
	local memory = ctx.Weapon.PickMemory

	local function play(field: string, step: number)
		local name = WeaponStats.Pick(config, field, step, memory)
		if name then
			ctx.Director.PlaySound(name, CombatConfig.SOUND_PITCH_VARIATION)
		end
	end

	ctx.Trove:Connect(ctx.Events.Swing, function(attack)
		play("SwingSounds", attack.ChainStep)
	end)
	ctx.Trove:Connect(ctx.Events.Landed, function(_hits, intent)
		play("ImpactSounds", intent.ChainStep)
	end)
end
