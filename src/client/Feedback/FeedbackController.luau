--!strict
--[[
	FeedbackController

	The feedback mailbox in the hub. Its ProximityPrompt ("Submit Feedback!",
	E) opens Main.Frames.Feedback, where the player types a message and presses
	Send; FeedbackService saves it and toasts the result, and the panel closes
	once it's saved. The counter under the box shows characters used and turns
	red outside FeedbackConfig's limits.

	Reads from Workspace.Functional.FeedbackMailbox (a Persistent model):
	PromptPoint.FeedbackPrompt (a ProximityPrompt), and from
	Main.Frames.Feedback: Header.Main.X, Body.Box (TextBox), Body.Counter
	(TextLabel), Body.Send (a raised button, its text in Main.TextLabel).
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local FeedbackConfig = require(ReplicatedStorage.Shared.Configs.FeedbackConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Controllers
local PopupController = require(script.Parent.Parent.UI.PopupController)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local MAILBOX_NAME = "FeedbackMailbox"
local PROMPT_NAME = "FeedbackPrompt"

local FeedbackController = {}

local frame: Frame? = nil
local box: TextBox? = nil
local counter: TextLabel? = nil
local counterColor: Color3? = nil
local sendLabel: TextLabel? = nil
local sending = false

local function lengthOf(text: string): number
	local trimmed = string.gsub(string.gsub(text, "^%s+", ""), "%s+$", "")
	return utf8.len(trimmed) or #trimmed
end

local function refreshCounter()
	if not (box and counter) then
		return
	end
	local length = lengthOf(box.Text)
	counter.Text = TextTemplate.Fill(FeedbackConfig.TEXT.COUNTER, { count = length, max = FeedbackConfig.MAX_LENGTH })
	local fits = length >= FeedbackConfig.MIN_LENGTH and length <= FeedbackConfig.MAX_LENGTH
	counter.TextColor3 = if fits then counterColor :: Color3 else FeedbackConfig.COUNTER_WARN_COLOR
end

local function send()
	if sending or not (box and frame) then
		return
	end
	local length = lengthOf(box.Text)
	if length < FeedbackConfig.MIN_LENGTH or length > FeedbackConfig.MAX_LENGTH then
		return
	end
	sending = true
	if sendLabel then
		sendLabel.Text = FeedbackConfig.TEXT.SENDING
	end
	local ok, saved = pcall(Net.Invoke, Net, RemoteConfig.Feedback.Submit.Name, box.Text)
	sending = false
	if sendLabel then
		sendLabel.Text = FeedbackConfig.TEXT.SEND
	end
	if ok and saved == true and box and frame then
		box.Text = ""
		PopupController.Close(frame)
	end
end

local function hookPanel(panel: Instance)
	local body = panel:WaitForChild("Body")
	frame = panel :: Frame
	box = body:WaitForChild("Box") :: TextBox
	counter = body:WaitForChild("Counter") :: TextLabel
	counterColor = (counter :: TextLabel).TextColor3
	local sendButton = body:WaitForChild("Send") :: GuiButton
	local sendMain = sendButton:FindFirstChild("Main")
	sendLabel = sendMain and sendMain:FindFirstChildWhichIsA("TextLabel") :: TextLabel?
	local closeButton = panel:WaitForChild("Header"):WaitForChild("Main"):WaitForChild("X") :: GuiButton

	local textBox = box :: TextBox
	textBox.PlaceholderText = FeedbackConfig.TEXT.PLACEHOLDER
	textBox.ClearTextOnFocus = false
	textBox.MultiLine = true
	textBox:GetPropertyChangedSignal("Text"):Connect(function()
		-- Cut at the limit as it's typed, so the counter never has to say no.
		if utf8.len(textBox.Text) and (utf8.len(textBox.Text) :: number) > FeedbackConfig.MAX_LENGTH then
			textBox.Text = string.sub(textBox.Text, 1, (utf8.offset(textBox.Text, FeedbackConfig.MAX_LENGTH + 1) :: number) - 1)
		end
		refreshCounter()
	end)
	if sendLabel then
		(sendLabel :: TextLabel).Text = FeedbackConfig.TEXT.SEND
	end
	sendButton.Activated:Connect(send)
	refreshCounter()
	PopupController.Register(panel, closeButton)
end

local function hookPrompt(prompt: ProximityPrompt)
	prompt.ActionText = FeedbackConfig.PROMPT.ACTION_TEXT
	prompt.ObjectText = FeedbackConfig.PROMPT.OBJECT_TEXT
	prompt.MaxActivationDistance = FeedbackConfig.PROMPT.MAX_DISTANCE
	prompt.HoldDuration = FeedbackConfig.PROMPT.HOLD_DURATION
	prompt.Triggered:Connect(function()
		if frame and not frame.Visible then
			PopupController.Open(frame)
		end
	end)
end

-- The mailbox is Persistent, so it's on the client from the start, but the
-- folder it sits in may still be arriving.
local function watchMailbox()
	local functional = Workspace:WaitForChild("Functional")
	local mailbox = functional:WaitForChild(MAILBOX_NAME, 30)
	if not mailbox then
		warn(`FeedbackController: no Workspace.Functional.{MAILBOX_NAME}`)
		return
	end
	local prompt = mailbox:FindFirstChild(PROMPT_NAME, true)
	if prompt and prompt:IsA("ProximityPrompt") then
		hookPrompt(prompt)
	else
		warn(`FeedbackController: {MAILBOX_NAME} has no {PROMPT_NAME}`)
	end
end

function FeedbackController.Start()
	UIRef.OnReady({ "Main", "Frames", "Feedback" }, hookPanel)
	task.spawn(watchMailbox)
end

return FeedbackController
