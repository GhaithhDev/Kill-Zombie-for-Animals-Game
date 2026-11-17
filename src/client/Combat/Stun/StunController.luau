--[[
	StunController

	While the local player is stunned (Shared.Combat.Stun) a bar pops in
	under the middle of the screen, "STUNNED!" over it, filling up to the
	moment they can move again with the seconds left on it; then it pops away
	with a sound. A stun pushed out by a second hit carries on in the same bar.
	Every stun shows it, however short: a player who can't move always sees
	why. The one exception is a stun that shows its own bar (a grab's escape
	bar, GrabHold).

	Also plays the throws the server applies itself (Combat.Thrown, from
	KnockbackService) through LocalKnockback, and clears the stun when the
	character dies or respawns. The dazed sit and the stars are
	StunPoseController and StunStarsController.

	Reads from Studio: Main.StunBar (a hidden CanvasGroup with a UIScale, a
	Title TextLabel and Bar{Fill, TimeText}). Tunables: CombatConfig.STUN.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

--//Configs
local CombatConfig = require(ReplicatedStorage.Shared.Configs.CombatConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Controllers
local SoundController = require(script.Parent.Parent.Parent.Sound.SoundController)
local UIRef = require(script.Parent.Parent.Parent.UI.UIRef)

--//Modules
local LocalKnockback = require(ReplicatedStorage.Shared.Combat.Hazards.LocalKnockback)
local Stun = require(ReplicatedStorage.Shared.Combat.Stun)

local STUN = CombatConfig.STUN

local localPlayer = Players.LocalPlayer

local StunController = {}

local function watchCharacter(character: Model)
	Stun.Clear()
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if humanoid then
		humanoid.Died:Once(Stun.Clear)
	end
end

local function bindBar(bar: CanvasGroup)
	local scale = bar:FindFirstChildOfClass("UIScale")
	local title = bar:WaitForChild("Title") :: TextLabel
	local track = bar:WaitForChild("Bar")
	local fill = track:WaitForChild("Fill") :: Frame
	local timeText = track:WaitForChild("TimeText") :: TextLabel
	title.Text = STUN.TITLE
	bar.Visible = false

	local tween: Tween? = nil
	local renderConnection: RBXScriptConnection? = nil
	local showing = false

	local function pop(to: number, seconds: number, style: Enum.EasingStyle): Tween?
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

	local function update()
		local startedAt, endsAt = Stun.Window()
		local now = os.clock()
		local total = math.max(endsAt - startedAt, 1e-3)
		fill.Size = UDim2.fromScale(math.clamp((now - startedAt) / total, 0, 1), 1)
		timeText.Text = TextTemplate.Fill(STUN.TIME_TEXT, { seconds = string.format("%.1f", math.max(endsAt - now, 0)) })
	end

	local function hide()
		if not showing then
			return
		end
		showing = false
		if renderConnection then
			renderConnection:Disconnect()
			renderConnection = nil
		end
		fill.Size = UDim2.fromScale(1, 1)
		local closing = pop(STUN.POP_FROM_SCALE, STUN.POP_OUT_TIME, Enum.EasingStyle.Quad)
		if closing then
			closing.Completed:Once(function(state)
				if state == Enum.PlaybackState.Completed and not showing then
					bar.Visible = false
				end
			end)
		else
			bar.Visible = false
		end
	end

	Stun.Changed:Connect(function(_startedAt: number, endsAt: number, barHidden: boolean)
		if endsAt == 0 or barHidden then
			local character = localPlayer.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			-- Not as a death clears it.
			if showing and endsAt == 0 and humanoid and humanoid.Health > 0 then
				SoundController.PlayLocalSound(STUN.FREE_SOUND)
			end
			hide()
			return
		end
		if showing then
			return
		end
		showing = true
		bar.Visible = true
		if scale then
			scale.Scale = STUN.POP_FROM_SCALE
		end
		pop(1, STUN.POP_IN_TIME, Enum.EasingStyle.Back)
		update()
		renderConnection = RunService.RenderStepped:Connect(update)
	end)
end

function StunController.Start()
	Net:Connect(RemoteConfig.Combat.Thrown.Name, function(fromX: number, fromZ: number, force: number, up: number, stun: number)
		LocalKnockback.Apply(Vector3.new(fromX, 0, fromZ), force, up, stun)
	end)

	localPlayer.CharacterAdded:Connect(watchCharacter)
	if localPlayer.Character then
		task.spawn(watchCharacter, localPlayer.Character)
	end

	UIRef.OnReady({ "Main", "StunBar" }, function(resolved)
		bindBar(resolved :: CanvasGroup)
	end)
end

return StunController
