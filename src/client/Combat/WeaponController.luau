--[[
	WeaponController

	Runs the local player's attack cycle. Two drivers feed it:
	  - auto: whenever the Targeter finds an enemy in range, swing at it
	  - manual: while the attack input is held (left mouse, R2, or the mobile
	    Attack button), swing even with nothing in range
	Both share one cooldown, so manual input never adds damage; it only lets
	the weapon swing when there's nothing to auto-target.

	One attack, in order:
	  hooks allow it -> pick the chain step -> face the target
	  -> Swing event + that step's swing animation
	  -> after HitTime: FireMode builds the hitbox -> ModifyIntent hooks
	  -> Fired -> ContextRouter resolves what was hit -> hit events for juice
	  -> SwingEnd after the follow-through

	Attack timing comes from the weapon config, never from animation events,
	so the server can hold the client to the same numbers. On a chain weapon
	every stat is read for the swing's step.

	The weapon model itself is welded into the hand by WeaponService; this
	builds a WeaponInstance around it whenever one appears on the character.
	While any Tool is held the weapon is hidden and nothing here fires.
]]

--//Services
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

--//Configs
local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)

--//Packages
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

--//Combat
local Combat = ReplicatedStorage.Shared.Combat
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

local nextFireAt = 0
local seq = 0
local currentTarget = nil
local manualHeld = false

local facingTarget = nil
local facingUntil = 0

------------------------------------------------------------------------
-- The attack cycle
------------------------------------------------------------------------

local function canUseWeapon(): boolean
	return weapon ~= nil
		and humanoid ~= nil
		and humanoid.Health > 0
		-- Knocked down (KnockbackService).
		and not humanoid.PlatformStand
		and rootPart ~= nil
		and character ~= nil
		and character:FindFirstChildOfClass("Tool") == nil
end

local function resolveAttack(attackWeapon, attack)
	-- The weapon was swapped or the character died during the wind-up.
	if weapon ~= attackWeapon or not rootPart then
		return
	end

	local config = attackWeapon.Config
	local target = if attack.Target and attack.Target.Alive then attack.Target else nil
	local query = FireModes[config.FireMode].Build(config, attack.ChainStep, rootPart.CFrame, target and target:GetPosition())

	local intent = {
		Seq = attack.Seq,
		WeaponId = attackWeapon.Id,
		ChainStep = attack.ChainStep,
		TargetId = target and target.Id,
	}
	attackWeapon:ModifyIntent(intent)
	attackWeapon.Events.Fired:Fire(intent)

	local hits = ContextRouter.ResolveAttack(intent, query)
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
	if #hits > 0 then
		attackWeapon.Events.Landed:Fire(hits, intent)
	end
end

local function tryFire(target)
	local now = os.clock()
	if now < nextFireAt or not weapon:CanFire() then
		return
	end

	local config = weapon.Config
	local step = weapon:AdvanceChain(now)
	local hitTime = WeaponStats.Get(config, "HitTime", step)
	nextFireAt = now + WeaponStats.Get(config, "Cooldown", step)
	seq += 1

	local attack = { Seq = seq, Target = target, ChainStep = step }
	local attackWeapon = weapon

	if target then
		facingTarget = target
		facingUntil = now + hitTime + CombatConfig.SWING_FOLLOW_THROUGH
		humanoid.AutoRotate = false
	end

	attackWeapon.Events.Swing:Fire(attack)
	local animation = WeaponStats.Pick(config, "SwingAnimations", step, attackWeapon.PickMemory)
	if animation then
		swingTrack = AnimationController.Play(character, animation, false, Enum.AnimationPriority.Action)
	end

	task.delay(hitTime, resolveAttack, attackWeapon, attack)
	task.delay(hitTime + CombatConfig.SWING_FOLLOW_THROUGH, function()
		attackWeapon.Events.SwingEnd:Fire(attack)
	end)
end

-- Turns the character toward what it's swinging at until the follow-through
-- ends. AutoRotate is off meanwhile, or the Humanoid would turn it back to the
-- walking direction every frame.
local function updateFacing(dt: number)
	-- Knocked down: turning would stand them back up.
	if not humanoid or not rootPart or humanoid.PlatformStand then
		return
	end
	if os.clock() >= facingUntil or not facingTarget or not facingTarget.Alive then
		if not humanoid.AutoRotate then
			humanoid.AutoRotate = true
		end
		facingTarget = nil
		return
	end

	local position = rootPart.Position
	local flat = (facingTarget:GetPosition() - position) * Vector3.new(1, 0, 1)
	if flat.Magnitude < 0.01 then
		return
	end
	local goal = CFrame.lookAt(position, position + flat)
	rootPart.CFrame = rootPart.CFrame:Lerp(goal, math.min(1, dt * CombatConfig.FACE_TURN_RATE))
end

local function onHeartbeat(dt: number)
	updateFacing(dt)
	if not canUseWeapon() then
		currentTarget = nil
		return
	end

	-- The range of the swing that would start now, since a chain's steps can
	-- reach different distances.
	local range = WeaponStats.Get(weapon.Config, "Range", weapon:PeekChainStep(os.clock()))
	currentTarget = Targeter.Pick(rootPart.Position, range, ContextRouter.GetTargets(), currentTarget)
	if currentTarget or manualHeld then
		tryFire(currentTarget)
	end
end

------------------------------------------------------------------------
-- Weapon lifecycle
------------------------------------------------------------------------

local function destroyWeapon()
	if weapon then
		weapon:Destroy()
		weapon = nil
	end
	currentTarget = nil
	facingTarget = nil
end

local function buildWeapon(model: Model)
	destroyWeapon()
	local weaponId = model:GetAttribute(WEAPON_ID_ATTRIBUTE)
	weapon = WeaponInstance.new(weaponId, model, character, true)
	nextFireAt = math.max(nextFireAt, os.clock() + CombatConfig.EQUIP_DELAY)

	if weapon.Config.EquipAnimation then
		AnimationController.Play(character, weapon.Config.EquipAnimation, false, Enum.AnimationPriority.Action)
	end
end

local function onCharacterAdded(newCharacter: Model, characterTrove)
	character = newCharacter
	humanoid = newCharacter:WaitForChild("Humanoid") :: Humanoid
	rootPart = newCharacter:WaitForChild("HumanoidRootPart") :: BasePart

	local function onChildAdded(child: Instance)
		if child:IsA("Model") and child:GetAttribute(WEAPON_ID_ATTRIBUTE) then
			buildWeapon(child)
		end
	end
	characterTrove:Connect(newCharacter.ChildAdded, onChildAdded)
	characterTrove:Connect(newCharacter.ChildRemoved, function(child)
		if weapon and child == weapon.Model then
			destroyWeapon()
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
		manualHeld = true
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
			manualHeld = true
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			manualHeld = false
		end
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
			swingTrack:AdjustSpeed(if isFrozen then 0 else 1)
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
