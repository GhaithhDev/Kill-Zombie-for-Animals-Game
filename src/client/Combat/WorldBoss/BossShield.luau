--[[
	BossShield

	The world boss's shield while its objective is on, on this client: a
	glowing bubble (Shared.Assets.Effects.BossShield, a sphere part) round its
	model, sized to SHIELD_SCALE of its biggest side and breathing a little;
	and the drain beams from every cage still shut into it (each cage's
	DrainBeam, ending on the boss's BEAM_TARGET attachment), flickering; a
	DrainCore Beam inside a DrainBeam (a thin bright line) follows it. When
	the shield drops it shatters: a flash of the boss, sparks, a shake, a
	push and a crack. Update runs every frame with the boss's model (nil when
	there is none).

	Reads Workspace.WorldBossArena (the cages' DrainBeam, its DrainCore, and
	BeamStart; their look is authored on Shared.Assets.BossAttacks.
	Cagebreaker.RescueCage) and
	Shared.Assets.Effects.BossShield.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local WorldBossConfig = require(ReplicatedStorage.Shared.Configs.WorldBossConfig)

--//Modules
local Effects = require(ReplicatedStorage.Shared.Combat.Juice.Effects)
local JuiceDirector = require(ReplicatedStorage.Shared.Combat.Juice.JuiceDirector)
local Tint = require(ReplicatedStorage.Shared.Combat.Juice.Tint)

local JUICE = WorldBossConfig.JUICE
local WHITE = Color3.new(1, 1, 1)

local BossShield = {}

local bubble: BasePart? = nil
local bubbleModel: Model? = nil
local target: Attachment? = nil
local beamWidths: { [Beam]: { number } } = {}
-- Every rescue cage's drain beam (AddCage).
local beams: { [Model]: Beam } = {}

-- The attachment on the boss the beams end on (made on its root if the
-- model has none).
local function targetOf(model: Model): Attachment?
	if target and target.Parent and target:IsDescendantOf(model) then
		return target
	end
	local found = model:FindFirstChild(WorldBossConfig.BEAM_TARGET, true)
	if found and found:IsA("Attachment") then
		target = found
	elseif model.PrimaryPart then
		local made = Instance.new("Attachment")
		made.Name = WorldBossConfig.BEAM_TARGET
		made.Parent = model.PrimaryPart
		target = made
	end
	return target
end

local function removeBubble()
	if bubble then
		bubble:Destroy()
		bubble = nil
		bubbleModel = nil
	end
end

local function updateBubble(model: Model)
	if bubbleModel ~= model then
		removeBubble()
	end
	if not bubble then
		local template = ReplicatedStorage.Shared.Assets.Effects:FindFirstChild("BossShield") :: BasePart?
		if not template then
			return
		end
		local made = template:Clone()
		made.Anchored = true
		made.CanCollide = false
		made.CanQuery = false
		made.CanTouch = false
		made.Parent = Workspace
		bubble = made
		bubbleModel = model
	end
	local boxCFrame, boxSize = model:GetBoundingBox()
	local pulse = 1 + JUICE.SHIELD_PULSE * math.sin(os.clock() * JUICE.SHIELD_PULSE_SPEED * math.pi * 2)
	local size = math.max(boxSize.X, boxSize.Y, boxSize.Z) * JUICE.SHIELD_SCALE * pulse
	local shield = bubble :: BasePart
	shield.Size = Vector3.one * size
	shield.CFrame = CFrame.new(boxCFrame.Position)
end

-- Points every shut cage's beam at the boss and flickers it; an opened cage's
-- beam goes out.
local function updateBeams(model: Model?, shielded: boolean)
	local attachment = if model and shielded then targetOf(model) else nil
	for cage, beam in beams do
		local on = attachment ~= nil and cage:GetAttribute("Opened") ~= true
		beam.Attachment1 = if on then attachment else nil
		beam.Enabled = on
		local core = beam:FindFirstChild("DrainCore")
		if core and core:IsA("Beam") then
			core.Attachment0, core.Attachment1 = beam.Attachment0, beam.Attachment1
			core.Enabled = on
		end
		if on then
			local widths = beamWidths[beam]
			if not widths then
				widths = { beam.Width0, beam.Width1 }
				beamWidths[beam] = widths
			end
			local flicker = 1 + JUICE.BEAM_FLICKER * math.sin((os.clock() * JUICE.BEAM_FLICKER_SPEED + widths[1]) * math.pi * 2)
			beam.Width0 = widths[1] * flicker
			beam.Width1 = widths[2] * flicker
		end
	end
end

-- A rescue cage in the arena: its DrainBeam joins the ones pointed at the
-- boss until the cage is gone.
function BossShield.AddCage(cage: Model)
	local function add(beam: Instance)
		if beam:IsA("Beam") and beam.Name == "DrainBeam" and not beams[cage] then
			beams[cage] = beam
		end
	end
	local found = cage:FindFirstChild("DrainBeam", true)
	if found then
		add(found)
	end
	-- Its parts can replicate a moment after the cage itself.
	local arriving = cage.DescendantAdded:Connect(add)
	cage.Destroying:Connect(function()
		arriving:Disconnect()
		local beam = beams[cage]
		beams[cage] = nil
		if beam then
			beamWidths[beam] = nil
		end
	end)
end

-- The shield shatters on `model`.
function BossShield.Break(model: Model?)
	local at = if bubble then bubble.Position elseif model then model:GetPivot().Position else nil
	removeBubble()
	if model then
		Tint.Flash(model, WHITE, JUICE.SHIELD_BREAK_FLASH)
	end
	if at then
		Effects.Burst(at, JUICE.SHIELD_COLOR, JUICE.SHIELD_BREAK_PARTICLES)
	end
	JuiceDirector.Shake(JUICE.SHIELD_BREAK_SHAKE)
	local times = JUICE.SHIELD_BREAK_PUSH_TIMES
	JuiceDirector.Push(JUICE.SHIELD_BREAK_PUSH, times.In, times.Hold, times.Out)
	JuiceDirector.PlaySound(JUICE.SHIELD_BREAK_SOUND)
end

-- Every frame: the bubble and beams for the boss `model` (nil: none), with
-- the shield up or down.
function BossShield.Update(model: Model?, shielded: boolean)
	if model and shielded then
		updateBubble(model)
	else
		removeBubble()
	end
	updateBeams(model, shielded)
end

-- The fight is over: nothing of it stays.
function BossShield.Clear()
	removeBubble()
	table.clear(beamWidths)
	table.clear(beams)
	target = nil
end

return BossShield
