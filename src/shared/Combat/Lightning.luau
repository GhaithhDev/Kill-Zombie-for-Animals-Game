--[[
	Lightning

	Draws a Chain gun's bolt on the client (FireModes/Chain): jagged neon
	lightning through a list of points (the muzzle, then each target it
	jumped to), a glow round a white-hot core (CombatConfig.CHAIN). It kinks
	every JAG_LENGTH studs, most in the middle of each stretch, flickers to a
	new shape halfway through its TIME, then fades, with a flash of light at
	each point it strikes. Effects only: nothing collides with it, hits or
	queries it. It runs on JuiceDirector's time scale, so it lingers in slow
	motion.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)

local JuiceDirector = require(script.Parent.Juice.JuiceDirector)

local CHAIN = CombatConfig.CHAIN
local LIGHT_BRIGHTNESS = 3

local Lightning = {}

local folder: Folder? = nil

local function getFolder(): Folder
	if not folder or not folder.Parent then
		folder = Instance.new("Folder")
		folder.Name = "Lightning"
		folder.Parent = Workspace
	end
	return folder :: Folder
end

-- The kinks of one jagged stretch from `a` to `b`: its ends stay put, and
-- the points between stray up to JAG_OFFSET to the side, most in the middle.
local function jag(a: Vector3, b: Vector3, random: Random): { Vector3 }
	local span = b - a
	local length = span.Magnitude
	local count = math.max(1, math.floor(length / CHAIN.JAG_LENGTH))
	local along = if length > 1e-3 then span / length else Vector3.yAxis
	local side = along:Cross(Vector3.yAxis)
	if side.Magnitude < 0.01 then
		side = along:Cross(Vector3.xAxis)
	end
	side = side.Unit
	local up = side:Cross(along).Unit

	local points = { a }
	for i = 1, count - 1 do
		local t = i / count
		local reach = CHAIN.JAG_OFFSET * math.sin(math.pi * t) * random:NextNumber()
		local angle = random:NextNumber() * 2 * math.pi
		table.insert(points, a + span * t + (side * math.cos(angle) + up * math.sin(angle)) * reach)
	end
	table.insert(points, b)
	return points
end

local function segment(from: Vector3, to: Vector3, width: number, color: Color3, parent: Instance)
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Size = Vector3.new(width, width, (to - from).Magnitude)
	part.CFrame = CFrame.lookAt((from + to) / 2, to)
	part.Parent = parent
	return part
end

-- A bolt through `points` (at least two).
function Lightning.Strike(points: { Vector3 })
	if #points < 2 then
		return
	end
	local bolt = Instance.new("Folder")
	bolt.Name = "Bolt"
	bolt.Parent = getFolder()
	local random = Random.new()

	local parts = {}
	local function build()
		for _, part in parts do
			part:Destroy()
		end
		table.clear(parts)
		for i = 1, #points - 1 do
			local kinks = jag(points[i], points[i + 1], random)
			for k = 1, #kinks - 1 do
				local a, b = kinks[k], kinks[k + 1]
				if (b - a).Magnitude > 1e-3 then
					table.insert(parts, segment(a, b, CHAIN.WIDTH, CHAIN.COLOR, bolt))
					table.insert(parts, segment(a, b, CHAIN.CORE_WIDTH, CHAIN.CORE_COLOR, bolt))
				end
			end
		end
	end
	build()

	-- A flash where it strikes each target (the muzzle has the gun's own).
	local lights = {}
	for i = 2, #points do
		local anchor = Instance.new("Attachment")
		anchor.WorldPosition = points[i]
		local light = Instance.new("PointLight")
		light.Color = CHAIN.COLOR
		light.Range = CHAIN.LIGHT_RANGE
		light.Brightness = LIGHT_BRIGHTNESS
		light.Shadows = false
		light.Parent = anchor
		anchor.Parent = Workspace.Terrain
		table.insert(lights, { Anchor = anchor, Light = light })
	end

	local elapsed = 0
	local flickered = false
	local connection
	connection = RunService.Heartbeat:Connect(function(dt)
		elapsed += dt * JuiceDirector.TimeScale()
		local progress = elapsed / CHAIN.TIME
		if progress >= 1 then
			connection:Disconnect()
			bolt:Destroy()
			for _, entry in lights do
				entry.Anchor:Destroy()
			end
			return
		end
		if not flickered and progress >= 0.5 then
			flickered = true
			build()
		end
		local fade = math.clamp((progress - 0.5) * 2, 0, 1)
		for _, part in parts do
			part.Transparency = fade
		end
		for _, entry in lights do
			entry.Light.Brightness = LIGHT_BRIGHTNESS * (1 - progress)
		end
	end)
end

return Lightning
