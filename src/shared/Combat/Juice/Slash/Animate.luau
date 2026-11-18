--[[
	Animate

	Runs a slash effect's frames on the juice clock: `step(elapsed)` every
	frame, with time scaled by JuiceDirector's slow motion and held still
	through hit-stop, so a slash freezes with the swing on a heavy hit. Hit-stop
	starts the same frame an effect does, so it only holds an effect once it
	has run SlashConfig.FREEZE_AFTER and opened enough to be seen. The last
	call gets exactly `duration`, then the parts given are destroyed.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

--//Configs
local SlashConfig = require(ReplicatedStorage.Shared.Configs.SlashConfig)

--//Modules
local JuiceDirector = require(script.Parent.Parent.JuiceDirector)

local Animate = {}

function Animate.Run(duration: number, parts: { Instance }, step: (number) -> ())
	local elapsed = 0
	local connection: RBXScriptConnection
	local function finish()
		connection:Disconnect()
		for _, part in parts do
			part:Destroy()
		end
	end
	connection = RunService.Heartbeat:Connect(function(dt)
		local frozen = JuiceDirector.IsFrozen()
		if frozen and elapsed >= SlashConfig.FREEZE_AFTER then
			return
		end
		-- Opening during hit-stop runs at full speed, slow motion aside.
		local rate = if frozen then 1 else JuiceDirector.TimeScale()
		elapsed = math.min(duration, elapsed + dt * rate)
		-- An error in one frame must not leave the parts in the world.
		local ok, err = pcall(step, elapsed)
		if not ok then
			warn(`Animate: {err}`)
			finish()
		elseif elapsed >= duration then
			finish()
		end
	end)
	step(0)
end

-- 0..1 eased out (fast then settling), for sweeps and growth.
function Animate.QuadOut(alpha: number): number
	alpha = math.clamp(alpha, 0, 1)
	return 1 - (1 - alpha) * (1 - alpha)
end

-- 0..1 of the way through a span of `length` starting at `from` (clamped).
function Animate.Progress(elapsed: number, from: number, length: number): number
	if length <= 0 then
		return if elapsed >= from then 1 else 0
	end
	return math.clamp((elapsed - from) / length, 0, 1)
end

return Animate
