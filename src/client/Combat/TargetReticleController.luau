--[[
	TargetReticleController

	While auto-shoot is on (AutoShoot), a red reticle spins on the enemy
	auto-attack is locked on to (WeaponController.GetAutoTarget): a ring with
	four ticks and a dot, sized to the enemy up to an area zombie's size (so
	it never covers a whole boss), drawn over everything, gently
	breathing. It pops in each time it moves to a new target and hides when
	there's nothing in range, a Tool is in hand, or auto-shoot is off.

	It's a world-space BillboardGui sized in studs, so it shrinks with
	distance like the enemy does, adorned to an invisible anchored part that
	follows the middle of the enemy's model each frame.

	Reads from Studio: Shared.Assets.BillBoards.TargetReticle (a BillboardGui
	with a UIScale and a Spinner frame). Tunables: CombatConfig.TARGET_RETICLE.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

--//Configs
local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)
local EnemiesConfig = require(ReplicatedStorage.Shared.Configs.EnemiesConfig)

--//Controllers
local AutoShoot = require(script.Parent.AutoShoot)
local UIRef = require(script.Parent.Parent.UI.UIRef)
local WeaponController = require(script.Parent.WeaponController)

local RETICLE = CombatConfig.TARGET_RETICLE

local TargetReticleController = {}

-- The middle of what the enemy looks like and how wide it is, from its model;
-- its position (and Radius) when it has none on this client.
local function measure(target: any): (Vector3, number)
	local model = target.Model
	if typeof(model) == "Instance" and model:IsA("Model") and model.Parent then
		local box, size = model:GetBoundingBox()
		return box.Position, math.max(size.X, size.Z)
	end
	return target:GetPosition(), (target.Radius or 1) * 2
end

-- The widest it gets: its size on RETICLE.MAX_SIZE_ENEMY, measured from that
-- enemy's template at its fight Scale, so it follows if the zombies change.
local function maxSize(): number
	local config = EnemiesConfig.Items[RETICLE.MAX_SIZE_ENEMY]
	local template = config and ReplicatedStorage.Shared.Assets.Enemies:FindFirstChild(config.Model)
	if not (template and template:IsA("Model")) then
		warn(`TargetReticleController: no model for MAX_SIZE_ENEMY {RETICLE.MAX_SIZE_ENEMY}; the reticle has no cap`)
		return math.huge
	end
	local _, size = template:GetBoundingBox()
	return math.max(RETICLE.MIN_SIZE, math.max(size.X, size.Z) * (config.Scale or 1) * RETICLE.SIZE_SCALE)
end

function TargetReticleController.Start()
	local largest = maxSize()
	local template = ReplicatedStorage.Shared.Assets.BillBoards:WaitForChild("TargetReticle") :: BillboardGui

	local anchor = Instance.new("Part")
	anchor.Name = "TargetReticleAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one * 0.1

	local gui = template:Clone()
	gui.Adornee = anchor
	gui.Enabled = false
	gui.Parent = UIRef.PlayerGui()
	local spinner = gui:WaitForChild("Spinner") :: GuiObject
	local scale = gui:FindFirstChildOfClass("UIScale")

	local shown: any = nil
	local pop: Tween? = nil

	RunService.RenderStepped:Connect(function(dt)
		local target = if AutoShoot.IsOn() then WeaponController.GetAutoTarget() else nil
		if not target or not target.Alive then
			shown = nil
			gui.Enabled = false
			return
		end
		local centre, width = measure(target)
		local size = math.clamp(width * RETICLE.SIZE_SCALE, RETICLE.MIN_SIZE, largest)
		anchor.Position = centre
		if anchor.Parent ~= Workspace then
			anchor.Parent = Workspace
		end
		gui.Size = UDim2.fromScale(size, size)
		gui.Enabled = true
		spinner.Rotation = (spinner.Rotation + RETICLE.SPIN_SPEED * dt) % 360

		if target ~= shown then
			shown = target
			if scale then
				if pop then
					pop:Cancel()
				end
				scale.Scale = RETICLE.POP_FROM
				pop = TweenService:Create(scale, TweenInfo.new(RETICLE.POP_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
					Scale = 1,
				})
				pop:Play()
			end
		elseif scale and not (pop and pop.PlaybackState == Enum.PlaybackState.Playing) then
			scale.Scale = 1 + RETICLE.PULSE_SIZE * (0.5 + 0.5 * math.sin(os.clock() * RETICLE.PULSE_SPEED * math.pi * 2))
		end
	end)
end

return TargetReticleController
