--[[
	CritJuice

	Sells a critical hit, on every weapon (WeaponInstance attaches it after the
	weapon's own juice, so its flash lands over the plain white HitFlash). The
	struck enemy flashes red-orange and sparks burst from it; on your own
	crit the camera kicks, the pad buzzes and the crit sting plays, once per
	CritConfig.JUICE.GAP so a crowd of crits from one shot sells it once,
	and the swing freezes a beat, at most once per HIT_STOP_GAP so a fast gun
	that crits every shot doesn't stall the fight's clock. The number is DamageNumbers' (JuiceDirector, with the crit). A
	world boss hit's crit is predicted here and settled by the server.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local CritConfig = require(ReplicatedStorage.Shared.Configs.CritConfig)

--//Packages
local HapticUtils = require(ReplicatedStorage.Shared.Packages.HapticUtils)

--//Modules
local Effects = require(script.Parent.Parent.Effects)

local JUICE = CritConfig.JUICE

-- When the last sting and hit-stop played (os.clock), shared by every weapon
-- so a swap mid-burst doesn't double them.
local lastStingAt = -math.huge
local lastHitStopAt = -math.huge

local function sting(director: any)
	local now = os.clock()
	if now - lastHitStopAt >= JUICE.HIT_STOP_GAP then
		lastHitStopAt = now
		director.HitStop(JUICE.HIT_STOP)
	end
	if now - lastStingAt < JUICE.GAP then
		return
	end
	lastStingAt = now
	director.Shake(JUICE.SHAKE)
	HapticUtils.Play(JUICE.HAPTIC)
	for _, layer in JUICE.SOUNDS do
		director.PlaySound(layer.Sound, JUICE.PITCH_VARIATION, layer.Speed)
	end
end

return function(ctx: any, _params: any)
	ctx.Trove:Connect(ctx.Events.HitPredicted, function(hit: any)
		if not hit.Crit then
			return
		end
		local model = hit.Target.Model
		if model then
			Effects.Flash(model, JUICE.FLASH_COLOR, JUICE.FLASH_DURATION)
		end
		Effects.Burst(hit.Contact or hit.Position, JUICE.BURST_COLOR, JUICE.BURST_COUNT)
		if ctx.IsLocal then
			sting(ctx.Director)
		end
	end)
end
