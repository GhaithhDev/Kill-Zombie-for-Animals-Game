-- On a kill, the target swells, shrinks away and bursts into particles. Or,
-- FlingChance of the time, its corpse is flung away from the attacker
-- instead, tumbling, and sinks into the ground where it lands (Effects.Fling;
-- bosses always pop).
-- Params: Color (Color3), Particles (count), FlingChance (0 to 1, 0 by
-- default), FlingSpeed, FlingLift (studs per second away and up), FlingSpin
-- (degrees per second); unset ones use EncounterConfig.JUICE.FLING.

local Effects = require(script.Parent.Parent.Effects)

return function(ctx, params)
	local color = params.Color or Color3.fromRGB(120, 200, 90)
	local count = params.Particles or 24
	local flingChance = params.FlingChance or 0
	local fling = { Speed = params.FlingSpeed, Lift = params.FlingLift, Spin = params.FlingSpin }

	ctx.Trove:Connect(ctx.Events.Kill, function(hit)
		local target = hit.Target
		local model = target.Model :: Model?
		if not model then
			return
		end
		local root = ctx.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and not target.IsBoss and math.random() < flingChance then
			Effects.Fling(model, root.Position, color, fling)
		else
			Effects.DeathPop(model, target:GetPosition(), color, count)
		end
	end)
end
