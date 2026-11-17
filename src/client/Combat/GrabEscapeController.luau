--[[
	GrabEscapeController

	While a zombie holds the local player (Shared.Combat.GrabHold, a Grab
	attack), a prompt pops in under the middle of the screen: "GRABBED!",
	how to break free on this device (mash Space or click, mash A, tap fast),
	and a bar with the seconds until it lets go anyway. Every press fills the
	bar a step (the hold's presses fill it) and punches the prompt; the bar
	slowly drains. Full, the player breaks free (GrabHold.Escape) and it pops
	away. It also goes when the hold ends on its own, and dying ends the hold.

	Reads from Studio: Main.GrabEscape (a hidden CanvasGroup with a UIScale, a
	Title and a Hint TextLabel, and Bar{Fill, TimeText}). Tunables:
	CombatConfig.GRAB_ESCAPE.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

--//Configs
local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)

--//Packages
local InputDevice = require(ReplicatedStorage.Shared.Packages.InputDevice)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Controllers
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local UIRef = require(script.Parent.Parent.UI.UIRef)

--//Modules
local GrabHold = require(ReplicatedStorage.Shared.Combat.GrabHold)

local CONFIG = CombatConfig.GRAB_ESCAPE

local localPlayer = Players.LocalPlayer

local GrabEscapeController = {}

local function isPress(input: InputObject): boolean
	local inputType = input.UserInputType
	if inputType == Enum.UserInputType.MouseButton1 or inputType == Enum.UserInputType.Touch then
		return true
	end
	return table.find(CONFIG.KEYS, input.KeyCode) ~= nil
end

local function bindPrompt(prompt: CanvasGroup)
	local scale = prompt:FindFirstChildOfClass("UIScale")
	local title = prompt:WaitForChild("Title") :: TextLabel
	local hint = prompt:WaitForChild("Hint") :: TextLabel
	local track = prompt:WaitForChild("Bar")
	local fill = track:WaitForChild("Fill") :: Frame
	local timeText = track:WaitForChild("TimeText") :: TextLabel
	title.Text = CONFIG.TITLE
	prompt.Visible = false

	local tween: Tween? = nil
	local showing = false
	local progress = 0
	local perPress = 0.1
	local endsAt = 0
	local connections: { RBXScriptConnection } = {}

	local function scaleTo(to: number, seconds: number, style: Enum.EasingStyle): Tween?
		if tween then
			tween:Cancel()
		end
		if not scale then
			return nil
		end
		tween = TweenService:Create(scale, TweenInfo.new(seconds, style, Enum.EasingDirection.Out), { Scale = to })
		tween:Play()
		return tween
	end

	local function disconnect()
		for _, connection in connections do
			connection:Disconnect()
		end
		table.clear(connections)
	end

	local function update(dt: number)
		progress = math.max(progress - CONFIG.DRAIN_PER_SECOND * dt, 0)
		fill.Size = UDim2.fromScale(progress, 1)
		timeText.Text = TextTemplate.Fill(CONFIG.TIME_TEXT, { seconds = string.format("%.1f", math.max(endsAt - os.clock(), 0)) })
	end

	local function press()
		progress += perPress
		SoundController.PlayLocalSound(CONFIG.PRESS_SOUND)
		if progress >= 1 then
			GrabHold.Escape()
			return
		end
		if scale then
			scale.Scale = CONFIG.PUNCH_SCALE
			scaleTo(1, CONFIG.PUNCH_TIME, Enum.EasingStyle.Quad)
		end
	end

	local function hide()
		if not showing then
			return
		end
		showing = false
		disconnect()
		local closing = scaleTo(CONFIG.POP_FROM_SCALE, CONFIG.POP_OUT_TIME, Enum.EasingStyle.Quad)
		if closing then
			closing.Completed:Once(function(state)
				if state == Enum.PlaybackState.Completed and not showing then
					prompt.Visible = false
				end
			end)
		else
			prompt.Visible = false
		end
	end

	GrabHold.Started:Connect(function(holdEndsAt: number, presses: number)
		disconnect()
		showing = true
		progress = 0
		perPress = 1 / math.max(presses, 1)
		endsAt = holdEndsAt
		hint.Text = CONFIG.HINTS[InputDevice.Current()]
		prompt.Visible = true
		if scale then
			scale.Scale = CONFIG.POP_FROM_SCALE
		end
		scaleTo(1, CONFIG.POP_IN_TIME, Enum.EasingStyle.Back)
		update(0)
		table.insert(connections, RunService.RenderStepped:Connect(update))
		-- Processed input counts too: a tap on a button is still a tap.
		table.insert(connections, UserInputService.InputBegan:Connect(function(input)
			if isPress(input) then
				press()
			end
		end))
		table.insert(connections, UserInputService.LastInputTypeChanged:Connect(function(inputType)
			local device = InputDevice.Of(inputType)
			if device then
				hint.Text = CONFIG.HINTS[device]
			end
		end))
	end)

	GrabHold.Ended:Connect(function(escaped: boolean)
		if escaped then
			SoundController.PlayLocalSound(CONFIG.FREE_SOUND)
		end
		hide()
	end)
end

local function watchCharacter(character: Model)
	GrabHold.Clear()
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if humanoid then
		humanoid.Died:Once(GrabHold.Clear)
	end
end

function GrabEscapeController.Start()
	localPlayer.CharacterAdded:Connect(watchCharacter)
	if localPlayer.Character then
		task.spawn(watchCharacter, localPlayer.Character)
	end
	UIRef.OnReady({ "Main", "GrabEscape" }, function(resolved)
		bindPrompt(resolved :: CanvasGroup)
	end)
end

return GrabEscapeController
