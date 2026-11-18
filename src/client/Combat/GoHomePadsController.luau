--[[
	GoHomePadsController

	The glowing "Go Home" platform at the far end of every area the party has
	cleared on this run (AreaRunClient). It rises a moment after the clear,
	bobs and turns, and stepping onto it takes the local player back to the
	safe zone: movement locks, the screen fades to white, the server moves the
	character (GoHomeService checks the area is cleared and the player is at
	the pad), and the screen fades back once they've arrived.

	The pads exist only on this client, like the locked walls. When the run
	resets (everyone home) they all go.

	Reads from Studio: Shared.Assets.GoHomePad (a Model whose PrimaryPart is
	the platform, pivot at its bottom centre, with its "Go Home" BillboardGui
	and glow inside), Main.ClearFlash (the full-screen white Frame), and
	Workspace.Map (the ground the pad stands on).
	Tunables: AreasConfig.GO_HOME.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

--//Configs
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local MovementLock = require(ReplicatedStorage.Shared.Packages.MovementLock)
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Controllers
local AreaRunClient = require(script.Parent.AreaRunClient)
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local GO_HOME = AreasConfig.GO_HOME
local FOLDER_NAME = "GoHomePads"
local LOCK_KEY = "GoHome"
local FLAT = Vector3.new(1, 0, 1)

local localPlayer = Players.LocalPlayer

type Pad = {
	Area: string,
	Model: Model,
	-- Its spot on the area box's floor, and where it rests: that spot raised
	-- or lowered onto the map's surface, once the map there has streamed in
	-- (Grounded).
	FloorSpot: CFrame,
	Rest: CFrame,
	Grounded: boolean,
	Radius: number,
	-- os.clock() when it starts rising and when it's up; it can't be used before.
	AppearAt: number,
	ReadyAt: number,
	-- A trip from it was refused while the player stood on it: it won't try
	-- again until they've stepped off.
	Resting: boolean,
}

local GoHomePadsController = {}

local pads: { [string]: Pad } = {}
local folder: Folder? = nil
local fader: Frame? = nil
-- True from stepping on a pad until the screen is back.
local leaving = false

local function livingRoot(): BasePart?
	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function padFolder(): Folder
	if not folder then
		local newFolder = Instance.new("Folder")
		newFolder.Name = FOLDER_NAME
		newFolder.Parent = Workspace
		folder = newFolder
	end
	return folder :: Folder
end

------------------------------------------------------------------------
-- Going home
------------------------------------------------------------------------

local function fade(frame: Frame, transparency: number, duration: number)
	local tween = TweenService:Create(frame, TweenInfo.new(duration, Enum.EasingStyle.Sine), {
		BackgroundTransparency = transparency,
	})
	tween:Play()
	tween.Completed:Wait()
end

-- Gone from the pad: the server moved the character (or it died on the way).
local function hasLeft(pad: Pad): boolean
	local root = livingRoot()
	return root == nil or ((root.Position - pad.Rest.Position) * FLAT).Magnitude > GO_HOME.ARRIVED_DISTANCE
end

local function goHome(pad: Pad)
	leaving = true
	MovementLock.Lock(LOCK_KEY)
	SoundController.PlayLocalSound(GO_HOME.TELEPORT_SOUND)

	local frame = fader
	if frame then
		frame.BackgroundTransparency = 1
		frame.Visible = true
		fade(frame, 0, GO_HOME.FADE_OUT_TIME)
	else
		task.wait(GO_HOME.FADE_OUT_TIME)
	end

	Net:RemoteEvent(RemoteConfig.Areas.GoHome.Name):FireServer(pad.Area)
	local giveUpAt = os.clock() + GO_HOME.ARRIVE_TIMEOUT
	while not hasLeft(pad) and os.clock() < giveUpAt do
		task.wait()
	end

	-- Still on the pad: the server refused (nowhere to send them, or they
	-- were knocked off during the fade). The pad rests until they step off,
	-- or standing there would fade the screen again and again.
	if not hasLeft(pad) then
		pad.Resting = true
	end
	MovementLock.Unlock(LOCK_KEY)
	if frame then
		fade(frame, 1, GO_HOME.FADE_IN_TIME)
		frame.Visible = false
	end
	leaving = false
end

------------------------------------------------------------------------
-- The pads
------------------------------------------------------------------------

-- The box's floor spot raised (or lowered) to the map's surface under it, so
-- the pad sits on the ground or on a floor decoration rather than in it. The
-- map may not have streamed in there yet; then the box's floor stands in.
-- Also says whether ground was found, so a pad placed before the map there
-- streamed in tries again once the player is near (step).
local function onGround(spot: CFrame): (CFrame, boolean)
	local map = Workspace:FindFirstChild("Map")
	if not map then
		return spot, false
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { map }
	local from = spot.Position + Vector3.new(0, GO_HOME.GROUND_PROBE_UP, 0)
	local hit = Workspace:Raycast(from, Vector3.new(0, -(GO_HOME.GROUND_PROBE_UP + GO_HOME.GROUND_PROBE_DOWN), 0), params)
	return if hit then spot + Vector3.new(0, hit.Position.Y - spot.Y, 0) else spot, hit ~= nil
end

local function build(template: Model, box: AreaRunClient.Box, delay: number): Pad
	local model = template:Clone()
	model.Name = `GoHomePad_{box.Area}`
	local floorSpot = AreasConfig.GoHomePadCFrame(box.Area, box.CFrame, box.Size)
	local rest, grounded = onGround(floorSpot)
	local primary = model.PrimaryPart
	local now = os.clock()
	local pad: Pad = {
		Area = box.Area,
		Model = model,
		FloorSpot = floorSpot,
		Rest = rest,
		Grounded = grounded,
		Radius = if primary then math.max(primary.Size.X, primary.Size.Z) / 2 else 4,
		AppearAt = now + delay,
		ReadyAt = now + delay + GO_HOME.APPEAR_TIME,
		Resting = false,
	}
	-- Parented as it starts rising (step), so it doesn't sit there at full size.
	if delay > 0 then
		task.delay(delay, function()
			if pads[box.Area] == pad then
				SoundController.PlayLocalSound(GO_HOME.APPEAR_SOUND)
			end
		end)
	end
	return pad
end

-- Brings the pads in line with the run: one at every cleared area, none
-- anywhere else. The one for the area cleared just now rises after
-- APPEAR_DELAY; the rest (a party's earlier clears) are simply there.
local function reconcile(template: Model, justCleared: string?)
	local cleared = AreaRunClient.GetCleared()
	local seen = {}
	for _, box in AreaRunClient.GetBoxes() do
		seen[box.Area] = true
		local pad = pads[box.Area]
		if cleared[box.Area] and not pad then
			pads[box.Area] = build(template, box, if box.Area == justCleared then GO_HOME.APPEAR_DELAY else 0)
		elseif not cleared[box.Area] and pad then
			pad.Model:Destroy()
			pads[box.Area] = nil
		end
	end
	for areaName, pad in pads do
		if not seen[areaName] then
			pad.Model:Destroy()
			pads[areaName] = nil
		end
	end
end

-- Every frame: each pad rises, bobs and turns, and the local player standing
-- on one that's up goes home.
local function step()
	local now = os.clock()
	local root = livingRoot()
	local camera = Workspace.CurrentCamera
	for _, pad in pads do
		if now < pad.AppearAt then
			continue
		end
		-- Far away: left where it is, unless it has never been shown.
		local far = camera ~= nil
			and (camera.CFrame.Position - pad.Rest.Position).Magnitude > GO_HOME.DRAW_DISTANCE
		if far and pad.Model.Parent ~= nil then
			continue
		end
		if not far and not pad.Grounded then
			pad.Rest, pad.Grounded = onGround(pad.FloorSpot)
		end
		local grown = math.clamp((now - pad.AppearAt) / GO_HOME.APPEAR_TIME, 0, 1)
		local scale = TweenService:GetValue(grown, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		local bob = math.sin(now / GO_HOME.BOB_PERIOD * math.pi * 2) * GO_HOME.BOB_HEIGHT
		local turn = CFrame.Angles(0, math.rad(GO_HOME.SPIN_SPEED) * now, 0)
		if grown < 1 or pad.Model:GetScale() ~= 1 then
			pad.Model:ScaleTo(math.max(scale, 0.01))
		end
		pad.Model:PivotTo(pad.Rest * CFrame.new(0, GO_HOME.HOVER_HEIGHT + GO_HOME.BOB_HEIGHT + bob, 0) * turn)
		if pad.Model.Parent == nil then
			pad.Model.Parent = padFolder()
		end

		if leaving or not root or now < pad.ReadyAt then
			continue
		end
		local offset = root.Position - pad.Rest.Position
		local onPad = (offset * FLAT).Magnitude <= pad.Radius + GO_HOME.TRIGGER_MARGIN
			and offset.Y >= 0
			and offset.Y <= GO_HOME.TRIGGER_HEIGHT
		if not onPad then
			pad.Resting = false
		elseif not pad.Resting then
			task.spawn(goHome, pad)
		end
	end
end

-- Every pad standing now (risen and placed), for anything pointing the player
-- home (the tutorial).
function GoHomePadsController.GetPads(): { Model }
	local standing = {}
	for _, pad in pads do
		if pad.Model.Parent and os.clock() >= pad.ReadyAt then
			table.insert(standing, pad.Model)
		end
	end
	return standing
end

function GoHomePadsController.Start()
	UIRef.OnReady({ "Main", "ClearFlash" }, function(frame)
		fader = frame :: Frame
	end)

	task.spawn(function()
		local template = ReplicatedStorage.Shared.Assets:WaitForChild("GoHomePad") :: Model
		AreaRunClient.Observe(function(justCleared: string?)
			reconcile(template, justCleared)
		end)
		RunService.Heartbeat:Connect(step)
	end)
end

return GoHomePadsController
