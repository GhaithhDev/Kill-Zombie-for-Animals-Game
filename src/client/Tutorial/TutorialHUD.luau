--!strict
--[[
	TutorialHUD

	Keeps the HUD down to what a new player needs during the guided first run:
	every piece in TutorialConfig.HUD.HIDE is held hidden (HUDGate, hold
	"Tutorial"), except those the current step's ShowHUD brings back (the boss
	step's Battle button). Apply is called on every tutorial refresh, so pieces
	that replicate late are caught and a new step's ShowHUD takes effect; Apply
	with no step lets everything back as its owner wants it.

	Reads from Studio: the TutorialConfig.HUD.HIDE paths under PlayerGui.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local TutorialConfig = require(ReplicatedStorage.Shared.Configs.TutorialConfig)

--//Controllers
local HUDGate = require(script.Parent.Parent.UI.HUDGate)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local HOLD = "Tutorial"

local TutorialHUD = {}

local held: { [GuiObject]: true } = {}

local function key(path: { string }): string
	return table.concat(path, ".")
end

-- The pieces `step` should have hidden, as they exist right now.
local function wantedHidden(step: TutorialConfig.Step?): { [GuiObject]: true }
	local wanted: { [GuiObject]: true } = {}
	if not step then
		return wanted
	end
	local shown: { [string]: true } = {}
	for _, path in step.ShowHUD or {} do
		shown[key(path)] = true
	end
	for _, path in TutorialConfig.HUD.HIDE do
		local piece = if shown[key(path)] then nil else UIRef.Find(path)
		if piece and piece:IsA("GuiObject") then
			wanted[piece] = true
		end
	end
	return wanted
end

-- Hides what `step` hides and lets go of the rest; nil lets go of everything.
function TutorialHUD.Apply(step: TutorialConfig.Step?)
	local wanted = wantedHidden(step)
	for piece in held do
		if not wanted[piece] or not piece.Parent then
			held[piece] = nil
			HUDGate.Hold(HOLD, piece, false)
		end
	end
	for piece in wanted do
		if not held[piece] then
			held[piece] = true
			HUDGate.Hold(HOLD, piece, true)
		end
	end
end

return TutorialHUD
