--[[
	Fx

	The pieces special attacks are drawn with, for their Show (the user's own
	client and teammates' alike): flat neon rings and discs on the ground,
	neon lines between two points, glowing balls, and sounds and shakes that
	only reach a camera near them when the special is someone else's.

	Everything is an anchored, non-colliding, non-queryable part in
	Workspace.EnemyAttackProps (WorldFilter.PropsFolder), so world raycasts
	and hit checks never see it. A part made with a `trove` goes when that
	special's view ends; the self-fading ones clean themselves up.
	Look values: SpecialAttacksConfig.LOOK.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

--//Configs
local SpecialAttacksConfig = require(ReplicatedStorage.Shared.Configs.SpecialAttacksConfig)

--//Modules
local Combat = script.Parent.Parent.Parent
local Explosives = require(Combat.Explosives)
local JuiceDirector = require(Combat.Juice.JuiceDirector)
local WorldFilter = require(Combat.WorldFilter)

local LOOK = SpecialAttacksConfig.LOOK
local UP = Vector3.yAxis
-- A cylinder lies along X; this stands it on its round face.
local FLAT_CYLINDER = CFrame.Angles(0, 0, math.pi / 2)

local Fx = {}

export type View = {
	IsLocal: boolean,
	Root: BasePart,
	-- Where the gun's shots leave from (SpecialSession:Muzzle).
	Muzzle: (self: any) -> Vector3,
}

-- An anchored neon part that touches nothing.
function Fx.Part(color: Color3, size: Vector3, cframe: CFrame, shape: Enum.PartType?, trove: any?): BasePart
	local part = Instance.new("Part")
	part.Name = "SpecialFx"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Shape = shape or Enum.PartType.Block
	part.Size = size
	part.CFrame = cframe
	part.Parent = WorldFilter.PropsFolder()
	if trove then
		trove:Add(part)
	end
	return part
end

-- Tweens `part` to `goal` over `time` and destroys it after.
function Fx.FadeOut(part: BasePart, time: number, goal: { [string]: any }?)
	local tweenGoal = goal or {}
	tweenGoal.Transparency = 1
	TweenService:Create(part, TweenInfo.new(time, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), tweenGoal):Play()
	task.delay(time, function()
		part:Destroy()
	end)
end

-- Where the ground is under `point`.
function Fx.Ground(point: Vector3): Vector3
	return Explosives.GroundUnder(point)
end

-- The CFrame of a flat disc centred on `center`, lying on the ground.
function Fx.DiscCFrame(center: Vector3): CFrame
	return CFrame.new(center + UP * LOOK.RING_LIFT) * FLAT_CYLINDER
end

-- A flat disc `radius` wide on the ground at `center`, staying until the
-- trove cleans it (or the caller moves and fades it).
function Fx.Disc(center: Vector3, radius: number, color: Color3, transparency: number, trove: any?): BasePart
	local disc = Fx.Part(color, Vector3.new(LOOK.RING_THICKNESS, radius * 2, radius * 2), Fx.DiscCFrame(center), Enum.PartType.Cylinder, trove)
	disc.Transparency = transparency
	return disc
end

-- A ring swelling from a fifth of `radius` to all of it on the ground at
-- `center`, fading over `time`.
function Fx.Ring(center: Vector3, radius: number, color: Color3, time: number)
	local disc = Fx.Disc(center, radius * LOOK.RING_START_SHARE, color, LOOK.RING_TRANSPARENCY)
	Fx.FadeOut(disc, time, { Size = Vector3.new(LOOK.RING_THICKNESS, radius * 2, radius * 2) })
end

-- Places a block as a line `width` thick from `from` to `to`.
function Fx.PlaceLine(part: BasePart, from: Vector3, to: Vector3, width: number)
	local length = math.max((to - from).Magnitude, 0.05)
	part.Size = Vector3.new(width, width, length)
	part.CFrame = CFrame.lookAt((from + to) / 2, to)
end

-- A neon line from `from` to `to` that thins to nothing over `time`.
function Fx.Line(from: Vector3, to: Vector3, width: number, color: Color3, time: number): BasePart
	local part = Fx.Part(color, Vector3.one, CFrame.identity)
	Fx.PlaceLine(part, from, to, width)
	Fx.FadeOut(part, time, { Size = Vector3.new(0, 0, part.Size.Z) })
	return part
end

-- 1 near the camera, falling to 0 at HEAR_RANGE.
local function nearness(position: Vector3): number
	local camera = Workspace.CurrentCamera
	if not camera then
		return 0
	end
	return math.clamp(1 - (camera.CFrame.Position - position).Magnitude / LOOK.HEAR_RANGE, 0, 1)
end

-- Plays a sound for the special: always for the user's own, near the camera
-- for a teammate's. Returns the Sound playing, for a loop to stop later.
function Fx.Sound(view: View, sound: any, position: Vector3?): Sound?
	if sound == nil then
		return nil
	end
	if not view.IsLocal and nearness(position or view.Root.Position) <= 0 then
		return nil
	end
	return JuiceDirector.PlaySound(sound)
end

-- Shakes the camera: fully for the user's own special, by distance for a
-- teammate's.
function Fx.Shake(view: View, amount: number?, position: Vector3?)
	if not amount or amount <= 0 then
		return
	end
	local scale = if view.IsLocal then 1 else nearness(position or view.Root.Position) * LOOK.TEAMMATE_SHAKE
	if scale > 0 then
		JuiceDirector.Shake(amount * scale)
	end
end

-- Stops a looped sound Fx.Sound started.
function Fx.StopSound(sound: Sound?)
	if sound and sound.Parent and sound.IsPlaying then
		JuiceDirector.StopSound(sound, LOOK.LOOP_FADE)
	end
end

-- Pushes the user's camera `studs` in and back (the LOOK push timings).
function Fx.Push(studs: number?)
	if studs and studs > 0 then
		JuiceDirector.Push(studs, LOOK.PUSH_IN, LOOK.PUSH_HOLD, LOOK.PUSH_OUT)
	end
end

return Fx
