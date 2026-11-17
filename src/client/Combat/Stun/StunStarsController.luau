--[[
	StunStarsController

	Stars circle the head of anyone sitting dazed from a stun: the local
	player and every other player. Each one is detected by its stun animation
	(STUN.ANIMATION) starting on its Animator, since animations replicate on
	their own, so stuns need no remote. The stars pop in, orbit above the
	head as it sways, each bobbing and spinning, and pop away when the
	animation stops.

	Reads from Studio: Shared.Assets.Effects.StunStars, a Model of star
	parts (neon yellow copies of the CosmicStar mesh), each standing upright
	as authored; they spin about the vertical. Clones live under the camera:
	local, and nothing aims at them. Tunables: CombatConfig.STUN.STARS.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

--//Configs
local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)

--//Packages
local AnimationIds = require(ReplicatedStorage.Shared.Packages.AnimationIds)
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

local STUN = CombatConfig.STUN
local STARS = STUN.STARS

-- Rotation: the part's own turn as authored, kept as it spins.
type Star = { Part: BasePart, Size: Vector3, Rotation: CFrame }
type Ring = { Head: BasePart, Model: Model, Stars: { Star }, StartedAt: number }

-- What a star shrinks to, popped away (a part can't be sized to 0).
local TINY = 0.01

local StunStarsController = {}

local template: Model? = nil
local rings: { [Ring]: true } = {}
-- Each character's ring, so a re-stun during the last one's fade-out
-- replaces it rather than stacking a second.
local ringOf: { [Model]: Ring } = {}

-- The numeric id of the stun animation ("" until it resolves).
local function stunDigits(): string
	local id = AnimationIds.Resolve(STUN.ANIMATION)
	return id and string.match(id, "%d+") or ""
end

local function popStars(ring: Ring, toFull: boolean, seconds: number): Tween?
	local last
	for _, star in ring.Stars do
		local goal = if toFull then star.Size else star.Size * TINY
		local style = if toFull then Enum.EasingStyle.Back else Enum.EasingStyle.Quad
		last = TweenService:Create(star.Part, TweenInfo.new(seconds, style, Enum.EasingDirection.Out), { Size = goal })
		last:Play()
	end
	return last
end

local function buildRing(head: BasePart): Ring?
	if not template then
		return nil
	end
	local model = template:Clone()
	local stars = {}
	for _, part in model:GetChildren() do
		if part:IsA("BasePart") then
			part.Anchored = true
			table.insert(stars, { Part = part, Size = part.Size, Rotation = part.CFrame.Rotation })
			part.Size = part.Size * TINY
		end
	end
	model.Parent = Workspace.CurrentCamera
	local ring = { Head = head, Model = model, Stars = stars, StartedAt = os.clock() }
	popStars(ring, true, STARS.POP_IN_TIME)
	return ring
end

-- Places every ring's stars round its head, this frame (none far from the
-- camera: they'd be too small to see).
local function step()
	local now = os.clock()
	local camera = Workspace.CurrentCamera.CFrame.Position
	for ring in rings do
		local far = (ring.Head.Position - camera).Magnitude > STARS.DRAW_DISTANCE
		ring.Model.Parent = if far then nil else Workspace.CurrentCamera
		if far then
			continue
		end
		local center = ring.Head.Position + Vector3.new(0, STARS.HEIGHT, 0)
		local turned = math.rad(STARS.ORBIT_SPEED) * (now - ring.StartedAt)
		local count = #ring.Stars
		for i, star in ring.Stars do
			local angle = turned + (i - 1) * 2 * math.pi / count
			local bob = math.sin((now - ring.StartedAt) * STARS.BOB_RATE * 2 * math.pi + i) * STARS.BOB_HEIGHT
			local spin = math.rad(STARS.SPIN_SPEED * (now - ring.StartedAt) + i * 40)
			star.Part.CFrame = CFrame.new(center + Vector3.new(math.cos(angle) * STARS.RADIUS, bob, math.sin(angle) * STARS.RADIUS))
				* CFrame.Angles(0, spin, 0)
				* star.Rotation
		end
	end
end

local function removeRing(ring: Ring)
	if not rings[ring] then
		return
	end
	rings[ring] = nil
	for character, current in ringOf do
		if current == ring then
			ringOf[character] = nil
		end
	end
	local closing = popStars(ring, false, STARS.POP_OUT_TIME)
	if closing then
		closing.Completed:Once(function()
			ring.Model:Destroy()
		end)
	else
		ring.Model:Destroy()
	end
end

-- A stun animation started on `character`: stars until it stops or the
-- character goes.
local function onStunned(character: Model, track: AnimationTrack, trove)
	local head = character:FindFirstChild("Head")
	if not head or not head:IsA("BasePart") then
		return
	end
	local previous = ringOf[character]
	if previous then
		removeRing(previous)
	end
	local ring = buildRing(head)
	if not ring then
		return
	end
	rings[ring] = true
	ringOf[character] = ring
	-- The character going takes the ring with it.
	local function onCleaned()
		removeRing(ring)
	end
	trove:Add(onCleaned)
	local function onStopped()
		-- Already gone with the character (Pop can't run while it cleans).
		if not rings[ring] then
			return
		end
		trove:Pop(onCleaned)
		removeRing(ring)
	end
	track.Stopped:Once(onStopped)
	-- Stopped already, while the ring was built.
	if not track.IsPlaying then
		onStopped()
	end
end

local function bindCharacter(character: Model, trove)
	local humanoid = character:WaitForChild("Humanoid", 10)
	local animator = humanoid and humanoid:WaitForChild("Animator", 10) :: Animator?
	if not animator or not character.Parent then
		return
	end
	trove:Connect(animator.AnimationPlayed, function(track: AnimationTrack)
		local animation = track.Animation
		local digits = animation and string.match(animation.AnimationId, "%d+")
		if digits and digits == stunDigits() then
			onStunned(character, track, trove)
		end
	end)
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

function StunStarsController.Start()
	local effects = ReplicatedStorage.Shared.Assets:FindFirstChild("Effects")
	local found = effects and effects:FindFirstChild("StunStars")
	if not found or not found:IsA("Model") then
		warn("StunStarsController: Shared.Assets.Effects.StunStars is missing, so stuns show no stars")
		return
	end
	template = found

	RunService.RenderStepped:Connect(step)
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
end

return StunStarsController
