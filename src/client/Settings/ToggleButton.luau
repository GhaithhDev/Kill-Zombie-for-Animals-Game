--//Configs
local BUTTON_ENABLED_COLOR = Color3.fromRGB(60, 206, 6)
local BUTTON_DISABLED_COLOR = Color3.fromRGB(206, 21, 46)
local STROKE_ENABLED_COLOR = Color3.fromRGB(60, 177, 39)
local STROKE_DISABLED_COLOR = Color3.fromRGB(177, 33, 11)

--//Services
local SoundService = game:GetService("SoundService")

--//Controllers
local RaisedButton = require(script.Parent.Parent.UI.RaisedButton)
local SoundController = require(script.Parent.Parent.Sound.SoundController)

local ToggleButton = {}
ToggleButton.__index = ToggleButton

function ToggleButton:ApplyVisuals()
	if self.button:FindFirstChild("Main") then
		-- Raised button: green ON is its Ready look, red OFF its NotReady one.
		RaisedButton.SetReady(self.button, self.isToggled)
		RaisedButton.SetText(self.button, self:LabelText())
		return
	end
	self.button.BackgroundColor3 = self.isToggled and BUTTON_ENABLED_COLOR or BUTTON_DISABLED_COLOR
	self.button.Parent.Stroke.Color = self.isToggled and STROKE_ENABLED_COLOR or STROKE_DISABLED_COLOR
	self.button.TextLabel.Text = self:LabelText()
end

-- "ON" / "OFF", or what the caller's labelFor says.
function ToggleButton:LabelText(): string
	if self.labelFor then
		return self.labelFor(self.isToggled)
	end
	return if self.isToggled then "ON" else "OFF"
end

function ToggleButton:OnToggle()
	SoundController.PlayLocalSound(SoundService.SFX.Click)
	self.isToggled = not self.isToggled
	self:ApplyVisuals()

	if self.onToggle then
		self.onToggle(self.isToggled)
	end
end

-- Shows a state set from elsewhere (a saved setting arriving), without
-- calling onToggle.
function ToggleButton:Set(isToggled: boolean)
	self.isToggled = isToggled
	self:ApplyVisuals()
end

-- `labelFor` (optional) gives the button's text for a state, instead of
-- "ON" / "OFF"; call Set to redraw it after what it reads changes.
function ToggleButton.new(button: TextButton, onToggle: ((boolean) -> ())?, initialState: boolean?, labelFor: ((boolean) -> string)?)
	local self = {}

	self.button = button
	self.onToggle = onToggle
	self.labelFor = labelFor
	self.isToggled = initialState or false
	setmetatable(self, ToggleButton)

	self:ApplyVisuals()

	self.button.Activated:Connect(function()
		self:OnToggle()
	end)
	
	return self
end

return ToggleButton
