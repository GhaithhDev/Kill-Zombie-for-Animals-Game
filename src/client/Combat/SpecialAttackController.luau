--[[
	SpecialAttackController

	The special attack of the weapon in hand (SpecialAttacksConfig): E, the
	gamepad's Y or a tap on HUD.SpecialAttack sets it off when it's ready.
	Its kind (Shared.Combat.SpecialAttacks) plans it, the server is told
	(Combat.Special, with what teammates need to draw it), and it plays out
	at once: Run lands its strikes through WeaponController while Show draws
	it (SpecialSession). Teammates' specials arrive as Combat.SpecialUsed and
	only their Show plays here.

	The HUD button and the special are off while the player is home in the
	hub (the AtHome attribute): there's nothing to fight there.

	The HUD button reads the cooldown from the Player attributes the server
	keeps (READY_AT_ATTRIBUTE, COOLDOWN_ATTRIBUTE): its two looks switch with
	readiness (RaisedButton.SetReady), CooldownBar shrinks as the cooldown
	runs out, the label counts it down, and it pops with a sound when it's
	ready again. A press that can't go shakes it. Right after a use it shows
	the cooldown at once and waits for the server (AWAIT_SERVER_TIME); a
	Combat.SpecialRefused calls the special off.

	E is also every ProximityPrompt's key, so while a prompt is on screen E
	belongs to the prompt.

	Reads from StarterGui.HUD: SpecialAttack (a raised two-look TextButton:
	Main{ReadyColor, NotReadyColor, TextLabel}, ReadyShade/NotReadyShade,
	FreePos.CooldownBar, UIScale).
]]

--//Services
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

--//Configs
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local SpecialAttacksConfig = require(ReplicatedStorage.Shared.Configs.SpecialAttacksConfig)

--//Packages
local InputDevice = require(ReplicatedStorage.Shared.Packages.InputDevice)
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Modules
local Combat = ReplicatedStorage.Shared.Combat
local CombatCutscene = require(Combat.CombatCutscene)
local SpecialAttacks = require(Combat.SpecialAttacks)

--//Controllers
local HUDGate = require(script.Parent.Parent.UI.HUDGate)
local IntroGate = require(script.Parent.Parent.UI.IntroGate)
local RaisedButton = require(script.Parent.Parent.UI.RaisedButton)
local RemoteWeaponsController = require(script.Parent.RemoteWeaponsController)
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local SpecialSession = require(script.Parent.SpecialSession)
local UIRef = require(script.Parent.Parent.UI.UIRef)
local WeaponController = require(script.Parent.WeaponController)

local localPlayer = Players.LocalPlayer
local Kinds = SpecialAttacks.Kinds

local SpecialAttackController = {}

-- The user's special playing out now, if any.
local active = nil
-- After a use: until when the button waits for the server's answer, and the
-- ready time it shows meanwhile (server time).
local awaitUntil = 0
local predictedReadyAt = 0
-- ProximityPrompts on screen, which E belongs to.
local promptsShown: { [ProximityPrompt]: true } = {}

local denyFeedback: () -> () = function() end

local function serverNow(): number
	return Workspace:GetServerTimeNow()
end

-- Home in the hub (the AtHome attribute AreaRunService keeps), where the
-- button is hidden and the special can't be used.
local function isHome(): boolean
	return localPlayer:GetAttribute(AreasConfig.RUN.HOME_ATTRIBUTE) == true
end

local function equippedSpecial(): any?
	local weaponId = localPlayer:GetAttribute("EquippedWeapon")
	return weaponId and SpecialAttacksConfig.Items[weaponId]
end

-- Server time the special is ready again.
local function readyAt(): number
	local fromServer = localPlayer:GetAttribute(SpecialAttacksConfig.READY_AT_ATTRIBUTE) or 0
	if os.clock() < awaitUntil then
		return math.max(fromServer, predictedReadyAt)
	end
	return fromServer
end

local function isReady(): boolean
	return serverNow() >= readyAt()
end

-- Runs both halves of a session; ends it once both are done.
local function play(session, kind, show)
	local pending = 2
	local function finish()
		pending -= 1
		if pending == 0 then
			session:End()
		end
	end
	local function guarded(fn, label: string)
		local ok, err = pcall(fn, session, show)
		if not ok then
			warn(`SpecialAttack {session.WeaponId} {label} failed: {err}`)
		end
		finish()
	end
	task.spawn(guarded, kind.Show or function() end, "Show")
	if session.IsLocal then
		guarded(kind.Run, "Run")
	else
		finish()
	end
end

local function use()
	local weapon = WeaponController.GetWeapon()
	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local special = weapon and SpecialAttacksConfig.Items[weapon.Id]
	if
		active
		or not special
		or not humanoid
		or not root
		or not isReady()
		or not WeaponController.CanUse()
		-- The server refuses a weapon held for less than EQUIP_DELAY.
		or WeaponController.EquippedFor() < CombatConfig.EQUIP_DELAY
		or IntroGate.IsActive()
		or CombatCutscene.IsActive()
		or isHome()
	then
		denyFeedback()
		return
	end

	local kind = Kinds[special.Kind]
	local session = SpecialSession.Local(weapon, character :: Model, humanoid :: Humanoid, root :: BasePart)
	local ok, show = pcall(function()
		return if kind.Plan then kind.Plan(session) else {}
	end)
	if not ok then
		warn(`SpecialAttack {weapon.Id} Plan failed: {show}`)
		session:End()
		return
	end
	Net:RemoteEvent(RemoteConfig.Combat.Special.Name):FireServer(weapon.Id, show)
	awaitUntil = os.clock() + SpecialAttacksConfig.AWAIT_SERVER_TIME
	predictedReadyAt = serverNow() + special.Cooldown

	active = session
	task.spawn(function()
		-- In the spawned thread: loading the track can wait on a fresh Animator.
		session:PlayAnimation()
		play(session, kind, show)
		if active == session then
			active = nil
		end
	end)
end

local function onSpecialUsed(userId: number, weaponId: string, show: any)
	local player = Players:GetPlayerByUserId(userId)
	local special = SpecialAttacksConfig.Items[weaponId]
	local character = player and player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not special or not root or player == localPlayer then
		return
	end
	local kind = Kinds[special.Kind]
	if not kind.Show then
		return
	end
	local weapon = RemoteWeaponsController.WeaponOf(player :: Player)
	if weapon and weapon.Id ~= weaponId then
		weapon = nil
	end
	local session = SpecialSession.Remote(weaponId, weapon, character :: Model, root :: BasePart)
	task.spawn(play, session, kind, if typeof(show) == "table" then show else {})
end

------------------------------------------------------------------------
-- HUD
------------------------------------------------------------------------

local function labelFor(special, remaining: number): string
	if remaining > 0 then
		return TextTemplate.Fill(SpecialAttacksConfig.LABEL.COOLDOWN, {
			name = special.Name,
			seconds = math.ceil(remaining),
		})
	end
	local device = InputDevice.Current()
	local template = if device == "Gamepad"
		then SpecialAttacksConfig.LABEL.GAMEPAD
		elseif device == "Touch" then SpecialAttacksConfig.LABEL.TOUCH
		else SpecialAttacksConfig.LABEL.KEYBOARD
	return TextTemplate.Fill(template, { key = SpecialAttacksConfig.KEY.Name, name = special.Name })
end

local function bindButton(button: GuiButton)
	local main = button:FindFirstChild("Main") :: GuiObject
	local bar = button:FindFirstChild("CooldownBar", true) :: GuiObject?
	local scale = button:FindFirstChildOfClass("UIScale")
	local barHeight = if bar then bar.Size.Y else UDim.new(1, 0)
	local mainPosition = main.Position
	local wasReady: boolean? = nil
	local lastText = ""

	local function pop()
		if not scale then
			return
		end
		scale.Scale = SpecialAttacksConfig.READY_POP_SCALE
		TweenService:Create(
			scale,
			TweenInfo.new(SpecialAttacksConfig.READY_POP_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Scale = 1 }
		):Play()
	end

	denyFeedback = function()
		local shake = SpecialAttacksConfig.DENY_SHAKE
		local step = SpecialAttacksConfig.DENY_TIME / 4
		task.spawn(function()
			for _, offset in { shake, -shake, shake / 2, 0 } do
				main.Position = mainPosition + UDim2.fromOffset(offset, 0)
				task.wait(step)
			end
			main.Position = mainPosition
		end)
	end

	button.Activated:Connect(use)

	local shown: boolean? = nil
	RunService.Heartbeat:Connect(function()
		local special = equippedSpecial()
		-- Hidden in the hub: specials are for fights.
		local show = special ~= nil and not isHome()
		if show ~= shown then
			shown = show
			HUDGate.SetVisible(button, show)
		end
		if not special then
			return
		end
		local remaining = math.max(0, readyAt() - serverNow())
		local cooldown = localPlayer:GetAttribute(SpecialAttacksConfig.COOLDOWN_ATTRIBUTE) or special.Cooldown
		local ready = remaining <= 0
		if bar then
			bar.Visible = not ready
			bar.Size = UDim2.new(math.clamp(remaining / math.max(cooldown, 0.01), 0, 1), 0, barHeight.Scale, barHeight.Offset)
		end
		if ready ~= wasReady then
			RaisedButton.SetReady(button, ready)
			if ready and wasReady == false then
				pop()
				SoundController.PlayLocalSound(SpecialAttacksConfig.READY_SOUND)
			end
			wasReady = ready
		end
		local text = labelFor(special, remaining)
		if text ~= lastText then
			lastText = text
			RaisedButton.SetText(button, text)
		end
	end)
end

------------------------------------------------------------------------
-- Input
------------------------------------------------------------------------

local function bindInput()
	ProximityPromptService.PromptShown:Connect(function(prompt)
		promptsShown[prompt] = true
	end)
	ProximityPromptService.PromptHidden:Connect(function(prompt)
		promptsShown[prompt] = nil
	end)

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then
			return
		end
		if input.KeyCode == SpecialAttacksConfig.KEY then
			-- A prompt on screen takes E.
			for prompt in promptsShown do
				if prompt.Parent and prompt.Enabled then
					return
				end
				promptsShown[prompt] = nil
			end
			use()
		elseif input.KeyCode == SpecialAttacksConfig.GAMEPAD_KEY then
			use()
		end
	end)
end

function SpecialAttackController.Start()
	bindInput()
	Net:Connect(RemoteConfig.Combat.SpecialUsed.Name, onSpecialUsed)
	Net:Connect(RemoteConfig.Combat.SpecialRefused.Name, function(weaponId: string)
		awaitUntil = 0
		if active and active.WeaponId == weaponId then
			active:End(true)
			active = nil
		end
	end)
	localPlayer:GetAttributeChangedSignal(SpecialAttacksConfig.READY_AT_ATTRIBUTE):Connect(function()
		-- The server answered.
		awaitUntil = 0
	end)
	localPlayer.CharacterRemoving:Connect(function()
		if active then
			active:End(true)
			active = nil
		end
	end)
	UIRef.OnReady({ "HUD", "SpecialAttack" }, function(resolved)
		bindButton(resolved :: GuiButton)
	end)
end

return SpecialAttackController
