--[[
	Debris

	Chunks thrown up into the air by an attack (Quake's ring, a smashed log or
	boulder, a volcano bursting out of the ground): copies of parts from
	Shared.Assets.BossAttacks.<folder> (Common/AttackAssets), tumbling on
	real physics, fading and gone on their own. They never collide or block
	anything, and live in the attack props folder (WorldFilter).
]]

--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local AttackAssets = require(script.Parent.AttackAssets)
local WorldFilter = require(ReplicatedStorage.Shared.Combat.WorldFilter)

local EnemyAttacksConfig = require(ReplicatedStorage.Shared.Configs.EnemyAttacksConfig)

local UP = Vector3.yAxis
local SPIN = EnemyAttacksConfig.Debris.SPIN

export type Settings = {
	-- Asset folder and the part names to pick from at random.
	Folder: string,
	Names: { string },
	-- Studs a second it's thrown up at, times a random share between
	-- SpeedMin and SpeedMax (default 0.7 and 1.3).
	Speed: number,
	SpeedMin: number?,
	SpeedMax: number?,
	-- Studs a second it flies outward, away from the middle (or a random way).
	Spread: number,
	-- Seconds it takes to fade and go.
	Life: number,
	-- Its size against the asset's (default 1).
	Scale: number?,
	-- Studs a second added to every chunk's flight (a log smashing forward).
	Push: Vector3?,
	-- Studs around its starting point it may start from (default 0).
	Scatter: number?,
}

local Debris = {}

local function random(): number
	return math.random() - 0.5
end

-- `count` chunks thrown from `origin`, each from a random point `ring` studs
-- out from it (0: from the middle) and flying outward from there.
function Debris.Throw(settings: Settings, origin: Vector3, ring: number, count: number)
	local scale = settings.Scale or 1
	local scatter = settings.Scatter or 0
	local low, high = settings.SpeedMin or 0.7, settings.SpeedMax or 1.3
	for _ = 1, count do
		local angle = math.random() * math.pi * 2
		local outward = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local chunk = AttackAssets.Clone(settings.Folder, settings.Names[math.random(#settings.Names)])
		chunk.Size *= scale
		chunk.Anchored = false
		chunk.CanCollide = false
		local start = origin + outward * ring + UP + Vector3.new(random(), random() + 0.5, random()) * scatter * 2
		chunk.CFrame = CFrame.new(start) * CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
		chunk.Parent = WorldFilter.PropsFolder()
		local speed = settings.Speed * (low + math.random() * (high - low))
		chunk.AssemblyLinearVelocity = UP * speed + outward * settings.Spread + (settings.Push or Vector3.zero)
		chunk.AssemblyAngularVelocity = Vector3.new(random(), random(), random()) * SPIN * 2
		TweenService:Create(chunk, TweenInfo.new(settings.Life, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 1 }):Play()
		task.delay(settings.Life, function()
			chunk:Destroy()
		end)
	end
end

return Debris
