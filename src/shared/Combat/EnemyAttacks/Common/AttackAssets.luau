--[[
	AttackAssets

	The parts enemy attacks show (a boss's pitchfork, fences, thrown straw),
	authored in Studio under ReplicatedStorage.Shared.Assets.BossAttacks, one
	folder per boss: an attack's AssetFolder names its folder. The templates
	sit at the origin, anchored, with collision, queries and touches off;
	each use clones one and sets what it needs.

	Reads from ReplicatedStorage.Shared.Assets.BossAttacks.<AssetFolder>.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AttackAssets = {}

local function folder(): Instance?
	local root = ReplicatedStorage.Shared.Assets:FindFirstChild("BossAttacks")
	return root
end

-- The template of class `className` (a ParticleEmitter for an effect
-- that's attached to the boss, say), or nil if it's missing.
function AttackAssets.FindOf(assetFolder: string, name: string, className: string): Instance?
	local root = folder()
	local holder = root and root:FindFirstChild(assetFolder)
	local template = holder and holder:FindFirstChild(name)
	return if template and template:IsA(className) then template else nil
end

-- The part template, or nil if it's missing.
function AttackAssets.Find(assetFolder: string, name: string): BasePart?
	return AttackAssets.FindOf(assetFolder, name, "BasePart") :: BasePart?
end

-- For a Validate: errors at load when a template of `className` is missing.
function AttackAssets.CheckOf(assetFolder: any, name: any, className: string, where: string)
	if typeof(assetFolder) ~= "string" or typeof(name) ~= "string" or not AttackAssets.FindOf(assetFolder, name, className) then
		error(`{where}: no {className} "{tostring(name)}" in Shared.Assets.BossAttacks.{tostring(assetFolder)}`)
	end
end

-- A fresh copy of a template of `className`.
function AttackAssets.CloneOf(assetFolder: string, name: string, className: string): Instance
	local template = AttackAssets.FindOf(assetFolder, name, className)
	assert(template, `AttackAssets: no {className} {name} in Shared.Assets.BossAttacks.{assetFolder}`)
	return template:Clone()
end

-- For an attack kind's Validate: errors at load when a template is missing,
-- rather than when the attack first plays.
function AttackAssets.Check(assetFolder: any, name: any, where: string)
	if typeof(assetFolder) ~= "string" or typeof(name) ~= "string" or not AttackAssets.Find(assetFolder, name) then
		error(`{where}: no part "{tostring(name)}" in Shared.Assets.BossAttacks.{tostring(assetFolder)}`)
	end
end

-- A fresh copy of the template.
function AttackAssets.Clone(assetFolder: string, name: string): BasePart
	local template = AttackAssets.Find(assetFolder, name)
	assert(template, `AttackAssets: no part {name} in Shared.Assets.BossAttacks.{assetFolder}`)
	return template:Clone()
end

return AttackAssets
