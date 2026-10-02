--[[
	KillOrbs

	Glowing orbs that burst out of a killed enemy, hang for a moment, then fly
	one after another into whoever killed it (EncounterConfig.JUICE.ORBS).
	Just for show. Orbs reaching the local player chime, each a little higher
	than the last while they keep coming. They move on JuiceDirector's time
	scale, so they slow down with slow motion.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local EncounterConfig = require(ReplicatedStorage.Shared.Configs.EncounterConfig)

local Effects = require(script.Parent.Effects)
local JuiceDirector = require(script.Parent.JuiceDirector)

local ORBS = EncounterConfig.JUICE.ORBS

type Orb = {
	Part: BasePart,
	Trail: Trail,
	Position: Vector3,
	Velocity: Vector3,
	Age: number,
	HomeAt: number,
	-- Seconds spent homing, which speeds it up.
	Homing: number,
	-- Where it's flying to, or nil once there's nowhere to go.
	Target: () -> Vector3?,
	IsLocal: boolean,
}

local KillOrbs = {}

local orbs: { Orb } = {}
local folder: Folder? = nil
local connection: RBXScriptConnection? = nil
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

local function collect(orb: Orb)
	if not orb.IsLocal then
		return
	end
	local now = os.clock()
	if now - lastPickupAt > ORBS.CHAIN_RESET then
		chain = 0
	end
	lastPickupAt = now
	JuiceDirector.PlaySound(ORBS.SOUND, nil, math.min(ORBS.PITCH_MAX, ORBS.PITCH_START + ORBS.PITCH_STEP * chain))
	chain += 1
	Effects.Burst(orb.Position, ORBS.COLOR, ORBS.PICKUP_PARTICLES)
end

local function remove(index: number)
	orbs[index].Part:Destroy()
	orbs[index] = orbs[#orbs]
	orbs[#orbs] = nil
end

-- Moves one orb. Returns false once it's done (collected, or gave up).
local function stepOrb(orb: Orb, dt: number): boolean
	orb.Age += dt
	if orb.Age > ORBS.MAX_LIFETIME then
		return false
	end

	if orb.Age < orb.HomeAt then
		-- The burst: flung out, slowing, sagging a little.
		orb.Velocity *= math.exp(-ORBS.DRAG * dt)
		orb.Velocity -= Vector3.yAxis * ORBS.GRAVITY * dt
	else
		local target = orb.Target()
		if not target then
			return false
		end
		orb.Trail.Enabled = true
		orb.Homing += dt
		local toTarget = target - orb.Position
		local speed = ORBS.HOME_SPEED + ORBS.HOME_ACCELERATION * orb.Homing
		if toTarget.Magnitude <= math.max(ORBS.PICKUP_RADIUS, speed * dt) then
			orb.Position = target
			collect(orb)
			return false
		end
		orb.Velocity = orb.Velocity:Lerp(toTarget.Unit * speed, math.min(1, ORBS.TURN * dt))
	end
	orb.Position += orb.Velocity * dt
	orb.Part.CFrame = CFrame.new(orb.Position)
	return true
end

local function step(dt: number)
	local scaled = dt * JuiceDirector.TimeScale()
	for index = #orbs, 1, -1 do
		if not stepOrb(orbs[index], scaled) then
			remove(index)
		end
	end
	if #orbs == 0 and connection then
		connection:Disconnect()
		connection = nil
	end
end

local function makeOrb(position: Vector3): (BasePart, Trail)
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.one * ORBS.SIZE
	part.Color = ORBS.COLOR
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
	trail.Color = ColorSequence.new(ORBS.COLOR)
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
-- returns nil. Only `isLocal` orbs chime.
function KillOrbs.Spawn(position: Vector3, count: number, target: () -> Vector3?, isLocal: boolean)
	for _ = 1, count do
		-- Outward and upward, any way round.
		local angle = math.random() * math.pi * 2
		local direction = Vector3.new(math.cos(angle), 1 + math.random(), math.sin(angle)).Unit
		local part, trail = makeOrb(position)
		table.insert(orbs, {
			Part = part,
			Trail = trail,
			Position = position,
			Velocity = direction * ORBS.BURST_SPEED * (0.6 + math.random() * 0.4),
			Age = 0,
			HomeAt = ORBS.HANG_TIME + math.random() * ORBS.HOME_STAGGER,
			Homing = 0,
			Target = target,
			IsLocal = isLocal,
		})
	end
	if not connection then
		connection = RunService.Heartbeat:Connect(step)
	end
end

return KillOrbs
