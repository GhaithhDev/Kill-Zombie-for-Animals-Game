--[[
	KillOrbs

	Glowing orbs that burst out of a killed enemy, hang for a moment, then fly
	one after another into whoever killed it (EncounterConfig.JUICE.ORBS).
	Just for show. Orbs reaching the local player chime, each a little higher
	than the last while they keep coming. They fly on Homing (the same flight
	the cage reveal's animal takes), so they slow down with slow motion.

	A caller can restyle them (Style: another Color): the kill's Cash coins
	(KillCashController) are gold orbs.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local EncounterConfig = require(ReplicatedStorage.Shared.Configs.EncounterConfig)

local Effects = require(script.Parent.Effects)
local Homing = require(script.Parent.Homing)
local JuiceDirector = require(script.Parent.JuiceDirector)

local ORBS = EncounterConfig.JUICE.ORBS

local KillOrbs = {}

local folder: Folder? = nil
local chain = 0
local lastPickupAt = 0

local function getFolder(): Folder
	if not folder or not folder.Parent then
		local newFolder = Instance.new("Folder")
		newFolder.Name = "KillOrbs"
		newFolder.Parent = Workspace
		folder = newFolder
	end
	return folder :: Folder
end

export type Style = {
	Color: Color3?,
}

local function collect(position: Vector3, color: Color3)
	local now = os.clock()
	if now - lastPickupAt > ORBS.CHAIN_RESET then
		chain = 0
	end
	lastPickupAt = now
	JuiceDirector.PlaySound(ORBS.SOUND, nil, math.min(ORBS.PITCH_MAX, ORBS.PITCH_START + ORBS.PITCH_STEP * chain))
	chain += 1
	Effects.Burst(position, color, ORBS.PICKUP_PARTICLES)
end

local function makeOrb(position: Vector3, color: Color3): (BasePart, Trail)
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.one * ORBS.SIZE
	part.Color = color
	part.Material = Enum.Material.Neon
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.CFrame = CFrame.new(position)

	local top = Instance.new("Attachment")
	top.Position = Vector3.new(0, ORBS.SIZE / 2, 0)
	top.Parent = part
	local bottom = Instance.new("Attachment")
	bottom.Position = Vector3.new(0, -ORBS.SIZE / 2, 0)
	bottom.Parent = part
	local trail = Instance.new("Trail")
	trail.Attachment0 = top
	trail.Attachment1 = bottom
	trail.Color = ColorSequence.new(color)
	trail.LightEmission = 1
	trail.Lifetime = ORBS.TRAIL_LIFETIME
	trail.Transparency = NumberSequence.new(0.2, 1)
	trail.WidthScale = NumberSequence.new(1, 0)
	-- Only while homing, so the burst doesn't smear.
	trail.Enabled = false
	trail.Parent = part

	part.Parent = getFolder()
	return part, trail
end

-- Bursts `count` orbs out of `position`. They fly to whatever `target`
-- returns (each frame, so it can follow a moving player), and fade away if it
-- returns nil. Only `isLocal` orbs chime. `style` restyles them.
function KillOrbs.Spawn(position: Vector3, count: number, target: () -> Vector3?, isLocal: boolean, style: Style?)
	local color = style and style.Color or ORBS.COLOR
	for _ = 1, count do
		-- Outward and upward, any way round.
		local angle = math.random() * math.pi * 2
		local direction = Vector3.new(math.cos(angle), 1 + math.random(), math.sin(angle)).Unit
		local part, trail = makeOrb(position, color)
		Homing.Launch({
			Settings = ORBS,
			HangTime = ORBS.HANG_TIME + math.random() * ORBS.HOME_STAGGER,
			Position = position,
			Velocity = direction * ORBS.BURST_SPEED * (0.6 + math.random() * 0.4),
			Target = target,
			Move = function(at: Vector3)
				part.CFrame = CFrame.new(at)
			end,
			StartHoming = function()
				trail.Enabled = true
			end,
			Arrive = function(at: Vector3)
				part:Destroy()
				if isLocal then
					collect(at, color)
				end
			end,
			GiveUp = function()
				part:Destroy()
			end,
		})
	end
end

return KillOrbs
