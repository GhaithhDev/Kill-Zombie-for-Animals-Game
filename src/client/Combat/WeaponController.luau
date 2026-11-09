--[[
	WeaponController

	Runs the local player's attack cycle. Two drivers feed it:
	  - auto: whenever the Targeter finds an enemy in range, swing at it
	  - manual: while the attack input is held (left mouse, R2, or the mobile
	    Attack button), swing even with nothing in range
	Both share one cooldown, so manual input never adds damage; it only lets
	the weapon swing when there's nothing to auto-target.

	Guns (a fire mode with AimsAtClick) aim by hand: while the left mouse is
	held, or just after a tap on the screen, the character turns toward that
	point and shoots at it, ahead of any auto-target. R2 and the mobile Attack
	button shoot where the character faces. A gun with SpinUpTime spins that
	long before its first shot (the Spin event) and keeps spinning while it
	keeps firing.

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
local ContextRouter = require(Combat.ContextRouter)
local JuiceDirector = require(Combat.Juice.JuiceDirector)
local Targeter = require(Combat.Targeter)
local WeaponInstance = require(Combat.WeaponInstance)
local WeaponStats = require(Combat.WeaponStats)

--//Controllers
local AnimationController = require(script.Parent.Parent.Animation.AnimationController)
local SoundController = require(script.Parent.Parent.Sound.SoundController)

local localPlayer = Players.LocalPlayer

local WEAPON_ID_ATTRIBUTE = "WeaponId"
local ATTACK_ACTION = "WeaponAttack"
-- How far a click or tap looks into the world for the point it aims at.
local AIM_RAY_LENGTH = 1000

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
-- R2 or the mobile Attack button, and the left mouse button. A press that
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

-- A gun with SpinUpTime: whether it's spinning, when it may first shoot, and
-- when it last wanted to.
local spinning = false
local spinReadyAt = 0
local lastWantedAt = 0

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
		-- Knocked down (KnockbackService).
		and not humanoid.PlatformStand
		and rootPart ~= nil
		and character ~= nil
		and not toolInHand()
end

-- Hit events for the juice. Landed fires once per attack, on the first hits a
-- gun's projectiles bring in.
local function deliver(attackWeapon, attack, intent, hits: { any })
	for _, hit in hits do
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

local function resolveAttack(attackWeapon, attack)
	-- The weapon was swapped or the character died during the wind-up.
	if weapon ~= attackWeapon or not rootPart then
		return
	end

	local config = attackWeapon.Config
	local target = if attack.Target and attack.Target.Alive then attack.Target else nil
	local intent = {
		Seq = attack.Seq,
		WeaponId = attackWeapon.Id,
		ChainStep = attack.ChainStep,
		TargetId = target and target.Id,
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
		AimPoint = attack.AimPoint,
		Report = function(contacts)
			deliver(attackWeapon, attack, intent, ContextRouter.ApplyHits(intent, contacts))
		end,
	})
end

local function tryFire(target, aimPoint: Vector3?)
	local now = os.clock()
	if now < nextFireAt or IntroGate.IsActive() or not weapon:CanFire() then
		return
	end

	local config = weapon.Config
	local step = weapon:AdvanceChain(now)
	local hitTime = WeaponStats.Get(config, "HitTime", step)
	nextFireAt = now + WeaponStats.Get(config, "Cooldown", step)
	seq += 1

	local attack = { Seq = seq, Target = target, AimPoint = aimPoint, ChainStep = step }
	local attackWeapon = weapon

	if target then
		facingTarget = target
		facingPoint = nil
		facingUntil = now + hitTime + CombatConfig.SWING_FOLLOW_THROUGH
		humanoid.AutoRotate = false
	end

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
	-- Knocked down: turning would stand them back up.
	if not humanoid or not rootPart or humanoid.PlatformStand then
		return
	end
	local goal = nil
	if os.clock() < facingUntil then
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

-- The world point under a ray from the camera, or far along it.
local function worldPointAlong(ray: Ray): Vector3
	aimParams.FilterDescendantsInstances = { character :: Model }
	local result = Workspace:Raycast(ray.Origin, ray.Direction * AIM_RAY_LENGTH, aimParams)
	return if result then result.Position else ray.Origin + ray.Direction * AIM_RAY_LENGTH
end

-- Where a gun is aimed by hand right now, if it is.
local function getAimPoint(now: number): Vector3?
	if not FireModes[weapon.Config.FireMode].AimsAtClick then
		return nil
	end
	local camera = Workspace.CurrentCamera
	if mouseHeld and camera then
		local location = UserInputService:GetMouseLocation()
		return worldPointAlong(camera:ViewportPointToRay(location.X, location.Y))
	end
	if tapPoint and now < tapUntil then
		return tapPoint
	end
	return nil
end

-- Spins a gun with SpinUpTime up while it wants to fire, and down once it
-- hasn't for SPIN_DOWN_DELAY. Returns whether it may shoot.
local function updateSpin(wants: boolean, now: number): boolean
	local spinUpTime = weapon.Config.SpinUpTime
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
	local range = WeaponStats.Get(weapon.Config, "Range", weapon:PeekChainStep(now))
	currentTarget = Targeter.Pick(rootPart.Position, range, ContextRouter.GetTargets(), currentTarget)

	-- Aiming by hand beats auto-target, and keeps the character turned to the
	-- point between shots.
	local aimPoint = getAimPoint(now)
	if aimPoint then
		facingTarget = nil
		facingPoint = aimPoint
		facingUntil = math.max(facingUntil, now + CombatConfig.SWING_FOLLOW_THROUGH)
		humanoid.AutoRotate = false
	end
	local target = if aimPoint then nil else currentTarget

	local wants = aimPoint ~= nil or target ~= nil or manualHeld or mouseHeld
	local ready = updateSpin(wants, now)
	if wants and ready then
		tryFire(target, aimPoint)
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
			equipTrack = AnimationController.Play(character, name, false, Enum.AnimationPriority.Action)
		end
	else
		stopEquipAnimation()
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
	-- fires it. Melee ignores taps; it has the Attack button.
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

	ContextActionService:BindAction(ATTACK_ACTION, onAttackAction, true, Enum.KeyCode.ButtonR2)
	ContextActionService:SetTitle(ATTACK_ACTION, "Attack")
	ContextActionService:SetPosition(ATTACK_ACTION, UDim2.new(1, -170, 1, -170))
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

	RunService.Heartbeat:Connect(onHeartbeat)
end

return WeaponController
