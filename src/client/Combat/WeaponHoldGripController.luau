--[[
	WeaponHoldGripController

	A weapon with a HoldGrip (WeaponsConfig; the Sword) turns in the hand while
	its hold pose plays: the blade carried low and angled, breathing between
	the Guard and Inhale turns in time with the hold animation's own loop
	(SwordHold: Guard, Inhale, Guard). An animation can't move the weapon's
	weld, so this does it, by setting the hand weld's C0 every frame. A swing
	or any other animation at Action priority or above fades it out as it
	fades in, so the swings keep the grip they were built for.

	Runs for every player's character on this client (the weld change is
	local), so everyone sees everyone's grip. The hold is found by its
	animation starting on the Animator (animations replicate on their own), so
	it needs no remote.

	Reads from the character: EquippedWeapon (WeaponService's model, its
	WeaponId attribute and the Weld on its Handle from RightHand). A weapon
	with a HoldGrip can't also have Recoil juice, which moves the same weld
	(checked in WeaponsConfig).
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

--//Configs
local WeaponsConfig = require(ReplicatedStorage.Shared.Configs.WeaponsConfig)

--//Packages
local AnimationIds = require(ReplicatedStorage.Shared.Packages.AnimationIds)
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

local WEAPON_MODEL_NAME = "EquippedWeapon"
local WEAPON_ID_ATTRIBUTE = "WeaponId"
-- Below this blend the weld is simply put back.
local MIN_WEIGHT = 0.001

local WeaponHoldGripController = {}

-- The numeric part of an animation id, so "rbxassetid://1" matches "http://.../?id=1".
local function digitsOf(id: string?): string?
	return id and string.match(id, "%d+")
end

local function anglesOf(degrees: Vector3): CFrame
	return CFrame.Angles(math.rad(degrees.X), math.rad(degrees.Y), math.rad(degrees.Z))
end

-- The hold's share of the pose after every animation above it takes its own.
local function holdWeight(animator: Animator, track: AnimationTrack): number
	local weight = track.WeightCurrent
	for _, other in animator:GetPlayingAnimationTracks() do
		local priority = other.Priority
		if other ~= track and priority ~= Enum.AnimationPriority.Core and priority.Value >= Enum.AnimationPriority.Action.Value then
			weight *= 1 - math.clamp(other.WeightCurrent, 0, 1)
		end
	end
	return weight
end

-- What's turning one character's weapon right now. One at a time: the same
-- hold replayed (WeaponController restarts a dropped one) replaces it, after
-- the weld is put back, so the new one never takes a turned grip as its base.
type Follower = { Trove: any }
local followers: { [Model]: Follower } = {}

local function stopFollowing(character: Model, parentTrove)
	local follower = followers[character]
	if follower then
		followers[character] = nil
		parentTrove:Remove(follower.Trove)
	end
end

-- Turns the weapon in `character`'s hand while `track` (its hold) plays.
local function followHold(character: Model, animator: Animator, track: AnimationTrack, grip: WeaponsConfig.HoldGrip, trove)
	stopFollowing(character, trove)
	local weapon = character:FindFirstChild(WEAPON_MODEL_NAME)
	local hand = character:FindFirstChild("RightHand")
	local handle = weapon and weapon:FindFirstChild("Handle")
	local weld = handle and handle:FindFirstChildOfClass("Weld")
	if not (weld and hand and hand:IsA("BasePart") and weld.Part0 == hand and weld.Part1 == handle) then
		return
	end
	local base = weld.C0
	local guard, inhale = anglesOf(grip.Guard), anglesOf(grip.Inhale)
	-- The handle sits lower in the palm, by a share of the hand's height.
	local palm = Vector3.new(base.X, -hand.Size.Y * grip.PalmDrop, base.Z)

	local holdTrove = trove:Extend()
	local follower = { Trove = holdTrove }
	followers[character] = follower
	holdTrove:Add(function()
		if followers[character] == follower then
			followers[character] = nil
		end
		if weld.Parent then
			weld.C0 = base
		end
	end)
	holdTrove:Connect(RunService.PreSimulation, function()
		-- A stopped hold still fades out over a moment; follow it down so
		-- the grip eases back with the arm instead of snapping.
		local fading = not track.IsPlaying and track.WeightCurrent > MIN_WEIGHT
		if (not track.IsPlaying and not fading) or not weld.Parent then
			stopFollowing(character, trove)
			return
		end
		local weight = holdWeight(animator, track)
		if weight < MIN_WEIGHT then
			weld.C0 = base
			return
		end
		local length = track.Length
		local breath = if length > 0 then 0.5 - 0.5 * math.cos(2 * math.pi * track.TimePosition / length) else 0
		local aim = guard:Lerp(inhale, breath)
		weld.C0 = base:Lerp(CFrame.new(palm) * aim * base.Rotation, weight)
	end)
end

local function onAnimationPlayed(character: Model, animator: Animator, track: AnimationTrack, trove)
	local weapon = character:FindFirstChild(WEAPON_MODEL_NAME)
	local weaponId = weapon and weapon:GetAttribute(WEAPON_ID_ATTRIBUTE)
	local config = typeof(weaponId) == "string" and WeaponsConfig.Items[weaponId]
	if not (config and config.HoldGrip and config.EquipAnimation) then
		return
	end
	local animation = track.Animation
	local holdDigits = digitsOf(AnimationIds.Resolve(config.EquipAnimation))
	if animation and holdDigits and digitsOf(animation.AnimationId) == holdDigits then
		followHold(character, animator, track, config.HoldGrip, trove)
	end
end

local function bindCharacter(character: Model, trove)
	local humanoid = character:WaitForChild("Humanoid", 10)
	local animator = humanoid and humanoid:WaitForChild("Animator", 10)
	if not (animator and animator:IsA("Animator")) or not character.Parent then
		return
	end
	trove:Connect(animator.AnimationPlayed, function(track: AnimationTrack)
		onAnimationPlayed(character, animator, track, trove)
	end)
	-- A hold that started before this connected (the character arrived holding).
	for _, track in animator:GetPlayingAnimationTracks() do
		onAnimationPlayed(character, animator, track, trove)
	end
end

local function watch(player: Player)
	local trove = Trove.new()
	local characterTrove = trove:Extend()
	local function onCharacter(character: Model)
		characterTrove:Clean()
		task.spawn(bindCharacter, character, characterTrove)
	end
	trove:Connect(player.CharacterAdded, onCharacter)
	trove:Connect(player.CharacterRemoving, function()
		characterTrove:Clean()
	end)
	if player.Character then
		onCharacter(player.Character)
	end
	trove:Connect(Players.PlayerRemoving, function(leaving: Player)
		if leaving == player then
			trove:Destroy()
		end
	end)
end

function WeaponHoldGripController.Start()
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
end

return WeaponHoldGripController
