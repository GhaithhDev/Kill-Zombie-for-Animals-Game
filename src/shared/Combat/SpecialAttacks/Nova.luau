--[[
	Nova (the Sword's Whirlwind, the Freeze Gun's Flash Freeze)

	The player spins on the spot, SpinTurns full turns over SpinTime (0: it
	stands still), and at HitAt everything round them is struck at once:
	strike Nova, a Burst on the player.

	Show: Sound as it starts; at HitAt a ring of Color swelling to the
	strike's BlastRadius over RingTime, Particles sparks, HitSound, Shake and,
	for the user, a camera Push of that many studs.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Effects = require(ReplicatedStorage.Shared.Combat.Juice.Effects)
local Fx = require(script.Parent.Common.Fx)

local Nova = {}

Nova.Strikes = { "Nova" }

local function spin(ctx)
	local spinTime = ctx:Get("SpinTime") or 0
	if spinTime <= 0 then
		return
	end
	local root = ctx.Root
	local look = root.CFrame.LookVector
	local base = math.atan2(-look.X, -look.Z)
	local turns = ctx:Get("SpinTurns") or 1
	ctx:SetBusy(true)
	ctx:Animate(spinTime, function(alpha: number)
		root.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, base + alpha * turns * 2 * math.pi, 0)
	end)
	ctx:SetBusy(false)
end

-- The strike lands in Run's own thread: the session ends once Run and Show
-- return, so a strike left waiting in another thread would be cut off.
function Nova.Run(ctx)
	local spinning = true
	task.spawn(function()
		spin(ctx)
		spinning = false
	end)
	if ctx:Wait(ctx:Get("HitAt")) then
		ctx:Strike("Nova", { Center = ctx.Root.Position })
	end
	while spinning and ctx:Active() do
		task.wait()
	end
end

function Nova.Show(view)
	Fx.Sound(view, view:Get("Sound"))
	if not view:Wait(view:Get("HitAt")) then
		return
	end
	local center = Fx.Ground(view.Root.Position)
	local color = view:Get("Color")
	Fx.Ring(center, view:StrikeConfig("Nova").BlastRadius, color, view:Get("RingTime"))
	Effects.Burst(center + Vector3.yAxis * 2, color, view:Get("Particles"))
	Fx.Sound(view, view:Get("HitSound"))
	Fx.Shake(view, view:Get("Shake"))
	if view.IsLocal then
		Fx.Push(view:Get("Push"))
	end
end

return Nova
