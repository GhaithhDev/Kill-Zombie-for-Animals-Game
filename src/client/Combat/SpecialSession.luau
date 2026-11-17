--[[
	SpecialSession

	One special attack playing out: the `view` a kind's Show draws with, and
	for the user's own special the `ctx` its Plan and Run act through (the
	contract is in Shared.Combat.SpecialAttacks' header). A teammate's
	session (Remote) only draws. Ending a session (End) cleans its Trove and
	lets go of everything the special held: no ordinary attacks
	(WeaponController.SetBusy), the movement lock and the faster-fire
	override.

	A session is cut short once the character dies or leaves, or, for the
	user's own, once the weapon in hand changes: Wait and Animate then
	return false and the kind stops.

	The user's own special plays its player animation (the special's
	Animation, an AnimationsConfig key; tools/SpecialPoses builds them) from
	its start, at Action3, above the weapon's hold and shots. It replicates
	to other players on its own. One built with a "Hold" marker freezes there
	and keeps the pose until the session ends; any other plays out its
	recovery after the session, unless the session is cut short, and gives
	way as soon as the player walks, swings, swaps weapons or takes out a
	Tool.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

--//Configs
local SpecialAttacksConfig = require(ReplicatedStorage.Shared.Configs.SpecialAttacksConfig)

--//Packages
local MovementLock = require(ReplicatedStorage.Shared.Packages.MovementLock)
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

--//Modules
local Combat = ReplicatedStorage.Shared.Combat
local AttackConfig = require(Combat.AttackConfig)
local ContextRouter = require(Combat.ContextRouter)
local Fx = require(Combat.SpecialAttacks.Common.Fx)
local WorldFilter = require(Combat.WorldFilter)

--//Controllers
local AnimationController = require(script.Parent.Parent.Animation.AnimationController)
local WeaponController = require(script.Parent.WeaponController)

local FLAT = Vector3.new(1, 0, 1)
-- What the special holds off ordinary attacks and movement under.
local HOLD_KEY = "SpecialAttack"

local SpecialSession = {}
SpecialSession.__index = SpecialSession

local clearParams = RaycastParams.new()
clearParams.FilterType = Enum.RaycastFilterType.Exclude
clearParams.RespectCanCollide = true

local function new(fields)
	local self = setmetatable(fields, SpecialSession)
	self.Trove = Trove.new()
	self.Start = os.clock()
	self.Cancelled = false
	self.Busy = false
	self.Locked = false
	return self
end

-- The user's own special with `weapon` (their WeaponInstance).
function SpecialSession.Local(weapon, character: Model, humanoid: Humanoid, root: BasePart)
	return new({
		IsLocal = true,
		WeaponId = weapon.Id,
		Special = SpecialAttacksConfig.Items[weapon.Id],
		Weapon = weapon,
		Character = character,
		Humanoid = humanoid,
		Root = root,
	})
end

-- A teammate's special to draw; `weapon` is their WeaponInstance here, if
-- it's still that weapon.
function SpecialSession.Remote(weaponId: string, weapon: any?, character: Model, root: BasePart)
	return new({
		IsLocal = false,
		WeaponId = weaponId,
		Special = SpecialAttacksConfig.Items[weaponId],
		Weapon = weapon,
		Character = character,
		Root = root,
	})
end

------------------------------------------------------------------------
-- The view (both)
------------------------------------------------------------------------

function SpecialSession:Get(field: string): any
	return SpecialAttacksConfig.Get(self.Special, field)
end

function SpecialSession:StrikeConfig(name: string): any
	return AttackConfig.Of(self.WeaponId, name)
end

function SpecialSession:Muzzle(): Vector3
	local model = self.Weapon and self.Weapon.Model
	local muzzle = model and model:FindFirstChild("Muzzle", true)
	if muzzle and muzzle:IsA("Attachment") then
		return muzzle.WorldPosition
	end
	return self.Root.Position
end

function SpecialSession:Active(): boolean
	if self.Cancelled or not self.Root:IsDescendantOf(Workspace) then
		return false
	end
	if self.IsLocal then
		return self.Humanoid.Health > 0 and WeaponController.GetWeapon() == self.Weapon
	end
	return true
end

-- Waits `seconds`; false if the session was cut short meanwhile.
function SpecialSession:Wait(seconds: number): boolean
	local endAt = os.clock() + math.max(seconds, 0)
	while os.clock() < endAt do
		if not self:Active() then
			return false
		end
		task.wait()
	end
	return self:Active()
end

-- Calls step(alpha) every frame as alpha goes 0 to 1 over `duration`
-- seconds (ending on 1); false if the session was cut short first.
function SpecialSession:Animate(duration: number, step: (number) -> ()): boolean
	local start = os.clock()
	while true do
		if not self:Active() then
			return false
		end
		local alpha = if duration > 0 then math.min((os.clock() - start) / duration, 1) else 1
		step(alpha)
		if alpha >= 1 then
			return true
		end
		RunService.Heartbeat:Wait()
	end
end

------------------------------------------------------------------------
-- The ctx (the user's own)
------------------------------------------------------------------------

function SpecialSession:Strike(name: string, options: WeaponController.StrikeOptions?): boolean
	return self:Active() and WeaponController.FireStrike(self.WeaponId, name, options)
end

-- The aim (WeaponController.GetAim), looking for the nearest enemy within the
-- special's AimRange when nothing is targeted.
function SpecialSession:Aim(): (any?, Vector3?)
	return WeaponController.GetAim(self.Special.AimRange or SpecialAttacksConfig.AIM_RANGE)
end

function SpecialSession:Targets(): { any }
	return ContextRouter.GetTargets()
end

-- The flat direction toward the aim, else straight ahead.
function SpecialSession:AimDirection(): Vector3
	local target, point = self:Aim()
	local toward = if target then target:GetPosition() else point
	local flat = if toward then (toward - self.Root.Position) * FLAT else Vector3.zero
	if flat.Magnitude < 0.1 then
		flat = self.Root.CFrame.LookVector * FLAT
	end
	return flat.Unit
end

-- The ground under the aim, at most `maxDistance` away (flat); with nothing
-- aimed at, `maxDistance` straight ahead.
function SpecialSession:AimPoint(maxDistance: number): Vector3
	local origin = self.Root.Position
	local target, point = self:Aim()
	local toward = if target then target:GetPosition() elseif point then point else nil
	local flat = if toward then (toward - origin) * FLAT else self.Root.CFrame.LookVector * FLAT * maxDistance
	if flat.Magnitude > maxDistance then
		flat = flat.Unit * maxDistance
	end
	return Fx.Ground(origin + flat)
end

-- How far the character can go along `direction` (flat, unit) before a wall,
-- at most `distance`: enemies and characters don't stop it.
function SpecialSession:ClearDistance(direction: Vector3, distance: number): number
	local exclude = table.clone(ContextRouter.GetHittable())
	clearParams.FilterDescendantsInstances = WorldFilter.Exclude(exclude)
	local result = Workspace:Raycast(self.Root.Position, direction * distance, clearParams)
	if not result then
		return distance
	end
	return math.max(0, result.Distance - SpecialAttacksConfig.WALL_MARGIN)
end

-- Turns the character along `direction` (flat) now. Only holds while busy.
function SpecialSession:Face(direction: Vector3)
	local flat = direction * FLAT
	if flat.Magnitude < 0.01 then
		return
	end
	local position = self.Root.Position
	self.Root.CFrame = CFrame.lookAt(position, position + flat)
end

function SpecialSession:SetBusy(on: boolean)
	if self.Busy ~= on then
		self.Busy = on
		WeaponController.SetBusy(HOLD_KEY, on)
	end
end

function SpecialSession:Lock(on: boolean)
	if self.Locked == on then
		return
	end
	self.Locked = on
	if on then
		MovementLock.Lock(HOLD_KEY)
	else
		MovementLock.Unlock(HOLD_KEY)
	end
end

function SpecialSession:SetOverride(strike: string, seconds: number)
	WeaponController.SetOverride(self.WeaponId, strike, os.clock() + seconds)
end

function SpecialSession:ClearOverride()
	WeaponController.ClearOverride(self.WeaponId)
end

-- Plays the special's player animation from now (the user's own only).
function SpecialSession:PlayAnimation()
	local name = self.Special.Animation
	if not name or not self.IsLocal then
		return
	end
	local track = AnimationController.Play(
		self.Character,
		name,
		false,
		Enum.AnimationPriority.Action3,
		SpecialAttacksConfig.ANIMATION_FADE
	)
	if not track then
		return
	end
	self.Track = track
	self.Trove:Connect(track:GetMarkerReachedSignal("Hold"), function()
		track:AdjustSpeed(0)
		self.TrackHeld = true
	end)
end

-- Over: lets go of everything it held and cleans up what it drew.
-- `cutShort` (or the character dying, or the weapon changing) also stops
-- the animation; otherwise only a held one stops, and the rest play out.
function SpecialSession:End(cutShort: boolean?)
	if self.Cancelled then
		return
	end
	local stopAnimation = cutShort or not self:Active() or self.TrackHeld
	self.Cancelled = true
	if self.IsLocal then
		self:SetBusy(false)
		self:Lock(false)
		self:ClearOverride()
	end
	if self.Track then
		if stopAnimation then
			self.Track:Stop(SpecialAttacksConfig.ANIMATION_STOP_FADE)
		elseif self.Track.IsPlaying then
			self:_WatchRecovery(self.Track)
		end
	end
	self.Trove:Destroy()
end

-- The recovery a one-shot plays after the special lets go keys planted feet
-- and the arms, so it gives way the moment the player takes over: walking,
-- swinging, swapping weapons or taking out a Tool stops it.
function SpecialSession:_WatchRecovery(track: AnimationTrack)
	local watch = Trove.new()
	local function release()
		watch:Destroy()
		if track.IsPlaying then
			track:Stop(SpecialAttacksConfig.ANIMATION_STOP_FADE)
		end
	end
	watch:Connect(track.Stopped, function()
		watch:Destroy()
	end)
	if self.Weapon then
		watch:Connect(self.Weapon.Events.Swing, release)
	end
	local humanoid, character, weapon = self.Humanoid, self.Character, self.Weapon
	watch:Connect(RunService.Heartbeat, function()
		if
			humanoid.MoveDirection.Magnitude > 0
			or WeaponController.GetWeapon() ~= weapon
			or character:FindFirstChildOfClass("Tool") ~= nil
		then
			release()
		end
	end)
end

return SpecialSession
