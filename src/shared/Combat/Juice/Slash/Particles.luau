--[[
	Particles

	The shards and flashes slashes throw (Effects.Slash.Sparks, .Flare and
	.Burst):
	emitted once from a throwaway attachment in Terrain, on the juice clock's
	time scale, and cleaned up after SlashConfig.PARTICLES.CLEANUP_AFTER.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local SlashConfig = require(ReplicatedStorage.Shared.Configs.SlashConfig)

--//Modules
local JuiceDirector = require(script.Parent.Parent.JuiceDirector)
local SlashAssets = require(script.Parent.SlashAssets)

local Particles = {}

local function emitter(name: string, cframe: CFrame): (ParticleEmitter?, Attachment?)
	local template = SlashAssets.Clone(name) :: ParticleEmitter?
	if not template then
		return nil, nil
	end
	local anchor = Instance.new("Attachment")
	anchor.WorldCFrame = cframe
	anchor.Parent = Workspace.Terrain
	template.TimeScale = JuiceDirector.TimeScale()
	template.Enabled = false
	template.Parent = anchor
	task.delay(SlashConfig.PARTICLES.CLEANUP_AFTER / math.max(0.05, JuiceDirector.TimeScale()), function()
		anchor:Destroy()
	end)
	return template, anchor
end

-- `count` shards bursting from `position`, white at the start and `color` as
-- they fly. With a `direction` they spray within `spread` degrees of it
-- (an emitter shoots along its attachment's Y); otherwise every way.
function Particles.Sparks(position: Vector3, color: Color3, count: number, direction: Vector3?, spread: number?)
	if count <= 0 then
		return
	end
	local cframe = CFrame.new(position)
	if direction and direction.Magnitude > 1e-3 then
		-- Y along the direction.
		cframe = CFrame.lookAt(position, position + direction) * CFrame.Angles(-math.pi / 2, 0, 0)
	end
	local sparks = emitter("Sparks", cframe)
	if not sparks then
		return
	end
	sparks.Color = ColorSequence.new(SlashConfig.CORE_COLOR, color)
	if direction then
		sparks.EmissionDirection = Enum.NormalId.Top
		sparks.SpreadAngle = Vector2.new(spread or 30, spread or 30)
	else
		sparks.SpreadAngle = Vector2.new(180, 180)
	end
	sparks:Emit(count)
end

-- One particle of emitter template `name` (the Flare star, the Burst spikes)
-- at `position`, `size` studs across at its biggest (the template's Size
-- curve, scaled), tinted from white toward `color` (or `color` throughout
-- when `solid`).
function Particles.Flash(name: string, position: Vector3, color: Color3, size: number, solid: boolean?)
	local flare = emitter(name, CFrame.new(position))
	if not flare then
		return
	end
	local keypoints = {}
	local peak = 0
	for _, keypoint in flare.Size.Keypoints do
		peak = math.max(peak, keypoint.Value)
	end
	local scale = if peak > 0 then size / peak else 1
	for _, keypoint in flare.Size.Keypoints do
		table.insert(keypoints, NumberSequenceKeypoint.new(keypoint.Time, keypoint.Value * scale, keypoint.Envelope * scale))
	end
	flare.Size = NumberSequence.new(keypoints)
	flare.Color = if solid then ColorSequence.new(color) else ColorSequence.new(SlashConfig.CORE_COLOR, color)
	flare:Emit(1)
end

return Particles
