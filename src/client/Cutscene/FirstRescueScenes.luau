--[[
	FirstRescueScenes

	The script of The First Rescue, scene by scene. Each scene places everyone it
	needs when it starts, so any scene can be played on its own in Studio
	(CutsceneConfig.StartAt).

	The camera moves come from CutsceneConfig.Scenes; this file is the action.
	Times here go through director:T / director:Wait, so they stay in step with
	the shots at any ReviewSpeed.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CutsceneConfig = require(ReplicatedStorage.Shared.Configs.CutsceneConfig)
local JuiceDirector = require(ReplicatedStorage.Shared.Combat.Juice.JuiceDirector)
local CutsceneActors = require(script.Parent.CutsceneActors)
local CutsceneEffects = require(script.Parent.CutsceneEffects)
local FirstRescueGiant = require(script.Parent.FirstRescueGiant)
local FirstRescueSet = require(script.Parent.FirstRescueSet)

local Scenes = CutsceneConfig.Scenes
local Props = CutsceneConfig.Props
local Timing = CutsceneConfig.Timing
local Origin = CutsceneConfig.Stage.Origin
local Crash = CutsceneConfig.Stage.CrashOrigin

local Offstage = CFrame.new(0, -500, 0)

local function P(x: number, z: number): Vector3
	return Origin + Vector3.new(x, 0, z)
end

local function C(x: number, z: number): Vector3
	return Crash + Vector3.new(x, 0, z)
end

local function placeGuards(set, positions, look: Vector3?)
	for index, guard in set.Guards do
		local position = positions[index]
		CutsceneActors.Place(guard.Model, P(position.X, position.Y), look or P(0, 0))
	end
end

local function chest(model: Model): Vector3
	return model:GetPivot().Position + Vector3.new(0, 0.6, 0)
end

local function muzzleOf(weapon: Model): Vector3
	local muzzle = weapon:FindFirstChild("Muzzle", true)
	return if muzzle then muzzle.WorldPosition else weapon:GetPivot().Position
end

local function clearProp(set, name: string)
	if set[name] then
		set[name]:Destroy()
		set[name] = nil
	end
end

local function holdPistol(director, set)
	if not set.PistolModel then
		set.PistolModel = CutsceneActors.Hold(director, set.Hero, Props.Pistol.Weapon, Props.Pistol.Scale)
	end
end

local function holdMinigun(director, set)
	if not set.MinigunModel then
		set.MinigunModel = CutsceneActors.Hold(director, set.Hero, Props.Minigun.Weapon, Props.Minigun.Scale)
	end
end

local function spinBarrels(director, weapon: Model, speed: number)
	local weld = weapon:FindFirstChild("BarrelsWeld", true)
	if not weld then
		return
	end
	local rest = weld.C0
	local angle = 0
	return director:Spawn(function()
		while true do
			angle += RunService.Heartbeat:Wait() * speed
			weld.C0 = rest * CFrame.Angles(0, angle, 0)
		end
	end)
end

local function setHeroAside(set)
	CutsceneActors.Pose(set.Hero, "Stand", 0)
	set.Hero.Model:PivotTo(Offstage)
end

------------------------------------------------------------------------
-- Scene 1: The Problem
------------------------------------------------------------------------
local function problem(director, set)
	local shots = Scenes.Problem.Shots
	setHeroAside(set)
	local groans = FirstRescueSet.StartGroans(director)

	director:PlayShot(shots.Wide)
	director:PlaySound("AnimalWhine")
	director:PlayShot(shots.ZoomToCage)

	local stopCrying = FirstRescueSet.StartCrying(director, set)
	FirstRescueSet.SetCloseUpBars(set, true)
	director:PlayShot(shots.CloseUp)
	FirstRescueSet.SetCloseUpBars(set, false)
	director:PlayShot(shots.RevealGuards)

	stopCrying()
	director:StopSound("AnimalWhine")
	task.cancel(groans)
end

------------------------------------------------------------------------
-- Scene 2: The Hero Arrives
------------------------------------------------------------------------
local function hero(director, set)
	local shots = Scenes.Hero.Shots
	local actor = set.Hero
	placeGuards(set, CutsceneConfig.Cast.Guards2D)
	CutsceneActors.Pose(actor, "Stand", 0)
	CutsceneActors.PlaceHero(actor, P(0, 46), P(0, 0))

	director:StartShot(shots.WalksIn)
	CutsceneActors.WalkTo(actor, P(0, 31), 15 / shots.WalksIn.Duration)
	director:FinishShot()

	director:StartShot(shots.Notices)
	director:PlaySound("AnimalWhine")
	director:FinishShot()
	director:StopSound("AnimalWhine")

	director:StartShot(shots.DrawsPistol)
	director:Wait(0.35)
	holdPistol(director, set)
	CutsceneActors.Pose(actor, "AimPistol", director:T(0.25))
	director:FinishShot()

	director:StartShot(shots.Marches)
	director:Spawn(function()
		CutsceneActors.WalkTo(actor, P(0, 22), 9 / shots.Marches.Duration)
	end)
	director:Spawn(function()
		director:Wait(0.3)
		director:PlaySound("ZombieGrowl")
		for _, guard in set.Guards do
			director:Spawn(function()
				CutsceneActors.TurnTo(guard, P(0, 22), director:T(0.3))
			end)
		end
		director:Wait(0.35)
		set.Guards[1].WalkSpeed = 1.8
		CutsceneActors.WalkTo(set.Guards[1], P(0, 15), CutsceneConfig.Hero.RunSpeed)
		set.Guards[1].WalkSpeed = CutsceneConfig.Cast.Zombie.WalkAnimationSpeed
	end)
	director:FinishShot()
end

------------------------------------------------------------------------
-- Scene 3: The Humiliation
------------------------------------------------------------------------
local function firePistol(director, set, showDamage: boolean, count: number)
	local target = set.Guards[1]
	for _ = 1, count do
		local weapon = set.PistolModel
		if not weapon then
			return
		end
		local from = muzzleOf(weapon)
		local hit = chest(target.Model) + Vector3.new(0, 0.8, 0)
		CutsceneEffects.Tracer(director, set.Folder, from, hit, Props.Tracer)
		CutsceneEffects.Flash(director, set.Folder, from, 0.4)
		director:PlaySound("WeakShot")
		director:Spawn(function()
			task.wait(Props.Tracer.Seconds)
			CutsceneEffects.Sparks(director, set.Folder, hit, 6)
			if showDamage then
				CutsceneEffects.FloatText(director, set.Folder, hit + Vector3.new(0, 1.2, 0), Props.DamageText)
			end
		end)
		director:Wait(Timing.Pistol.Gap)
	end
end

local function humiliation(director, set)
	local shots = Scenes.Humiliation.Shots
	local actor = set.Hero
	CutsceneActors.Pose(actor, "AimPistol", 0)
	CutsceneActors.PlaceHero(actor, P(0, 22), P(0, 0))
	holdPistol(director, set)
	placeGuards(set, { Vector2.new(0, 15), Vector2.new(10, 10), Vector2.new(-10, 10) }, P(0, 22))

	director:StartShot(shots.Shoots)
	firePistol(director, set, false, Timing.Pistol.Shots)
	director:FinishShot()

	director:StartShot(shots.NoDamage)
	firePistol(director, set, true, Timing.Pistol.Shots)
	director:FinishShot()

	-- Closing in from wider than the shot shows.
	placeGuards(set, { Vector2.new(0, 15), Vector2.new(10, 31), Vector2.new(-10, 31) }, P(0, 22))
	director:StartShot(shots.Surrounded)
	director:PlaySound("ZombieGrowl")
	local ring = { Vector2.new(0, 17.5), Vector2.new(4, 25), Vector2.new(-4, 25) }
	for index, guard in set.Guards do
		local spot = ring[index]
		director:Spawn(function()
			CutsceneActors.WalkTo(guard, P(spot.X, spot.Y), 9)
		end)
	end
	director:FinishShot()
	placeGuards(set, ring, P(0, 22))

	director:StartShot(shots.Punched)
	if set.Guards[1].Attack then
		set.Guards[1].Attack:Play(0.05, 1, 1 / director:T(1))
	end
	director:Wait(0.4)
	director:PlaySound("CartoonPunch")
	JuiceDirector.Shake(Timing.Shake.Punch)
	CutsceneEffects.Flash(director, set.Folder, chest(actor.Model), 2.4, Color3.new(1, 1, 1))
	CutsceneEffects.Sparks(director, set.Folder, chest(actor.Model), 18)
	CutsceneActors.Pose(actor, "Flail", director:T(0.12))
	local landing = CutsceneActors.HeroPivot(actor, P(30, 16), P(0, 16), 2.2, 90)
	director:Spawn(function()
		CutsceneActors.Launch(actor.Model, CFrame.new(P(16, 19) + Vector3.new(0, 16, 0)), 6, director:T(0.9), Timing.Flight.Spin)
	end)
	director:FinishShot()

	-- Landing, and the tiny pistol going its own way.
	actor.Model:PivotTo(CFrame.new(P(24, 18) + Vector3.new(0, 11, 0)))
	CutsceneActors.Pose(actor, "Sprawl", 0)
	local pistol = set.PistolModel
	if pistol then
		CutsceneActors.Release(pistol, set.Folder)
		set.PistolModel = nil
	end

	director:StartShot(shots.Lands)
	director:Spawn(function()
		CutsceneActors.Launch(actor.Model, landing, 2, director:T(0.3))
		director:PlaySound("Crash")
		JuiceDirector.Shake(Timing.Shake.Punch)
		CutsceneEffects.Dust(director, set.Folder, P(30, 16) + Vector3.new(0, 1, 0), 18, 2)
	end)
	if pistol then
		director:Spawn(function()
			pistol:PivotTo(CFrame.new(P(29, 16) + Vector3.new(0, 4, 0)))
			CutsceneActors.Launch(pistol, CFrame.new(P(26, 20) + Vector3.new(0, 0.4, 0)), 4, director:T(0.7), Vector3.new(14, 4, 8))
		end)
	end
	director:FinishShot()

	CutsceneActors.Pose(actor, "SitCry", 0)
	CutsceneActors.PlaceHero(actor, P(30, 16), P(0, 16), CutsceneConfig.Hero.SitDrop)
	director:StartShot(shots.Cries)
	director:PlaySound("SadTrombone")
	local stopTears = FirstRescueSet.AddHeroTears(director, set)
	director:FinishShot()
	stopTears()
	if pistol then
		pistol:Destroy()
	end
end

------------------------------------------------------------------------
-- Scene 4: The Upgrade
------------------------------------------------------------------------
local function buildDisplayGun(director, set)
	local config = Props.Minigun
	local gun = CutsceneActors.Spawn(director, ReplicatedStorage.Shared.Assets.Weapons[config.Weapon], set.Folder, config.Scale, true)
	set.DisplayGun = gun

	local base = Origin + config.Display
	gun:PivotTo(CFrame.new(base))
	local root = gun.PrimaryPart

	local light = Instance.new("PointLight")
	light.Color = config.SparkleColor
	light.Brightness = config.GlowBrightness
	light.Range = config.GlowRange
	light.Parent = root

	local attachment = Instance.new("Attachment")
	attachment.Parent = root
	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Texture = Props.HeartTexture
	sparkles.Color = ColorSequence.new(config.SparkleColor)
	sparkles.Rate = config.SparkleRate
	sparkles.Size = NumberSequence.new(0.5, 0)
	sparkles.Speed = NumberRange.new(1, 2.5)
	sparkles.Lifetime = NumberRange.new(0.6, 1.1)
	sparkles.SpreadAngle = Vector2.new(180, 180)
	sparkles.LightEmission = 1
	sparkles.Parent = attachment

	local angle = 0
	director:Spawn(function()
		while gun.Parent do
			angle += RunService.Heartbeat:Wait() * config.DisplaySpin
			gun:PivotTo(CFrame.new(base) * CFrame.Angles(0, angle, 0) * CFrame.Angles(0, 0, math.rad(90)))
		end
	end)
end

local function upgrade(director, set)
	local shots = Scenes.Upgrade.Shots
	local actor = set.Hero
	set.StopWanderers()
	for _, wanderer in set.Wanderers do
		wanderer.Model:PivotTo(Offstage)
	end

	buildDisplayGun(director, set)
	holdPistol(director, set)
	CutsceneActors.Pose(actor, "Stand", 0)
	CutsceneActors.PlaceHero(actor, P(40.5, 6), Origin + Props.Minigun.Display)

	director:StartShot(shots.BigGun)
	director:PlaySound("Sparkle")
	director:FinishShot()

	local stall = Origin + Props.Minigun.Display
	local atStall = P(50.5, -6)
	director:StartShot(shots.WalksToStall)
	CutsceneActors.WalkTo(actor, atStall, (atStall - P(40.5, 6)).Magnitude / shots.WalksToStall.Duration)
	director:FinishShot()

	CutsceneActors.PlaceHero(actor, atStall, stall)
	CutsceneActors.Pose(actor, "PistolUp", 0)
	director:PlayShot(shots.LooksAtPistol)

	director:StartShot(shots.LooksAtBigGun)
	CutsceneActors.Pose(actor, "LooksAtBigGun", director:T(0.25))
	director:FinishShot()

	CutsceneActors.Pose(actor, "Stand", 0)
	director:StartShot(shots.Buys)
	director:Wait(0.45)
	director:PlaySound("CashRegister")
	CutsceneEffects.Flash(director, set.Folder, stall, 6, Props.Minigun.SparkleColor)
	clearProp(set, "DisplayGun")
	clearProp(set, "PistolModel")
	holdMinigun(director, set)
	CutsceneActors.Pose(actor, "Minigun", director:T(0.15))
	director:FinishShot()
end

------------------------------------------------------------------------
-- Scene 5: The Revenge
------------------------------------------------------------------------
-- Pours fire into one zombie for `seconds`, sparks landing with each bullet.
local function fireAt(director, set, guard, seconds: number)
	local weapon = set.MinigunModel
	if not weapon then
		return
	end
	local config = Timing.Massacre
	local deadline = os.clock() + director:T(seconds)
	while os.clock() < deadline do
		local from = muzzleOf(weapon)
		local hit = chest(guard.Model)
		CutsceneEffects.Tracer(director, set.Folder, from, hit, Props.MinigunBullet, config.TracerStretch)
		CutsceneEffects.Flash(director, set.Folder, from, 1.4, Props.Minigun.SparkleColor)
		director:Spawn(function()
			task.wait(Props.MinigunBullet.Seconds * config.TracerStretch)
			CutsceneEffects.Sparks(director, set.Folder, hit, 4)
		end)
		director:Wait(config.FireRate)
	end
end

local function hitReaction(director, set, guard, flashSize: number)
	-- Dead: no more idling, which also keeps its limbs out of the ground.
	for _, track in { guard.Idle, guard.Walk, guard.Attack } do
		track:Stop(0)
	end
	-- Stopping leaves the limbs frozen mid-stride, poking into the ground; straighten
	-- them once the Animator has finished its last update.
	director:Spawn(function()
		RunService.Heartbeat:Wait()
		for _, joint in guard.Model:GetDescendants() do
			if joint:IsA("Motor6D") then
				joint.Transform = CFrame.identity
			end
		end
	end)
	director:PlaySound("Blast")
	CutsceneEffects.Flash(director, set.Folder, chest(guard.Model), flashSize)
	CutsceneEffects.Sparks(director, set.Folder, chest(guard.Model), 24)
end

-- Where a zombie's pivot goes to lie flat on its back on the ground.
local function lyingPivot(x: number, z: number, look: Vector3): CFrame
	local position = P(x, z) + Vector3.new(0, CutsceneConfig.Cast.Zombie.LyingHeight, 0)
	return CFrame.lookAt(position, Vector3.new(look.X, position.Y, look.Z)) * CFrame.Angles(math.rad(90), 0, 0)
end

local function revenge(director, set)
	local shots = Scenes.Revenge.Shots
	local actor = set.Hero
	clearProp(set, "PistolModel")
	clearProp(set, "DisplayGun")
	holdMinigun(director, set)
	CutsceneActors.Pose(actor, "Minigun", 0)
	CutsceneActors.PlaceHero(actor, P(34, 16), P(0, 16))
	placeGuards(set, CutsceneConfig.Cast.RevengeGuards)

	director:StartShot(shots.WalksBack)
	CutsceneActors.WalkTo(actor, P(20, 16), 14 / shots.WalksBack.Duration)
	director:FinishShot()

	CutsceneActors.PlaceHero(actor, P(20, 16), P(0, 16))
	director:StartShot(shots.Cocks)
	director:PlaySound("MinigunWindup")
	local barrelSpin = spinBarrels(director, set.MinigunModel, 14)
	director:FinishShot()

	director:StartShot(shots.ZombiesTurn)
	director:Wait(0.3)
	director:PlaySound("ZombieGrowl")
	for _, guard in set.Guards do
		director:Spawn(function()
			CutsceneActors.TurnTo(guard, P(20, 16), director:T(0.5))
		end)
	end
	director:FinishShot()

	-- All in one shot: each zombie goes down the moment the bullets reach it.
	local config = Timing.Massacre
	local heroSpot = P(20, 16)
	local flyer, knocked, last = set.Guards[2], set.Guards[1], set.Guards[3]

	director:StartShot(shots.Massacre)
	director:PlaySound("MinigunFire")

	fireAt(director, set, flyer, config.FlyerFire)
	hitReaction(director, set, flyer, 5)
	director:Spawn(function()
		local spec = config.Flyer
		CutsceneActors.Launch(flyer.Model, lyingPivot(spec.Target.X, spec.Target.Y, heroSpot), spec.Height, director:T(spec.Seconds), Vector3.new(11, 3, 7))
	end)

	fireAt(director, set, knocked, config.KnockedFire)
	hitReaction(director, set, knocked, 4)
	director:Spawn(function()
		local spec = config.Knocked
		CutsceneActors.Launch(knocked.Model, lyingPivot(spec.Target.X, spec.Target.Y, heroSpot), spec.Height, director:T(spec.Seconds))
		CutsceneEffects.Dust(director, set.Folder, P(spec.Target.X, spec.Target.Y) + Vector3.new(0, 1, 0), 12, 1.6)
	end)

	fireAt(director, set, last, config.LastFire)
	director:StopSound("MinigunFire")
	if barrelSpin then
		task.cancel(barrelSpin)
	end
	hitReaction(director, set, last, 4)
	director:PlaySound("ZombieGrowl")

	local start = last.Model:GetPivot()
	local spot = start.Position
	local lying = lyingPivot(spot.X - Origin.X, spot.Z - Origin.Z, heroSpot)
	local elapsed, seconds = 0, director:T(config.FallSeconds)
	while elapsed < seconds do
		elapsed += RunService.Heartbeat:Wait()
		local alpha = math.min(elapsed / seconds, 1)
		last.Model:PivotTo(start:Lerp(lying, alpha * alpha))
	end
	director:PlaySound("Crash")
	CutsceneEffects.Dust(director, set.Folder, Vector3.new(spot.X, Origin.Y + 1, spot.Z), 16, 2)
	director:FinishShot()
end

------------------------------------------------------------------------
-- Scene 6: The Rescue
------------------------------------------------------------------------
local function rescue(director, set)
	local shots = Scenes.Rescue.Shots
	local actor = set.Hero
	for _, guard in set.Guards do
		guard.Model:PivotTo(Offstage)
	end
	holdMinigun(director, set)
	CutsceneActors.Holster(actor, set.MinigunModel, Props.Minigun.BackOffset)
	CutsceneActors.Pose(actor, "Stand", 0)
	CutsceneActors.PlaceHero(actor, P(0, 18), P(0, 0))

	director:StartShot(shots.Approaches)
	director:Spawn(function()
		CutsceneActors.WalkTo(actor, P(0, 5.2), 12.8 / shots.Approaches.Duration)
	end)
	director:FinishShot()

	CutsceneActors.PlaceHero(actor, P(0, 5.2), P(0, 0))
	CutsceneActors.Pose(actor, "Crouch", 0)
	director:StartShot(shots.Unlocks)
	director:Wait(0.45)
	director:PlaySound("Latch")
	FirstRescueSet.OpenCage(director, set, director:T(0.4))
	director:FinishShot()

	-- Stepped back, so there's room for the panda to come out of the cage.
	CutsceneActors.PlaceHero(actor, P(0, 9.2), P(0, 0))
	CutsceneActors.Pose(actor, "Carry", 0)
	director:StartShot(shots.PandaJumps)
	director:Wait(0.15)
	director:PlaySound("HappyPop")
	FirstRescueSet.JumpIntoArms(director, set)
	director:FinishShot()

	CutsceneActors.Pose(actor, "CarryHappy", 0)
	CutsceneActors.PlaceHero(actor, P(0, 9.2), P(0, 60)) -- turned to face the camera
	director:StartShot(shots.Smiles)
	CutsceneEffects.Hearts(director, set.Folder, set.Panda:GetPivot().Position + Vector3.new(0, 2, 0), 16)
	director:FinishShot()
end

------------------------------------------------------------------------
-- Scene 7: The Giant
------------------------------------------------------------------------
local function giant(director, set)
	local shots = Scenes.Giant.Shots
	local actor = set.Hero
	for _, guard in set.Guards do
		guard.Model:PivotTo(Offstage)
	end
	holdMinigun(director, set)
	CutsceneActors.Holster(actor, set.MinigunModel, Props.Minigun.BackOffset)
	CutsceneActors.Pose(actor, "Carry", 0)
	CutsceneActors.PlaceHero(actor, P(0, 6), P(0, 60))
	FirstRescueSet.EnsureCarried(director, set)
	FirstRescueSet.HideCage(set)

	local boss = FirstRescueGiant.new(director, set.Folder, Origin)
	boss:SetVisible(false)

	director:StartShot(shots.Shadow)
	director:PlaySound("GiantStomp")
	director:PlaySound("AnimalWhine")
	local shadow = CutsceneEffects.GiantShadow(
		director,
		set.Folder,
		Origin,
		CutsceneConfig.Giant.Position,
		boss:ShadowPieces(Props.Shadow.ExcludeParts),
		director:T(shots.Shadow.Duration)
	)
	local darken = CutsceneEffects.Darken(director, Timing.Darken, director:T(Timing.Darken.Seconds))
	director:Spawn(function()
		CutsceneActors.WalkTo(actor, P(0, 24), 18 / 2.2)
	end)
	director:FinishShot()

	CutsceneActors.PlaceHero(actor, P(0, 24), P(0, 60))
	director:StartShot(shots.TurnsAround)
	CutsceneActors.Pose(actor, "CarryLookDown", director:T(0.3))
	director:Wait(0.7)
	CutsceneActors.TurnTo(actor, P(0, 0), director:T(0.9))
	director:FinishShot()

	-- The giant itself is in shot from here, casting its own real shadow.
	for _, part in shadow do
		part:Destroy()
	end
	boss:SetVisible(true)
	director:StartShot(shots.TiltUp)
	director:PlaySound("GiantStomp")
	CutsceneActors.Pose(actor, "Terrified", 0)
	director:FinishShot()

	director:PlayShot(shots.GlowingEyes)

	director:PlayShot(shots.Terrified)

	director:StopSound("AnimalWhine")
	director:StartShot(shots.ShieldsPanda)
	CutsceneActors.Pose(actor, "PutsDown", director:T(0.15))
	FirstRescueSet.PutDownAndHide(director, set)
	director:Wait(0.4)
	CutsceneActors.Pose(actor, "Shield", director:T(0.25))
	director:FinishShot()

	director:StartShot(shots.Smirks)
	boss:Smirk(director:T(0.6))
	director:FinishShot()

	-- The kick: the hero heads for Green Fields, the panda and the gun go their
	-- own ways, all from the moment the foot lands.
	local weapon = set.MinigunModel
	director:StartShot(shots.Kick)
	director:Spawn(function()
		local giantConfig = CutsceneConfig.Giant
		boss:Kick(director:T(giantConfig.KickWindupTime), director:T(giantConfig.KickSwingTime), function()
			director:PlaySound("GiantPunch")
			JuiceDirector.Shake(Timing.Shake.GiantKick)
			CutsceneEffects.Flash(director, set.Folder, chest(actor.Model), 14, Color3.new(1, 1, 1))
			CutsceneActors.Pose(actor, "Flail", 0)
			director.FollowPart = actor.Model.PrimaryPart

			local flight = Timing.Flight
			local kickLeft = director:T(shots.Kick.Duration) - (os.clock() - director.ShotStartedAt)
			director:Spawn(function()
				CutsceneActors.Launch(actor.Model, CFrame.new(Crash + Vector3.new(0, 90, 0)), flight.Height, kickLeft + director:T(shots.Flying.Duration), flight.Spin)
			end)
			director:Spawn(function()
				CutsceneActors.Launch(set.Panda, CFrame.new(Origin + flight.Panda.Target), flight.Panda.Height, director:T(flight.Panda.Seconds), flight.Panda.Spin)
			end)
			if weapon then
				CutsceneActors.Release(weapon, set.Folder)
				set.MinigunModel = nil
				director:Spawn(function()
					CutsceneActors.Launch(weapon, CFrame.new(Origin + flight.Gun.Target), flight.Gun.Height, director:T(flight.Gun.Seconds), flight.Gun.Spin)
				end)
			end
		end)
	end)
	director:FinishShot()

	darken:Destroy()
	director:StartShot(shots.Flying)
	director:PlaySound("Whoosh")
	director:PlaySound("FallWhistle")
	director:FinishShot()
	if weapon then
		weapon:Destroy()
	end
end

------------------------------------------------------------------------
-- Scene 8: Back to Zero
------------------------------------------------------------------------
local function backToZero(director, set)
	local shots = Scenes.BackToZero.Shots
	local actor = set.Hero
	FirstRescueSet.PrepareCrash(director, set)
	CutsceneActors.Pose(actor, "Sprawl", 0)
	actor.Model:PivotTo(CFrame.new(C(0, 0) + Vector3.new(0, 70, 0)))
	set.Panda:PivotTo(Offstage) -- it flew off somewhere else

	director:StartShot(shots.Crash)
	director:PlaySound("FallWhistle")
	local landing = CutsceneActors.HeroPivot(actor, C(0, 0), C(0, 40), 2.2, 90)
	CutsceneActors.Launch(actor.Model, landing, 0, director:T(0.6), Vector3.new(4, 1, 3))
	director:PlaySound("Crash")
	JuiceDirector.Shake(Timing.Shake.Crash)
	CutsceneEffects.Dust(director, set.Folder, C(0, 0) + Vector3.new(0, 1, 0), 40, 6)
	director:SetDust(Timing.DustPeak, director:T(Timing.DustFadeIn))
	director:Wait(Timing.DustFadeIn + Timing.DustHold)
	director:SetDust(1, director:T(Timing.DustFadeOut))
	director:FinishShot()

	director:PlayShot(shots.ZoomIn)

	CutsceneActors.Pose(actor, "SitDazed", 0)
	CutsceneActors.PlaceHero(actor, C(0, 0), C(0, 40), CutsceneConfig.Hero.SitDrop)
	director:StartShot(shots.WakesUp)
	director:Wait(0.45)
	CutsceneActors.Pose(actor, "LookLeft", director:T(0.25))
	director:Wait(0.5)
	CutsceneActors.Pose(actor, "LookRight", director:T(0.25))
	director:FinishShot()
end

local FirstRescueScenes = {}

FirstRescueScenes.Order = {
	{ Name = "Problem", Play = problem },
	{ Name = "Hero", Play = hero },
	{ Name = "Humiliation", Play = humiliation },
	{ Name = "Upgrade", Play = upgrade },
	{ Name = "Revenge", Play = revenge },
	{ Name = "Rescue", Play = rescue },
	{ Name = "Giant", Play = giant },
	{ Name = "BackToZero", Play = backToZero },
}

return FirstRescueScenes
