--[[
	WeaponController

	Runs the local player's attack cycle. Two drivers feed it:
	  - auto: whenever the Targeter finds an enemy in range, swing at it, while
	    auto-shoot is on (AutoShoot; the HUD's ON/OFF button). Off, the nearest
	    enemy only aims a press
	  - manual: while the attack input is held (left mouse or R2), swing
	    even with nothing in range
	Both share one cooldown, so manual input never adds damage; it only lets
	the weapon swing when there's nothing to auto-target.

	Guns (a fire mode with AimsAtClick) aim by hand: while the left mouse is
	held, or just after a tap on the screen, the character turns toward that
	point and shoots at it, ahead of any auto-target. R2 shoots
	where the character faces. A gun with SpinUpTime spins that
	long before its first shot (the Spin event) and keeps spinning while it
	keeps firing.

	A shot is aimed when it leaves the gun, not when the trigger is pulled:
	the aim taken at the press only turns the character, and after HitTime
	(the Plasma Cannon's charge) it's read again: where the mouse or the
	crosshair is by then, or a target that's still alive (finalAim).

	In first person (FirstPersonView) the camera turns the character, so
	nothing here does, and every press of a gun aims at the crosshair.

	One attack, in order:
	  hooks allow it -> pick the chain step -> face the target
	  -> Swing event + that step's swing animation
	  -> after HitTime: ModifyIntent hooks -> Fired -> the FireMode finds what
	  it touched (a gun's projectiles over the next frames) -> ContextRouter
	  applies the hits -> hit events for juice
	  -> SwingEnd after the follow-through

	Attack timing comes from the weapon config, never from animation events,
	so the server can hold the client to the same numbers. On a chain weapon
	every stat is read for the swing's step.

	The weapon model itself is welded into the hand by WeaponService; this
	builds a WeaponInstance around it whenever one appears on the character.
	While any Tool is held the weapon is hidden, its EquipAnimation stops and
	nothing here fires.

	Special attacks (SpecialAttackController) fire through here too, so
	their hits reach the same contexts and juice:
	  - FireStrike lands one of the special's strikes now (AttackConfig),
	    with its own seq
	  - SetOverride makes every ordinary attack a strike until a time
	    (Overdrive: faster fire)
	  - SetBusy stops ordinary attacks and the facing while a special plays
	    out and moves the character itself
	A strike's hits shove or pull enemies by the strike's config (Knock).
]]

--//Services
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

--//Configs
local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)

--//Packages
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

--//Combat
local Combat = ReplicatedStorage.Shared.Combat
local IntroGate = require(script.Parent.Parent.UI.IntroGate)
local AttackConfig = require(Combat.AttackConfig)
local CombatCutscene = require(Combat.CombatCutscene)
local ContextRouter = require(Combat.ContextRouter)
local JuiceDirector = require(Combat.Juice.JuiceDirector)
local Knock = require(Combat.Knock)
local Stun = require(Combat.Stun)
local Trap = require(Combat.Trap)
local Targeter = require(Combat.Targeter)
local WeaponInstance = require(Combat.WeaponInstance)
local WeaponStats = require(Combat.WeaponStats)

--//Controllers
local AnimationController = require(script.Parent.Parent.Animation.AnimationController)
local AutoShoot = require(script.Parent.AutoShoot)
local FirstPersonView = require(script.Parent.FirstPersonView)
local SoundController = require(script.Parent.Parent.Sound.SoundController)

local localPlayer = Players.LocalPlayer

local WEAPON_ID_ATTRIBUTE = "WeaponId"
local ATTACK_ACTION = CombatConfig.ATTACK_ACTION
local AIM_RAY = CombatConfig.AIM_RAY
local FLAT = Vector3.new(1, 0, 1)

local FireModes = {}
for _, module in Combat.FireModes:GetChildren() do
	FireModes[module.Name] = require(module)
end

local WeaponController = {}

local character: Model? = nil
local rootPart: BasePart? = nil
local humanoid: Humanoid? = nil
local weapon = nil -- WeaponInstance
local swingTrack: AnimationTrack? = nil
local swingSpeed = 1 -- what swingTrack plays at, to resume to after a hit-stop
local equipTrack: AnimationTrack? = nil

local nextFireAt = 0
local seq = 0
local currentTarget = nil
-- R2 and the left mouse button. A press that
-- starts while a Tool is in hand (placing an animal on the base) never sets
-- these, so it doesn't turn into an attack once the Tool is gone.
local manualHeld = false
local mouseHeld = false
-- Whether the latest touch started with a Tool in hand; its tap is then the
-- Tool's, not an aim.
local touchBeganWithTool = false
-- Where the last screen tap aimed, and until when it holds the trigger.
local tapPoint: Vector3? = nil
local tapUntil = 0

-- What the character is turned toward: a target, or a point a gun aims at.
local facingTarget = nil
local facingPoint: Vector3? = nil
local facingUntil = 0

-- How a shot was aimed by hand: at the mouse, at the middle of the screen
-- (first person) or at the last tap. Read again when the shot leaves the gun.
type AimSource = "Mouse" | "Crosshair" | "Tap"

-- A gun with SpinUpTime: whether it's spinning, when it may first shoot, and
-- when it last wanted to.
local spinning = false
local spinReadyAt = 0
local lastWantedAt = 0

-- A special attack's strike every ordinary attack becomes until Until
-- (os.clock), on the weapon it was set for (SetOverride).
type Override = { WeaponId: string, Strike: string, Config: any, Until: number }
local override: Override? = nil
-- Keys of the special attacks holding ordinary attacks off (SetBusy).
local busyKeys: { [string]: true } = {}
-- When the weapon in hand appeared (os.clock), for EquippedFor.
local equippedAt = 0

local aimParams = RaycastParams.new()
aimParams.FilterType = Enum.RaycastFilterType.Exclude
-- Past invisible trigger and zone parts.
aimParams.RespectCanCollide = true

------------------------------------------------------------------------
-- The attack cycle
------------------------------------------------------------------------

local function toolInHand(): boolean
	return character ~= nil and character:FindFirstChildOfClass("Tool") ~= nil
end

local function canUseWeapon(): boolean
	return weapon ~= nil
		and humanoid ~= nil
		and humanoid.Health > 0
		-- Stunned (Shared.Combat.Stun): thrown, pulled or grabbed.
		and not Stun.IsStunned()
		-- Locked in a cage (Shared.Combat.Trap).
		and not Trap.IsTrapped()
		and rootPart ~= nil
		and character ~= nil
		and not toolInHand()
end

local function isBusy(): boolean
	return next(busyKeys) ~= nil
end

-- The config an ordinary attack starting at `now` runs on: the override's
-- strike while it lasts, else the weapon's.
local function activeConfig(now: number): any
	if override and weapon and override.WeaponId == weapon.Id and now < override.Until then
		return override.Config
	end
	return weapon.Config
end

-- A strike's hit moves the enemy by the strike's own config, as the server
-- will (the Knockback juice leaves these alone).
local function predictStrikeKnock(config, hit)
	hit.AttackConfig = config
	if not hit.Target.Push or not rootPart then
		return
	end
	local knock = Knock.Of(config, hit.Target:GetPosition(), hit.Blast or rootPart.Position, hit.Count)
	if knock then
		hit.Target:Push(knock)
	end
end

-- Hit events for the juice. Landed fires once per attack, on the first hits a
-- gun's projectiles bring in.
local function deliver(attackWeapon, attack, intent, hits: { any })
	for _, hit in hits do
		if attack.Config and attack.Config.Strike then
			predictStrikeKnock(attack.Config, hit)
		end
		attackWeapon.Events.HitPredicted:Fire(hit)
		if hit.Confirmed then
			attackWeapon.Events.HitConfirmed:Fire(hit)
		else
			hit.OnConfirmed = function()
				attackWeapon.Events.HitConfirmed:Fire(hit)
			end
		end
		if hit.Killed then
			attackWeapon.Events.Kill:Fire(hit)
		end
	end
	if #hits > 0 and not attack.Landed then
		attack.Landed = true
		attackWeapon.Events.Landed:Fire(hits, intent)
	end
end

local function muzzleOf(attackWeapon): Vector3
	local muzzle = attackWeapon.Model:FindFirstChild("Muzzle", true)
	if muzzle and muzzle:IsA("Attachment") then
		return muzzle.WorldPosition
	end
	return (rootPart :: BasePart).Position
end

-- Whether the camera sees through a part (Poppercam's rule), so the aim
-- should too.
local function seeThrough(part: BasePart): boolean
	return part.Transparency + part.LocalTransparencyModifier >= AIM_RAY.SEE_THROUGH_TRANSPARENCY
end

-- The world point under a ray from the camera, or far along it. It passes
-- through see-through parts (AIM_RAY): restarting just past one leaves the
-- new ray inside it, and a ray never hits the part it starts in.
local function worldPointAlong(ray: Ray): Vector3
	aimParams.FilterDescendantsInstances = { character :: Model }
	local direction = ray.Direction.Unit
	local origin = ray.Origin
	local farEnd = ray.Origin + direction * AIM_RAY.LENGTH
	for pass = 1, AIM_RAY.MAX_PASSES do
		local result = Workspace:Raycast(origin, farEnd - origin, aimParams)
		if not result then
			return farEnd
		end
		local part = result.Instance
		if pass == AIM_RAY.MAX_PASSES or not (part:IsA("BasePart") and seeThrough(part)) then
			return result.Position
		end
		origin = result.Position + direction * 0.01
	end
	return farEnd
end

-- The point a hand-aimed shot points at right now.
local function aimFrom(source: AimSource): Vector3?
	local camera = Workspace.CurrentCamera
	if source == "Tap" or not camera then
		return tapPoint
	end
	if source == "Crosshair" then
		local size = camera.ViewportSize
		return worldPointAlong(camera:ViewportPointToRay(size.X / 2, size.Y / 2))
	end
	local location = UserInputService:GetMouseLocation()
	return worldPointAlong(camera:ViewportPointToRay(location.X, location.Y))
end

-- Where a gun is aimed by hand right now, if it is, and how.
local function getAimPoint(now: number): (Vector3?, AimSource?)
	if not FireModes[weapon.Config.FireMode].AimsAtClick then
		return nil, nil
	end
	if mouseHeld then
		return aimFrom("Mouse"), "Mouse"
	end
	-- R2 shoots where the character faces; in first
	-- person that's the crosshair.
	if manualHeld and FirstPersonView.IsActive() then
		return aimFrom("Crosshair"), "Crosshair"
	end
	if tapPoint and now < tapUntil then
		return tapPoint, "Tap"
	end
	return nil, nil
end

-- Turns the character toward a target or a point until `untilTime`
-- (updateFacing does the turning). Not in first person, where the camera
-- turns it.
local function face(target, point: Vector3?, untilTime: number)
	if FirstPersonView.IsActive() or not humanoid then
		return
	end
	facingTarget = target
	facingPoint = point
	facingUntil = math.max(facingUntil, untilTime)
	humanoid.AutoRotate = false
end

-- What the shot is aimed at as it leaves the gun. A hand-aimed one reads its
-- aim again (the mouse may have moved through a charge); an auto-aimed one
-- keeps its target, or takes the one auto-target is on now if that one died.
-- The character turns to it for the follow-through.
local function finalAim(attack): (any, Vector3?)
	local untilTime = os.clock() + CombatConfig.SWING_FOLLOW_THROUGH
	if attack.AimSource then
		local aimPoint = aimFrom(attack.AimSource) or attack.AimPoint
		face(nil, aimPoint, untilTime)
		return nil, aimPoint
	end
	local target = attack.Target
	if target and not target.Alive then
		target = if currentTarget and currentTarget.Alive then currentTarget else nil
		if target then
			face(target, nil, untilTime)
		end
	end
	return target, nil
end

local function resolveAttack(attackWeapon, attack)
	-- The weapon was swapped or the character died during the wind-up.
	if weapon ~= attackWeapon or not rootPart then
		return
	end

	local config = attack.Config
	local target, aimPoint = finalAim(attack)
	local intent = {
		Seq = attack.Seq,
		WeaponId = attackWeapon.Id,
		ChainStep = attack.ChainStep,
		TargetId = target and target.Id,
		Strike = config.Strike,
	}
	attackWeapon:ModifyIntent(intent)
	attackWeapon.Events.Fired:Fire(intent)

	FireModes[config.FireMode].Fire({
		Weapon = attackWeapon,
		Config = config,
		Step = attack.ChainStep,
		Intent = intent,
		Root = rootPart.CFrame,
		Muzzle = muzzleOf(attackWeapon),
		Target = target,
		AimPoint = aimPoint,
		Report = function(contacts)
			deliver(attackWeapon, attack, intent, ContextRouter.ApplyHits(intent, contacts))
		end,
	})
end

local function tryFire(target, aimPoint: Vector3?, aimSource: AimSource?)
	local now = os.clock()
	if now < nextFireAt or IntroGate.IsActive() or CombatCutscene.IsActive() or not weapon:CanFire() then
		return
	end

	local config = activeConfig(now)
	-- A strike has no chain.
	local step = if config.Strike then 1 else weapon:AdvanceChain(now)
	local hitTime = WeaponStats.Get(config, "HitTime", step)
	nextFireAt = now + WeaponStats.Get(config, "Cooldown", step)
	seq += 1

	local attack = {
		Seq = seq,
		Config = config,
		Target = target,
		AimPoint = aimPoint,
		AimSource = aimSource,
		ChainStep = step,
	}
	local attackWeapon = weapon

	-- Faces what it was aimed at through the wind-up (a charge), even with the
	-- button let go; finalAim then turns it to where the shot really goes.
	face(target, if target then nil else aimPoint, now + hitTime + CombatConfig.SWING_FOLLOW_THROUGH)

	attackWeapon.Events.Swing:Fire(attack)
	local animation, speed =
		WeaponStats.AnimationOf(WeaponStats.Pick(config, "SwingAnimations", step, attackWeapon.PickMemory))
	if animation then
		-- Above the EquipAnimation (Action): at the same priority the two would
		-- blend half and half, and the swing would only play at half strength.
		swingSpeed = speed
		swingTrack =
			AnimationController.Play(character, animation, false, Enum.AnimationPriority.Action2, nil, nil, speed)
	end

	task.delay(hitTime, resolveAttack, attackWeapon, attack)
	task.delay(hitTime + CombatConfig.SWING_FOLLOW_THROUGH, function()
		attackWeapon.Events.SwingEnd:Fire(attack)
	end)
end

-- Turns the character toward what it's swinging at (or the point a gun aims
-- at) until the follow-through ends. AutoRotate is off meanwhile, or the
-- Humanoid would turn it back to the walking direction every frame.
local function updateFacing(dt: number)
	-- Stunned: a throw faces them at the hit and a pull at what pulls them. A
	-- busy special turns the character itself.
	if not humanoid or not rootPart or Stun.IsStunned() or isBusy() then
		return
	end
	local goal = nil
	if os.clock() < facingUntil and not FirstPersonView.IsActive() then
		if facingPoint then
			goal = facingPoint
		elseif facingTarget and facingTarget.Alive then
			goal = facingTarget:GetPosition()
		end
	end
	if not goal then
		if not humanoid.AutoRotate then
			humanoid.AutoRotate = true
		end
		facingTarget = nil
		facingPoint = nil
		facingUntil = 0
		return
	end

	local position = rootPart.Position
	local flat = (goal - position) * Vector3.new(1, 0, 1)
	if flat.Magnitude < 0.01 then
		return
	end
	local lookAt = CFrame.lookAt(position, position + flat)
	rootPart.CFrame = rootPart.CFrame:Lerp(lookAt, math.min(1, dt * CombatConfig.FACE_TURN_RATE))
end

-- What auto-target may pick from. In first person the camera turns the
-- character, so a target behind it would be swung at backwards (melee) or
-- shot back through the player (guns): only the ones inside
-- FIRST_PERSON.AUTO_TARGET_CONE of where the camera looks count.
local function autoTargetCandidates(): { any }
	local candidates = ContextRouter.GetTargets()
	local camera = Workspace.CurrentCamera
	if not FirstPersonView.IsActive() or not camera or not rootPart then
		return candidates
	end
	local look = camera.CFrame.LookVector * FLAT
	if look.Magnitude < 0.01 then
		return candidates
	end
	look = look.Unit
	local minDot = math.cos(math.rad(CombatConfig.FIRST_PERSON.AUTO_TARGET_CONE))
	local origin = (rootPart :: BasePart).Position
	local ahead = {}
	for _, candidate in candidates do
		local offset = (candidate:GetPosition() - origin) * FLAT
		-- Close enough to be in arm's reach counts at any angle.
		if offset.Magnitude <= (candidate.Radius or 0) + 1 or offset.Unit:Dot(look) >= minDot then
			table.insert(ahead, candidate)
		end
	end
	return ahead
end

-- Spins a gun with SpinUpTime up while it wants to fire, and down once it
-- hasn't for SPIN_DOWN_DELAY. Returns whether it may shoot.
local function updateSpin(wants: boolean, now: number): boolean
	local spinUpTime = activeConfig(now).SpinUpTime
	if not spinUpTime then
		return true
	end
	if wants then
		lastWantedAt = now
		if not spinning then
			spinning = true
			spinReadyAt = now + spinUpTime
			weapon.Events.Spin:Fire(true)
		end
		return now >= spinReadyAt
	end
	if spinning and now - lastWantedAt > CombatConfig.SPIN_DOWN_DELAY then
		spinning = false
		weapon.Events.Spin:Fire(false)
	end
	return false
end

local function stopSpin()
	if spinning then
		spinning = false
		if weapon then
			weapon.Events.Spin:Fire(false)
		end
	end
end

local function onHeartbeat(dt: number)
	updateFacing(dt)
	if not canUseWeapon() then
		currentTarget = nil
		stopSpin()
		return
	end

	local now = os.clock()
	-- The range of the swing that would start now, since a chain's steps can
	-- reach different distances.
	local config = activeConfig(now)
	local range = WeaponStats.Get(config, "Range", if config.Strike then 1 else weapon:PeekChainStep(now))
	currentTarget = Targeter.Pick(rootPart.Position, range, autoTargetCandidates(), currentTarget)
	-- A special is playing out: it does the attacking.
	if isBusy() then
		stopSpin()
		return
	end

	-- Aiming by hand beats auto-target, and keeps the character turned to the
	-- point between shots.
	local aimPoint, aimSource = getAimPoint(now)
	if aimPoint then
		face(nil, aimPoint, now + CombatConfig.SWING_FOLLOW_THROUGH)
	end
	local target = if aimPoint then nil else currentTarget

	-- With auto-shoot off a target only aims a press; it doesn't fire on its own.
	local pressed = manualHeld or mouseHeld
	local wants = aimPoint ~= nil or pressed or (target ~= nil and AutoShoot.IsOn())
	local ready = updateSpin(wants, now)
	if wants and ready then
		tryFire(target, aimPoint, aimSource)
	end
end

------------------------------------------------------------------------
-- Weapon lifecycle
------------------------------------------------------------------------

local function stopEquipAnimation()
	if equipTrack then
		equipTrack:Stop()
		equipTrack = nil
	end
end

-- The weapon's EquipAnimation plays while the weapon shows in the hand: on
-- equip, and again when a held Tool is put away. A Tool in hand stops it. A
-- held pose like KatanaIdle never ends on its own, and at Action priority it
-- would keep the arm down over the Tool's hold pose, so the Tool (an animal)
-- would point at the ground.
local function refreshEquipAnimation()
	local name = weapon and weapon.Config.EquipAnimation
	if name and character and character:FindFirstChildOfClass("Tool") == nil then
		if not equipTrack then
			-- Play can wait for the Animator; if the weapon changed, a Tool came
			-- out or another call already set a track meanwhile, this one is
			-- stale. keepEquipAnimation would replay a stale one for good.
			-- Looped, so a hold that moves (the Sword's breathing guard) keeps
			-- cycling; a one-keyframe hold just holds either way.
			local forWeapon, forCharacter = weapon, character
			local track = AnimationController.Play(character, name, true, Enum.AnimationPriority.Action)
			local stale = weapon ~= forWeapon
				or character ~= forCharacter
				or equipTrack ~= nil
				or (character ~= nil and character:FindFirstChildOfClass("Tool") ~= nil)
			if stale then
				if track and track ~= equipTrack then
					track:Stop()
				end
			else
				equipTrack = track
			end
		end
	else
		stopEquipAnimation()
	end
end

-- Restarts the hold pose if Roblox dropped it. A track started the moment a
-- respawned character appears (it arrives with the weapon already in hand)
-- can be dropped without Stopped firing, leaving the arm hanging until the
-- next equip. Runs every frame; it only plays a track already loaded, so it
-- never yields.
local function keepEquipAnimation()
	if
		equipTrack
		and not equipTrack.IsPlaying
		and humanoid
		and humanoid.Health > 0
		and character
		and character:FindFirstChildOfClass("Tool") == nil
	then
		equipTrack:Play()
	end
end

local function destroyWeapon()
	if weapon then
		weapon:Destroy()
		weapon = nil
	end
	stopEquipAnimation()
	currentTarget = nil
	facingTarget = nil
	facingPoint = nil
	spinning = false
end

local function buildWeapon(model: Model)
	destroyWeapon()
	equippedAt = os.clock()
	local weaponId = model:GetAttribute(WEAPON_ID_ATTRIBUTE)
	weapon = WeaponInstance.new(weaponId, model, character, true)
	nextFireAt = math.max(nextFireAt, os.clock() + CombatConfig.EQUIP_DELAY)
	refreshEquipAnimation()
end

local function onCharacterAdded(newCharacter: Model, characterTrove)
	character = newCharacter
	humanoid = newCharacter:WaitForChild("Humanoid") :: Humanoid
	rootPart = newCharacter:WaitForChild("HumanoidRootPart") :: BasePart

	local function onChildAdded(child: Instance)
		if child:IsA("Model") and child:GetAttribute(WEAPON_ID_ATTRIBUTE) then
			buildWeapon(child)
		elseif child:IsA("Tool") then
			refreshEquipAnimation()
		end
	end
	characterTrove:Connect(newCharacter.ChildAdded, onChildAdded)
	characterTrove:Connect(newCharacter.ChildRemoved, function(child)
		if weapon and child == weapon.Model then
			destroyWeapon()
		elseif child:IsA("Tool") then
			-- Deferred so swapping straight to another Tool sees the new one.
			task.defer(function()
				refreshEquipAnimation()
				-- The weapon is back in hand: it waits EQUIP_DELAY, like a fresh
				-- equip, rather than firing the instant it shows.
				if not toolInHand() then
					nextFireAt = math.max(nextFireAt, os.clock() + CombatConfig.EQUIP_DELAY)
				end
			end)
		end
	end)
	for _, child in newCharacter:GetChildren() do
		onChildAdded(child)
	end
end

------------------------------------------------------------------------
-- Input
------------------------------------------------------------------------

local function onAttackAction(_actionName, inputState: Enum.UserInputState)
	if inputState == Enum.UserInputState.Begin then
		manualHeld = not toolInHand()
	elseif inputState == Enum.UserInputState.End or inputState == Enum.UserInputState.Cancel then
		manualHeld = false
	end
	return Enum.ContextActionResult.Pass
end

local function bindInput()
	-- Left mouse goes through UserInputService rather than ContextActionService
	-- so clicks on UI (gameProcessed) never count as swings.
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if input.UserInputType == Enum.UserInputType.MouseButton1 and not gameProcessed then
			-- A press during the intro is "press to start", never a swing.
			mouseHeld = not toolInHand() and not IntroGate.IsActive()
		elseif input.UserInputType == Enum.UserInputType.Touch then
			touchBeganWithTool = toolInHand()
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			mouseHeld = false
		end
	end)
	-- A tap on the world (not on UI, not a camera drag) aims a gun there and
	-- fires it. Melee ignores taps (touch always auto-shoots).
	UserInputService.TouchTap:Connect(function(positions, gameProcessed)
		local camera = Workspace.CurrentCamera
		if gameProcessed or touchBeganWithTool or IntroGate.IsActive() or not weapon or not character or not camera then
			return
		end
		if not FireModes[weapon.Config.FireMode].AimsAtClick then
			return
		end
		local position = positions[1]
		tapPoint = worldPointAlong(camera:ScreenPointToRay(position.X, position.Y))
		tapUntil = os.clock() + CombatConfig.TAP_FIRE_TIME
	end)

	-- R2 only: touch screens always auto-shoot (AutoShoot), so they get no
	-- Attack button; a tap still aims a gun.
	ContextActionService:BindAction(ATTACK_ACTION, onAttackAction, false, Enum.KeyCode.ButtonR2)
end

-- The enemy auto-attack is locked on to, while the weapon can be used (nil
-- with a Tool in hand, stunned, or nothing in range). The target
-- reticle follows it.
function WeaponController.GetAutoTarget(): any?
	return if canUseWeapon() then currentTarget else nil
end

-- Whether the weapon in hand is a gun that aims at clicks (its fire mode's
-- AimsAtClick, so not melee) and can be used right now.
function WeaponController.HoldsAimingGun(): boolean
	return canUseWeapon() and FireModes[weapon.Config.FireMode].AimsAtClick == true
end

------------------------------------------------------------------------
-- Special attacks
------------------------------------------------------------------------

-- Whether the weapon in hand can attack right now (alive, on their feet,
-- not stunned, no Tool in hand).
function WeaponController.CanUse(): boolean
	return canUseWeapon()
end

-- The local WeaponInstance in hand, if any.
function WeaponController.GetWeapon(): any?
	return weapon
end

-- Seconds the weapon in hand has been in hand.
function WeaponController.EquippedFor(): number
	return if weapon then os.clock() - equippedAt else 0
end

-- What a special attack aims at right now: a point the player aims a gun at
-- by hand (the mouse held, the crosshair, a tap), else the auto-target, else
-- the nearest enemy within `range` studs (a special reaches further than
-- the weapon), else with a gun on a keyboard and mouse, the mouse. Nil, nil:
-- straight ahead.
function WeaponController.GetAim(range: number): (any?, Vector3?)
	if not weapon or not rootPart then
		return nil, nil
	end
	local point = getAimPoint(os.clock())
	if point then
		return nil, point
	end
	if FirstPersonView.IsActive() then
		return nil, aimFrom("Crosshair")
	end
	if currentTarget and currentTarget.Alive then
		return currentTarget, nil
	end
	local nearest = Targeter.Pick((rootPart :: BasePart).Position, range, autoTargetCandidates(), nil)
	if nearest then
		return nearest, nil
	end
	local lastInput = UserInputService:GetLastInputType()
	local onMouse = lastInput == Enum.UserInputType.Keyboard
		or lastInput == Enum.UserInputType.MouseMovement
		or lastInput == Enum.UserInputType.MouseButton1
	if onMouse and FireModes[weapon.Config.FireMode].AimsAtClick then
		return nil, aimFrom("Mouse")
	end
	return nil, nil
end

-- While any key is on, ordinary attacks stop and the character isn't turned
-- toward targets: a special is moving it.
function WeaponController.SetBusy(key: string, on: boolean)
	busyKeys[key] = if on then true else nil
	if not humanoid then
		return
	end
	if on then
		humanoid.AutoRotate = false
	elseif not isBusy() then
		facingUntil = 0
		humanoid.AutoRotate = true
	end
end

-- Every ordinary attack of `weaponId` is its special's strike `strike` until
-- `untilTime` (os.clock). The next one may come as soon as the strike's own
-- cooldown allows.
function WeaponController.SetOverride(weaponId: string, strike: string, untilTime: number)
	local config = AttackConfig.Of(weaponId, strike)
	override = { WeaponId = weaponId, Strike = strike, Config = config, Until = untilTime }
	nextFireAt = math.min(nextFireAt, os.clock() + config.Cooldown)
end

function WeaponController.ClearOverride(weaponId: string)
	if override and override.WeaponId == weaponId then
		override = nil
	end
end

export type StrikeOptions = {
	-- What the fire mode aims at (as an ordinary attack's Target/AimPoint).
	Target: any?,
	AimPoint: Vector3?,
	-- Burst: the point it bursts at. Area: where a Line starts and the way it
	-- (or a Cone) points.
	Center: Vector3?,
	Origin: Vector3?,
	Direction: Vector3?,
	-- Fires the weapon's Swing, Fired and SwingEnd, so its gun juice (muzzle
	-- flash, recoil, shot sound) plays with it.
	Events: boolean?,
}

-- Lands one strike of `weaponId`'s special now, through its fire mode.
-- Returns false when the weapon isn't in hand or can't be used.
function WeaponController.FireStrike(weaponId: string, strike: string, options: StrikeOptions?): boolean
	if not weapon or weapon.Id ~= weaponId or not canUseWeapon() or not rootPart then
		return false
	end
	local opts: StrikeOptions = options or {}
	local config = AttackConfig.Of(weaponId, strike)
	local strikeWeapon = weapon
	seq += 1
	local attack = { Seq = seq, Config = config, Target = opts.Target, AimPoint = opts.AimPoint, ChainStep = 1 }
	local intent = {
		Seq = seq,
		WeaponId = weaponId,
		ChainStep = 1,
		TargetId = opts.Target and opts.Target.Id,
		Strike = strike,
	}
	strikeWeapon:ModifyIntent(intent)
	if opts.Events then
		strikeWeapon.Events.Swing:Fire(attack)
		strikeWeapon.Events.Fired:Fire(intent)
		task.delay(CombatConfig.SWING_FOLLOW_THROUGH, function()
			strikeWeapon.Events.SwingEnd:Fire(attack)
		end)
	end
	FireModes[config.FireMode].Fire({
		Weapon = strikeWeapon,
		Config = config,
		Step = 1,
		Intent = intent,
		Root = (rootPart :: BasePart).CFrame,
		Muzzle = muzzleOf(strikeWeapon),
		Target = opts.Target,
		AimPoint = opts.AimPoint,
		Center = opts.Center,
		Origin = opts.Origin,
		Direction = opts.Direction,
		Report = function(contacts)
			deliver(strikeWeapon, attack, intent, ContextRouter.ApplyHits(intent, contacts))
		end,
	})
	return true
end

-- The weapon's muzzle (or the root) right now, where a special's shots and
-- beams leave from.
function WeaponController.MuzzlePosition(): Vector3?
	if not weapon or not rootPart then
		return nil
	end
	return muzzleOf(weapon)
end

function WeaponController.Start()
	bindInput()
	JuiceDirector.SetSoundPlayer(SoundController.PlayLocalSound)

	JuiceDirector.Frozen:Connect(function(isFrozen)
		if swingTrack and swingTrack.IsPlaying then
			swingTrack:AdjustSpeed(if isFrozen then 0 else swingSpeed)
		end
	end)

	local characterTrove = Trove.new()
	local function track(newCharacter: Model)
		characterTrove:Clean()
		destroyWeapon()
		onCharacterAdded(newCharacter, characterTrove)
	end
	localPlayer.CharacterAdded:Connect(track)
	localPlayer.CharacterRemoving:Connect(function()
		characterTrove:Clean()
		destroyWeapon()
		character, humanoid, rootPart = nil, nil, nil
	end)
	if localPlayer.Character then
		task.spawn(track, localPlayer.Character)
	end

	RunService.Heartbeat:Connect(function(dt: number)
		keepEquipAnimation()
		onHeartbeat(dt)
	end)
end

return WeaponController
