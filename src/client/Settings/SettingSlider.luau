
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")

local SettingSlider = {}
SettingSlider.__index = SettingSlider

local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local SoundController = require(script.Parent.Parent.Sound.SoundController)

type SettingSlider = {
	Frame: Frame,
	MinValue: number,
	MaxValue: number,
	Value: number,
	OnChanged: ((number) -> ())?,
	_Dragging: boolean,
	_Connections: { RBXScriptConnection },

	UpdateSliderVisually: (self: SettingSlider, value: number) -> (),
	SetValue: (self: SettingSlider, value: number, fireCallback: boolean?) -> (),
	Destroy: (self: SettingSlider) -> (),
}

local function clamp(n: number, a: number, b: number): number
	if a > b then
		a, b = b, a
	end
	return math.clamp(n, a, b)
end

local function safeNumber(x: any): number?
	local n = tonumber(x)
	if n == nil or n ~= n then
		return nil
	end
	return n
end

function SettingSlider.new(frame: Frame, minValue: number, maxValue: number, initialValue: number?, onChanged: ((number) -> ())?, isPercentage : boolean?, fireWhileDragging : boolean?, onCommit): SettingSlider
	local self = setmetatable({}, SettingSlider) :: any
	self.Frame = frame
	self.MinValue = minValue
	self.MaxValue = maxValue
	self.Value = clamp(initialValue or minValue, minValue, maxValue)
	self.OnChanged = onChanged
	self.isPercentage = isPercentage
	self._Dragging = false
	self.FireWhileDragging = fireWhileDragging or false
	self.OnCommit = onCommit
	self._Connections = {}
	
	-- Cache important UI
	local barFrame = frame:WaitForChild("BarFrame") :: Frame
	local bar = barFrame:WaitForChild("Bar") :: Frame
	local fill = bar:WaitForChild("Fill") :: Frame
	local dragButton = bar:WaitForChild("DragButton") :: GuiObject

	local textboxFrame = frame:WaitForChild("TextboxFrame") :: Frame
	local textBox = textboxFrame:WaitForChild("TextBox") :: TextBox

	local function valueFromX(x: number): number
		local left = bar.AbsolutePosition.X
		local width = bar.AbsoluteSize.X
		if width <= 0 then
			return self.Value
		end
		local t = clamp((x - left) / width, 0, 1)
		return self.MinValue + t * (self.MaxValue - self.MinValue)
	end

	local function applyFromInputX(x: number)
		self:SetValue(valueFromX(x), true)
	end

	-- Dragging
	table.insert(self._Connections, dragButton.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			self.modified = true
			self._Dragging = true
            SoundController.PlayLocalSound(SoundService.SFX.Click)
			applyFromInputX(input.Position.X)
		end
	end))

	-- Click anywhere on bar to jump
	table.insert(self._Connections, bar.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			self.modified = true
			self._Dragging = true
			SoundController.PlayLocalSound(SoundService.SFX.Click)
			applyFromInputX(input.Position.X)
		end
	end))

	table.insert(self._Connections, UserInputService.InputChanged:Connect(function(input: InputObject)
		if not self._Dragging then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
			applyFromInputX(input.Position.X)
		end
	end))

	table.insert(self._Connections, UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			if not self._Dragging then return end
			self._Dragging = false
			if self.OnCommit then
				self.OnCommit(self.Value)
			end
		end
	end))

	-- Textbox -> value (expects percent like 50 or %50 or 50%)
	table.insert(self._Connections, textBox.FocusLost:Connect(function(enterPressed: boolean)
		-- Parse: keep digits, dot, minus
		local raw = textBox.Text
		local cleaned = raw:gsub("%%", "")
		cleaned = cleaned:gsub("[^%d%.-]", "") 

		local n = safeNumber(cleaned)
		if n == nil then
			-- revert
			self:UpdateSliderVisually(self.Value)
			return
		end

		-- Interpret textbox as percent (0..100)
		
		local v = nil
		if self.isPercentage then
			print(raw,n)
			local t = clamp(n / 100, 0, 1)
			print(self.MaxValue)
			v = self.MinValue + t * (self.MaxValue - self.MinValue)
		else
			print(raw)
            v = NumberFormat.ParseNumber(raw)
			print(v)
		end
		

		self:SetValue(v, true)
		if self.OnCommit then
			self.OnCommit(self.Value)
		end
	end))

	self.UpdateMax = function(newMax,value)
		self.MaxValue = newMax
		self.Value = value and value or newMax
		local overrideText = nil
		if self.MaxValue == self.Value then
			overrideText = "MAX"
		end
		self:UpdateSliderVisually(self.Value,overrideText)
	end
	-- Initial visual
	self:UpdateSliderVisually(self.Value)

	return self
end


function SettingSlider:SetValue(value: number, fireCallback: boolean?)
	local newValue = clamp(value, self.MinValue, self.MaxValue)

	-- Avoid spam if nothing changed (tiny float wiggles)
	if math.abs(newValue - self.Value) < 1e-6 then
		self:UpdateSliderVisually(self.Value)
		return
	end

	self.Value = newValue
	self:UpdateSliderVisually(newValue)

	if fireCallback and self.OnChanged then
		self.OnChanged(newValue)
	end
end

function SettingSlider:UpdateSliderVisually(value: number,overrideText)
	local frame = self.Frame

	local denom = (self.MaxValue - self.MinValue)
	local t = 0
	if denom ~= 0 then
		t = (value - self.MinValue) / denom
	end
	t = clamp(t, 0, 1)

	local barFrame = frame.BarFrame
	local bar = barFrame.Bar

	-- Fill: X is progress, Y stays 1
	bar.Fill.Size = UDim2.fromScale(t, 1)
	bar.DragButton.Position = UDim2.fromScale(t, 0.5)

	-- Text: show percent
	local percent = math.round(t * 100)
	frame.TextboxFrame.TextBox.Text = --[[overrideText and overrideText or ]]( self.isPercentage  and ("%" .. tostring(percent)) or (percent >= 100 and "MAX" or NumberFormat.Format(value)) ) 
end

function SettingSlider:Destroy()
	for _, c in ipairs(self._Connections) do
		c:Disconnect()
	end
	table.clear(self._Connections)
	self._Dragging = false
end

return SettingSlider