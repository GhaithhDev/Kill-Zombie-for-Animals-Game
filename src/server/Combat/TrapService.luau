--[[
	TrapService

	Players trapped in cages. A hazard with a Trap (the Cagebreaker's cage
	shower, through EncounterService) calls Trap: a cage from the hazard's
	Trap ({ AssetFolder, Asset, Lock }) is set on the ground round the
	player, who is stood on the ground and anchored there. The Player
	attribute Trapped tells their client, which locks movement and attacks
	and ignores throws and stuns (Shared.Combat.Trap); EncounterService skips
	their knockback. They can still be hurt.

	The cage's lock is a LockpickService lock of the Trap's Lock kind: anyone,
	the trapped player too, can pick it. Opened, the cage's Opened attribute
	plays the door flying off on every client (LockedCageEffects), the player
	is let go and can't be trapped again for IMMUNE_TIME. Dying, leaving or
	Release (the fight ended) lets go too, without the show.

	Reads Shared.Assets.BossAttacks.<AssetFolder>.<Asset> (see TrapConfig).
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

--//Configs
local LockpickConfig = require(ReplicatedStorage.Shared.Configs.LockpickConfig)
local TrapConfig = require(ReplicatedStorage.Shared.Configs.TrapConfig)

--//Services
local LockpickService = require(ServerScriptService.Server.Lockpick.LockpickService)

local AttackAssets = ReplicatedStorage.Shared.Assets.BossAttacks
local FOLDER_NAME = "Traps"

export type TrapSpec = { AssetFolder: string, Asset: string, Lock: string }

type Trap = {
	Cage: Model,
	Root: BasePart,
	Lock: LockpickService.Lock,
	Connections: { RBXScriptConnection },
}

local TrapService = {}

local traps: { [Player]: Trap } = {}
local folder: Folder

local function serverNow(): number
	return Workspace:GetServerTimeNow()
end

-- The ground under `position`, ignoring characters and attack props.
local function groundBelow(position: Vector3): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = { folder }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	params.FilterDescendantsInstances = exclude
	params.RespectCanCollide = true
	local hit = Workspace:Raycast(position, Vector3.new(0, -TrapConfig.GROUND_PROBE, 0), params)
	return if hit then hit.Position else position
end

local function cleanUp(player: Player, trap: Trap)
	traps[player] = nil
	for _, connection in trap.Connections do
		connection:Disconnect()
	end
	LockpickService.Remove(trap.Lock)
	if trap.Root.Parent then
		trap.Root.Anchored = false
	end
	player:SetAttribute(TrapConfig.ATTRIBUTE, nil)
end

local function onUnlocked(player: Player)
	local trap = traps[player]
	if not trap then
		return
	end
	cleanUp(player, trap)
	player:SetAttribute(TrapConfig.IMMUNE_ATTRIBUTE, serverNow() + TrapConfig.IMMUNE_TIME)
	trap.Cage:SetAttribute("Opened", true)
	task.delay(TrapConfig.CLEANUP_TIME, function()
		trap.Cage:Destroy()
	end)
end

function TrapService.IsTrapped(player: Player): boolean
	return traps[player] ~= nil
end

-- Locks `player` in a cage from `spec`. Ignored while they're trapped, dead
-- or still immune from the last one.
function TrapService.Trap(player: Player, spec: TrapSpec)
	if traps[player] then
		return
	end
	if (player:GetAttribute(TrapConfig.IMMUNE_ATTRIBUTE) or 0) > serverNow() then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local template = AttackAssets:FindFirstChild(spec.AssetFolder)
	template = template and template:FindFirstChild(spec.Asset)
	-- Checked before the player is held, so a broken cage can't leave them
	-- anchored with no lock to pick.
	local usable = template ~= nil
		and template:FindFirstChildWhichIsA("ProximityPrompt", true) ~= nil
		and LockpickConfig.Kinds[spec.Lock] ~= nil
	if not humanoid or humanoid.Health <= 0 or not root or not usable then
		if not usable then
			warn(`TrapService: BossAttacks.{spec.AssetFolder}.{spec.Asset} is missing, has no ProximityPrompt, or its Lock "{spec.Lock}" isn't a LockpickConfig kind`)
		end
		return
	end

	-- Stood on the ground, facing the way they were.
	local ground = groundBelow(root.Position)
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	if look.Magnitude < 0.01 then
		look = Vector3.new(0, 0, -1)
	end
	local standY = ground.Y + humanoid.HipHeight + root.Size.Y / 2
	root.Anchored = true
	character:PivotTo(CFrame.lookAt(Vector3.new(root.Position.X, standY, root.Position.Z), Vector3.new(root.Position.X, standY, root.Position.Z) + look.Unit))

	local cage = template:Clone() :: Model
	cage:PivotTo(CFrame.lookAt(ground, ground + look.Unit))
	cage:SetAttribute("TrappedUserId", player.UserId)
	cage.Parent = folder

	local prompt = cage:FindFirstChildWhichIsA("ProximityPrompt", true) :: ProximityPrompt
	local body = cage:FindFirstChild("Body") :: BasePart? or cage.PrimaryPart or root
	local trap: Trap = {
		Cage = cage,
		Root = root,
		Lock = LockpickService.Register(prompt, {
			Kind = spec.Lock,
			Anchor = body :: BasePart,
			OnUnlocked = function()
				onUnlocked(player)
			end,
		}),
		Connections = {},
	}
	traps[player] = trap
	player:SetAttribute(TrapConfig.ATTRIBUTE, true)

	local function letGo()
		if traps[player] == trap then
			cleanUp(player, trap)
			cage:Destroy()
		end
	end
	table.insert(trap.Connections, humanoid.Died:Connect(letGo))
	table.insert(trap.Connections, player.CharacterRemoving:Connect(letGo))
end

-- Lets `player` out with no show (their fight ended).
function TrapService.Release(player: Player)
	local trap = traps[player]
	if trap then
		cleanUp(player, trap)
		trap.Cage:Destroy()
	end
end

function TrapService.Init()
	folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	folder.Parent = Workspace
end

function TrapService.Start()
	Players.PlayerRemoving:Connect(TrapService.Release)
end

return TrapService
