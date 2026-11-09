--[[
	CutsceneActors

	The cast's building blocks: spawning a local copy of a model and standing it
	on the ground, playing its animations, walking it around. Nothing here is
	replicated. Everything goes through the director's Trove, so a skip clears it.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local AnimationsConfig = require(ReplicatedStorage.Shared.Configs.Animations.AnimationsConfig)
local CutsceneConfig = require(ReplicatedStorage.Shared.Configs.CutsceneConfig)
local WeaponsConfig = require(ReplicatedStorage.Shared.Configs.WeaponsConfig)

local HeroConfig = CutsceneConfig.Hero

local CutsceneActors = {}

local function makeInert(model: Model, anchorAll: boolean)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			if anchorAll then
				part.Anchored = true
			end
		end
	end
	if model.PrimaryPart then
		model.PrimaryPart.Anchored = true
	end
end

function CutsceneActors.Spawn(director, template: Model, parent: Instance, scale: number?, anchorAll: boolean?): Model
	local model = template:Clone()
	director.Trove:Add(model)
	if scale and scale ~= 1 then
		model:ScaleTo(scale)
	end
	makeInert(model, anchorAll == true)
	model.Parent = parent
	return model
end

-- Studs from the model's pivot down to its lowest point.
local function footOffset(model: Model): number
	local box, size = model:GetBoundingBox()
	return model:GetPivot().Position.Y - (box.Position.Y - size.Y / 2)
end

-- Stands the model on `ground` (its lowest point at that height), facing `look`.
function CutsceneActors.Place(model: Model, ground: Vector3, look: Vector3?, yawOffset: number?)
	local height = footOffset(model)
	local position = ground + Vector3.new(0, height, 0)
	local rotation = if look
		then CFrame.lookAt(position, Vector3.new(look.X, position.Y, look.Z)).Rotation
		else CFrame.identity
	model:PivotTo(CFrame.new(position) * rotation * CFrame.Angles(0, math.rad(yawOffset or 0), 0))
end

function CutsceneActors.LoadAnimation(director, model: Model, key: string, speed: number?): AnimationTrack?
	local id = AnimationsConfig[key]
	local animator = model:FindFirstChildWhichIsA("Animator", true)
	if not id or not animator then
		warn(`[Cutscene] can't play "{key}" on {model.Name}`)
		return nil
	end
	local animation = Instance.new("Animation")
	animation.AnimationId = id
	director.Trove:Add(animation)
	local track = animator:LoadAnimation(animation)
	track.Looped = true
	track:AdjustSpeed(speed or 1)
	return track
end

------------------------------------------------------------------------
-- The hero: a copy of the player's own avatar
------------------------------------------------------------------------

local function applyPose(actor)
	local now = os.clock()
	for _, entry in actor.Joints do
		if entry.Held then
			local alpha = if entry.Seconds > 0 then math.min((now - entry.StartedAt) / entry.Seconds, 1) else 1
			local eased = 1 - (1 - alpha) * (1 - alpha)
			local rotation = entry.From:Lerp(entry.Goal, eased)
			entry.Current = rotation
			if entry.Rest then
				entry.Joint.C0 = entry.Rest * rotation
			else
				entry.Joint.Transform = rotation
			end
			if alpha >= 1 and entry.Goal == CFrame.identity then
				entry.Held = false -- back at rest: the Animator can have it
			end
		end
	end
end

-- Copies the local character without anything that makes it a live one.
function CutsceneActors.SpawnHero(director, parent: Instance)
	local character = Players.LocalPlayer.Character
	if not character then
		return nil
	end

	local wasArchivable = character.Archivable
	character.Archivable = true
	local model = character:Clone()
	character.Archivable = wasArchivable
	director.Trove:Add(model)

	-- Weapons, Tools and scripts stay with the real character.
	for _, child in model:GetChildren() do
		if child:IsA("Model") or child:IsA("Tool") or child:IsA("LuaSourceContainer") or child:IsA("ForceField") then
			child:Destroy()
		end
	end
	for _, item in model:GetDescendants() do
		if item:IsA("LuaSourceContainer") or item:IsA("Trail") then
			item:Destroy()
		end
	end

	makeInert(model, false)

	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		humanoid.AutoRotate = false
		humanoid.PlatformStand = true
	end

	model.Parent = parent

	-- An avatar's joints are Motor6Ds or AnimationConstraints, depending on the rig.
	local joints = {}
	for _, joint in model:GetDescendants() do
		if joint:IsA("Motor6D") or joint.ClassName == "AnimationConstraint" then
			joints[joint.Name] = {
				Joint = joint,
				Rest = if joint:IsA("Motor6D") then joint.C0 else nil,
				Current = CFrame.identity,
				From = CFrame.identity,
				Goal = CFrame.identity,
				StartedAt = 0,
				Seconds = 0,
				Held = false,
			}
		end
	end

	local actor = {
		Model = model,
		Humanoid = humanoid,
		Joints = joints,
		FootHeight = footOffset(model),
		WalkSpeed = HeroConfig.WalkAnimationSpeed,
	}

	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if animator then
		local animation = Instance.new("Animation")
		animation.AnimationId = HeroConfig.WalkAnimation
		director.Trove:Add(animation)
		actor.Walk = animator:LoadAnimation(animation)
		actor.Walk.Looped = true
	end

	-- Every frame, so a posed joint (arms carrying, say) holds while the walk
	-- animation drives the rest. A joint not in the pose is left to the Animator.
	director:Spawn(function()
		while true do
			RunService.Stepped:Wait()
			applyPose(actor)
		end
	end)

	return actor
end

-- Where the hero's pivot goes to stand at `ground`, `drop` studs lower than
-- standing (for sitting), tipped `tiltBack` degrees onto their back.
function CutsceneActors.HeroPivot(actor, ground: Vector3, look: Vector3?, drop: number?, tiltBack: number?): CFrame
	local position = ground + Vector3.new(0, actor.FootHeight - (drop or 0), 0)
	local rotation = if look
		then CFrame.lookAt(position, Vector3.new(look.X, position.Y, look.Z)).Rotation
		else actor.Model:GetPivot().Rotation
	return CFrame.new(position) * rotation * CFrame.Angles(math.rad(tiltBack or 0), 0, 0)
end

function CutsceneActors.PlaceHero(actor, ground: Vector3, look: Vector3?, drop: number?, tiltBack: number?)
	actor.Model:PivotTo(CutsceneActors.HeroPivot(actor, ground, look, drop, tiltBack))
end

-- Eases every joint to a named pose (from CutsceneConfig.Hero.Poses).
function CutsceneActors.Pose(actor, name: string, seconds: number)
	local pose = HeroConfig.Poses[name]
	local now = os.clock()
	for jointName, joint in actor.Joints do
		local angles = pose[jointName]
		local goal = CFrame.identity
		if angles then
			goal = CFrame.Angles(math.rad(angles[1]), math.rad(angles[2]), math.rad(angles[3]))
		end
		joint.From = joint.Current
		joint.Goal = goal
		joint.StartedAt = now
		joint.Seconds = seconds
		joint.Held = angles ~= nil or joint.Held
	end
	applyPose(actor)
end

-- Turns on the spot over `seconds`, then yields until it's done.
function CutsceneActors.TurnTo(actor, look: Vector3, seconds: number)
	local model = actor.Model
	local start = model:GetPivot()
	local goal = CFrame.lookAt(start.Position, Vector3.new(look.X, start.Position.Y, look.Z))
	local elapsed = 0
	while elapsed < seconds do
		elapsed += RunService.Heartbeat:Wait()
		model:PivotTo(start:Lerp(goal, math.min(elapsed / seconds, 1)))
	end
end

-- Flies a model to `targetPivot` on an arc, spinning, and yields until it lands.
function CutsceneActors.Launch(model: Model, targetPivot: CFrame, height: number, seconds: number, spin: Vector3?)
	local start = model:GetPivot()
	local elapsed = 0
	while elapsed < seconds do
		elapsed += RunService.Heartbeat:Wait()
		local alpha = math.min(elapsed / seconds, 1)
		local position = start.Position:Lerp(targetPivot.Position, alpha) + Vector3.new(0, 4 * height * alpha * (1 - alpha), 0)
		local rotation = start.Rotation:Lerp(targetPivot.Rotation, alpha)
		if spin then
			local turns = spin * elapsed * (1 - alpha)
			rotation *= CFrame.Angles(turns.X, turns.Y, turns.Z)
		end
		model:PivotTo(CFrame.new(position) * rotation)
	end
end

------------------------------------------------------------------------
-- Props held by the hero
------------------------------------------------------------------------

-- Welds a weapon model to the hero's right hand, the same way the game does.
-- It goes inside the hero's Model: PivotTo only moves what's in the Model, and a
-- welded part left behind would drag the hand off with it.
function CutsceneActors.Hold(director, actor, weaponId: string, scale: number): Model?
	local template = ReplicatedStorage.Shared.Assets.Weapons:FindFirstChild(weaponId)
	local hand = actor.Model:FindFirstChild("RightHand")
	if not template or not hand then
		return nil
	end

	local weapon = CutsceneActors.Spawn(director, template, actor.Model, scale)

	-- As WeaponService does: the template's parts are all anchored, and the model
	-- has to be in place before welding locks in its parts' offsets.
	for _, part in weapon:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = false
			part.Massless = true
		end
	end
	local grip = hand:FindFirstChild("RightGripAttachment")
	local gripOffset = (if grip then grip.CFrame else CFrame.identity) * (WeaponsConfig.Items[weaponId].Grip or CFrame.identity)
	weapon:PivotTo(hand.CFrame * gripOffset * weapon.PrimaryPart.PivotOffset)

	local weld = Instance.new("Weld")
	weld.Name = "CutsceneGrip"
	weld.Part0 = hand
	weld.Part1 = weapon.PrimaryPart
	weld.C0 = gripOffset
	weld.Parent = weapon.PrimaryPart
	return weapon
end

-- Lets go of a held model, leaving it anchored where it is.
function CutsceneActors.Release(item: Model, parent: Instance)
	local weld = item.PrimaryPart and item.PrimaryPart:FindFirstChild("CutsceneGrip")
	if weld then
		weld:Destroy()
	end
	if item.PrimaryPart then
		item.PrimaryPart.Anchored = true
	end
	item.Parent = parent
end

-- Moves a held weapon onto the hero's back.
function CutsceneActors.Holster(actor, weapon: Model, offset: CFrame)
	local torso = actor.Model:FindFirstChild("UpperTorso")
	local weld = weapon.PrimaryPart and weapon.PrimaryPart:FindFirstChild("CutsceneGrip")
	if torso and weld then
		weld.Part0 = torso
		weld.C0 = offset
	end
end

-- Walks the actor (Model plus Idle/Walk tracks) to `target`, then yields until there.
function CutsceneActors.WalkTo(actor, target: Vector3, speed: number)
	local model = actor.Model
	local start = model:GetPivot()
	local flatTarget = Vector3.new(target.X, start.Position.Y, target.Z)
	local distance = (flatTarget - start.Position).Magnitude
	if distance < 0.05 then
		return
	end

	if actor.Idle then
		actor.Idle:Stop(0.2)
	end
	if actor.Walk then
		actor.Walk:Play(0.2, 1, actor.WalkSpeed or 1)
	end

	local rotation = CFrame.lookAt(start.Position, flatTarget).Rotation
	local elapsed, duration = 0, distance / speed * (actor.TimeScale or 1)
	while elapsed < duration do
		elapsed += RunService.Heartbeat:Wait()
		model:PivotTo(CFrame.new(start.Position:Lerp(flatTarget, math.min(elapsed / duration, 1))) * rotation)
	end

	if actor.Walk then
		actor.Walk:Stop(0.2)
	end
	if actor.Idle then
		actor.Idle:Play(0.2)
	end
end

return CutsceneActors
