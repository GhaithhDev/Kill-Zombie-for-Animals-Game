--[[
	WorldFilter

	What the combat code's "world" raycasts leave out: every player's
	character, and the parts enemy attacks put in the world (a boss's fences,
	straw bursts), which live in one folder, Workspace.EnemyAttackProps.

	Those props can be solid to players (a fence wall), and a part that can
	collide can always be queried, whatever its CanQuery says. Without this,
	shots would stop at them, shells would burst on them and enemies would be
	drawn standing on top of them. Used by EncounterContext (enemy ground),
	Projectiles and Explosives (what stops a shot) and Effects.Fling (where a
	flung corpse lands).
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local PROPS_FOLDER = "EnemyAttackProps"

local WorldFilter = {}

local folder: Folder? = nil

-- The folder enemy attack props go in, made on first use.
function WorldFilter.PropsFolder(): Folder
	if not folder or not folder.Parent then
		folder = Workspace:FindFirstChild(PROPS_FOLDER) :: Folder?
		if not folder then
			local made = Instance.new("Folder")
			made.Name = PROPS_FOLDER
			made.Parent = Workspace
			folder = made
		end
	end
	return folder :: Folder
end

-- Adds every player's character to `exclude`, and returns it. On its own
-- for the server, which has no props (and mustn't make the folder).
function WorldFilter.Characters(exclude: { Instance }): { Instance }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	return exclude
end

-- Adds every character and the props folder to `exclude`, and returns it.
-- Client only: it makes the folder.
function WorldFilter.Exclude(exclude: { Instance }): { Instance }
	WorldFilter.Characters(exclude)
	table.insert(exclude, WorldFilter.PropsFolder())
	return exclude
end

return WorldFilter
