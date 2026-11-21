--[[
	Overdrive (the Submachine Gun's Bullet Hose, the Minigun's Lead Wall)

	For Duration every ordinary shot is strike Rapid (WeaponController's
	override): its CooldownScale fires faster, and it may change anything
	else (more MaxTargets to go through enemies, SpinUpTime 0 for no
	spin-up). With Rooted the player can't walk while it lasts.

	Show: Sound, and the character glows Color (GlowTransparency) while it
	lasts.

	Flourishes (Common/Flourish; look values in SpecialAttacksConfig): a
	MuzzleArc every Interval while it lasts.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Tint = require(ReplicatedStorage.Shared.Combat.Juice.Tint)
local Fx = require(script.Parent.Common.Fx)
local Flourish = require(script.Parent.Common.Flourish)

local Overdrive = {}

Overdrive.Strikes = { "Rapid" }

function Overdrive.Run(ctx)
	local duration = ctx:Get("Duration")
	local rooted = ctx:Get("Rooted") == true
	ctx:SetOverride("Rapid", duration)
	if rooted then
		ctx:Lock(true)
	end
	ctx:Wait(duration)
	ctx:ClearOverride()
	if rooted then
		ctx:Lock(false)
	end
end

function Overdrive.Show(view)
	Fx.Sound(view, view:Get("Sound"))
	local character = view.Character
	Tint.SetGlow(character, view:Get("Color"), view:Get("GlowTransparency"))
	view.Trove:Add(function()
		Tint.SetGlow(character, nil)
	end)
	-- Muzzle arcs every Interval until it ends (or the view is cut short).
	local arc = view:Get("MuzzleArc")
	local duration = view:Get("Duration")
	if not arc then
		view:Wait(duration)
		return
	end
	local elapsed = 0
	while elapsed < duration do
		Flourish.MuzzleArc(view, arc.Color or view:Get("Color"), arc)
		local wait = math.min(arc.Interval, duration - elapsed)
		if not view:Wait(wait) then
			return
		end
		elapsed += wait
	end
end

return Overdrive
