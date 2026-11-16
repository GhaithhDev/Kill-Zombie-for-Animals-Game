-- Plays a sound on one of the weapon's events, for a moment its SwingSounds
-- and ImpactSounds don't cover: the Plasma Cannon's shot leaving at the end
-- of its charge (SwingSounds play as the charge starts). Local player only.
-- Params: On ("Swing" | "Fired" | "Landed" | "Kill", default "Fired"), Sound
-- (a name or "Folder/Name" path under SoundService.SFX, a { Path, StartAt }
-- spec, or a list of those to pick from at random).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)

return function(ctx, params)
	if not ctx.IsLocal then
		return
	end
	local event = ctx.Events[params.On or "Fired"]
	if not event or not params.Sound then
		warn(`Sound: {ctx.Model.Name} needs a Sound and a known On event`)
		return
	end

	ctx.Trove:Connect(event, function()
		ctx.Director.PlaySound(params.Sound, CombatConfig.SOUND_PITCH_VARIATION)
	end)
end
